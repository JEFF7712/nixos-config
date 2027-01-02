#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

# Cursor CLI treats empty stdout as a failed hook; no-ops must print JSON.
assert_ok_json() {
  local out=$1 event=$2
  case "$event" in
    preToolUse | beforeMCPExecution)
      printf '%s\n' "$out" | jq -e '.permission == "allow"' >/dev/null \
        || fail "expected preToolUse allow JSON, got: $out"
      ;;
    *)
      printf '%s\n' "$out" | jq -e '. == {}' >/dev/null \
        || fail "expected empty-object JSON, got: $out"
      ;;
  esac
}

tmp_nix=
cleanup() {
  if [ -n "${tmp_nix:-}" ]; then
    git -C . restore --staged -- "$tmp_nix" >/dev/null 2>&1 || true
    rm -f "$tmp_nix"
  fi
}
trap cleanup EXIT

command -v jq >/dev/null 2>&1 || fail "jq is required to test agent hooks"
command -v nixfmt >/dev/null 2>&1 || fail "nixfmt is required to test after-edit formatting"

tmp_nix=$(mktemp --suffix=.nix "$PWD/checks/.agent-hooks-XXXXXX")

printf '{foo=1;}\n' >"$tmp_nix"
fmt_out=$(
  jq -n --arg f "$tmp_nix" \
    '{hook_event_name:"PostToolUse",session_id:"hook-test-fmt",tool_input:{file_path:$f}}' |
    hooks/after-edit
)
assert_ok_json "$fmt_out" PostToolUse
grep -Fq '{ foo = 1; }' "$tmp_nix" || fail "after-edit did not nixfmt $tmp_nix"
git -C . diff --cached --quiet -- "$tmp_nix" && fail "after-edit did not stage new file $tmp_nix"
git -C . restore --staged -- "$tmp_nix"

printf '{ foo = ; }\n' >"$tmp_nix"
parse_out=$(
  jq -n --arg f "$tmp_nix" \
    '{hook_event_name:"PostToolUse",session_id:"hook-test-parse",tool_input:{file_path:$f}}' |
    hooks/after-edit
)
printf '%s\n' "$parse_out" | jq -e '.decision == "block" and (.reason | test("parse error"))' >/dev/null \
  || fail "after-edit did not block a Nix parse error: $parse_out"

cursor_parse=$(
  jq -n --arg f "$tmp_nix" --arg sid "hook-test-cursor-parse" \
    '{hook_event_name:"afterFileEdit",conversation_id:$sid,file_path:$f}' |
    hooks/after-edit
)
assert_ok_json "$cursor_parse" afterFileEdit

run_before_shell() {
  local payload=$1
  printf '%s\n' "$payload" | hooks/before-shell
}

deny_add=$(
  run_before_shell "$(
    jq -n --arg cwd "$PWD" \
      '{hook_event_name:"preToolUse",cwd:$cwd,tool_input:{command:"git add ."}}'
  )"
)
printf '%s\n' "$deny_add" | jq -e '.permission == "deny" and (.agent_message | test("git add"))' >/dev/null \
  || fail "Cursor before-shell did not deny git add .: $deny_add"

deny_all=$(
  run_before_shell "$(
    jq -n --arg cwd "$PWD" \
      '{hook_event_name:"PreToolUse",cwd:$cwd,tool_input:{command:"git add -A"}}'
  )"
)
printf '%s\n' "$deny_all" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null \
  || fail "Claude before-shell did not deny git add -A: $deny_all"

deny_all_long=$(
  run_before_shell "$(
    jq -n --arg cwd "$PWD" \
      '{hook_event_name:"PreToolUse",cwd:$cwd,tool_input:{command:"git add --all && just eval laptop"}}'
  )"
)
printf '%s\n' "$deny_all_long" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null \
  || fail "before-shell did not deny git add --all: $deny_all_long"

allow_add=$(
  run_before_shell "$(
    jq -n --arg cwd "$PWD" \
      '{hook_event_name:"preToolUse",cwd:$cwd,tool_input:{command:"git add hosts/laptop/base.nix"}}'
  )"
)
assert_ok_json "$allow_add" preToolUse

allow_dot_file=$(
  run_before_shell "$(
    jq -n --arg cwd "$PWD" \
      '{hook_event_name:"preToolUse",cwd:$cwd,tool_input:{command:"git add ./hosts/laptop/base.nix"}}'
  )"
)
assert_ok_json "$allow_dot_file" preToolUse

rewrite_diff=$(
  run_before_shell "$(
    jq -n --arg cwd "$PWD" \
      '{hook_event_name:"preToolUse",cwd:$cwd,tool_input:{command:"git diff --cached",working_directory:"'"$PWD"'"}}'
  )"
)
printf '%s\n' "$rewrite_diff" | jq -e '
  .permission == "allow"
  and (.updated_input.command | test("git diff --no-ext-diff --cached"))
  and .updated_input.working_directory != null
' >/dev/null || fail "Cursor before-shell did not rewrite git diff: $rewrite_diff"

rewrite_compound=$(
  run_before_shell "$(
    jq -n --arg cwd "$PWD" \
      '{hook_event_name:"PreToolUse",cwd:$cwd,tool_input:{command:"git status && git diff HEAD"}}'
  )"
)
printf '%s\n' "$rewrite_compound" | jq -e '
  .hookSpecificOutput.permissionDecision == "allow"
  and (.hookSpecificOutput.updatedInput.command | test("git diff --no-ext-diff HEAD"))
  and (.hookSpecificOutput.updatedInput.command | test("^git status &&"))
' >/dev/null || fail "before-shell did not rewrite compound git diff: $rewrite_compound"

# The rewritten form has to be one git actually accepts. `git --no-ext-diff
# diff` parses it as a global option and dies; this catches that class of bug
# without caring what the working tree currently looks like.
flag_probe=$(git diff --no-ext-diff --stat HEAD 2>&1 || true)
case "$flag_probe" in
  *'unknown option'*)
    fail "git rejects the flag position the hook rewrites to: $flag_probe"
    ;;
esac

skip_flagged=$(
  run_before_shell "$(
    jq -n --arg cwd "$PWD" \
      '{hook_event_name:"preToolUse",cwd:$cwd,tool_input:{command:"git --no-ext-diff diff"}}'
  )"
)
assert_ok_json "$skip_flagged" preToolUse

skip_status=$(
  run_before_shell "$(
    jq -n --arg cwd "$PWD" \
      '{hook_event_name:"preToolUse",cwd:$cwd,tool_input:{command:"git status"}}'
  )"
)
assert_ok_json "$skip_status" preToolUse

codex_skip_status=$(
  run_before_shell "$(
    jq -n --arg cwd "$PWD" \
      '{hook_event_name:"PreToolUse",turn_id:"hook-test-turn",tool_name:"Bash",cwd:$cwd,tool_input:{command:"git status"}}'
  )"
)
printf '%s\n' "$codex_skip_status" | jq -e '. == {}' >/dev/null \
  || fail "Codex before-shell emitted an unsupported no-op decision: $codex_skip_status"

outside_add=$(
  run_before_shell "$(
    jq -n '{hook_event_name:"preToolUse",cwd:"/tmp",tool_input:{command:"git add ."}}'
  )"
)
assert_ok_json "$outside_add" preToolUse

cursor_ctx=$(
  printf '%s\n' '{"hook_event_name":"sessionStart","session_id":"hook-test-session"}' |
    hooks/session-start
)
printf '%s\n' "$cursor_ctx" | jq -e --arg root "$PWD" '.additional_context | contains("checkout: " + $root)' >/dev/null \
  || fail "Cursor session-start missing the checkout: $cursor_ctx"

claude_ctx=$(
  printf '%s\n' '{"hook_event_name":"SessionStart","session_id":"hook-test-session"}' |
    hooks/session-start
)
printf '%s\n' "$claude_ctx" | jq -e --arg root "$PWD" '.hookSpecificOutput.additionalContext | contains("checkout: " + $root)' >/dev/null \
  || fail "Claude session-start missing the checkout: $claude_ctx"

# A Claude/Codex no-op must not answer "allow": that skips permission prompts.
claude_skip=$(
  run_before_shell "$(
    jq -n --arg cwd "$PWD" '{hook_event_name:"PreToolUse",cwd:$cwd,tool_input:{command:"rm -rf ./scratch"}}'
  )"
)
assert_ok_json "$claude_skip" PreToolUse

expect_switch_deny() {
  local out=$1 what=$2
  printf '%s\n' "$out" | jq -e '
    ((.hookSpecificOutput.permissionDecisionReason // .agent_message) | test("just switch"))
    and ((.hookSpecificOutput.permissionDecision // .permission) == "deny")
  ' >/dev/null || fail "$what was not sent to just switch: $out"
}

for cmd in "sudo nixos-rebuild switch --flake .#laptop" "nh os switch ." "FOO=1 nixos-rebuild boot" "home-manager switch --flake ."; do
  expect_switch_deny "$(
    run_before_shell "$(jq -n --arg cwd "$PWD" --arg c "$cmd" '{hook_event_name:"PreToolUse",cwd:$cwd,tool_input:{command:$c}}')"
  )" "$cmd"
done

assert_ok_json "$(
  run_before_shell "$(jq -n --arg cwd "$PWD" '{hook_event_name:"PreToolUse",cwd:$cwd,tool_input:{command:"nh os info"}}')"
)" PreToolUse

# A rewrite answers "allow", so it must never carry an unrelated command past
# the permission prompt, nor hide an activation.
for cmd in "git diff && rm -rf ./scratch" "git diff > notes" 'git diff "$(touch x)"' "git diff --output=x"; do
  out=$(run_before_shell "$(jq -n --arg cwd "$PWD" --arg c "$cmd" '{hook_event_name:"PreToolUse",cwd:$cwd,tool_input:{command:$c}}')")
  printf '%s\n' "$out" | jq -e '.hookSpecificOutput.permissionDecision == "deny"' >/dev/null \
    || fail "git diff rewrite approved more than a read: $cmd: $out"
done
expect_switch_deny "$(
  run_before_shell "$(jq -n --arg cwd "$PWD" '{hook_event_name:"PreToolUse",cwd:$cwd,tool_input:{command:"git diff; nh os switch ."}}')"
)" "activation after git diff"

raw_build=$(
  run_before_shell "$(jq -n --arg cwd "$PWD" '{hook_event_name:"PreToolUse",cwd:$cwd,tool_input:{command:"nix build .#nixosConfigurations.vm.config.system.build.toplevel"}}')"
)
printf '%s\n' "$raw_build" | jq -e '.hookSpecificOutput.permissionDecisionReason | test("just build")' >/dev/null \
  || fail "raw toplevel build was not sent to just build: $raw_build"

# Run the commands exactly as wired for Claude, after the shell has moved to a
# directory where `git rev-parse` cannot find this repository.
outside=$(mktemp -d)
trap 'cleanup; rm -rf "$outside"' EXIT
claude_hook() {
  local event=$1 matcher=$2 command
  command=$(jq -er --arg e "$event" --arg m "$matcher" \
    '.hooks[$e][] | select((.matcher // "") == $m) | .hooks[0].command' .claude/settings.json)
  CLAUDE_PROJECT_DIR=$PWD bash -c 'cd "$1" && eval "$2"' _ "$outside" "$command"
}
expect_switch_deny "$(
  jq -n --arg cwd "$outside" '{hook_event_name:"PreToolUse",cwd:$cwd,tool_input:{command:"sudo nixos-rebuild switch --flake ~/nixos"}}' |
    claude_hook PreToolUse Bash
)" "Claude activation from another directory"
expect_switch_deny "$(
  jq -n --arg cwd "$outside" '{hook_event_name:"PreToolUse",cwd:$cwd,tool_name:"mcp__nix-agent__switch",tool_input:{}}' |
    claude_hook PreToolUse mcp__nix-agent__switch
)" "Claude nix-agent switch() from another directory"

# A session in the main checkout edits files in a linked worktree below it.
fixture=$outside/repo
git init -q "$fixture"
git -C "$fixture" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m init
cp -r hooks "$fixture/hooks"
printf '/.worktrees\n' >"$fixture/.gitignore"
git -C "$fixture" worktree add -q .worktrees/topic -b topic
printf '{ }\n' >"$fixture/.worktrees/topic/new.nix"
jq -n --arg f "$fixture/.worktrees/topic/new.nix" \
  '{hook_event_name:"PostToolUse",tool_input:{file_path:$f}}' | "$fixture/hooks/after-edit" >/dev/null
[ "$(git -C "$fixture/.worktrees/topic" diff --cached --name-only)" = new.nix ] \
  || fail "after-edit did not stage a new file in a linked worktree"

run_before_mcp() {
  printf '%s\n' "$1" | hooks/before-mcp
}

expect_switch_deny "$(
  run_before_mcp "$(jq -n --arg cwd "$PWD" '{hook_event_name:"PreToolUse",cwd:$cwd,tool_name:"mcp__nix-agent__switch",tool_input:{}}')"
)" "Claude nix-agent switch()"

expect_switch_deny "$(
  run_before_mcp "$(jq -n --arg cwd "$PWD" '{hook_event_name:"beforeMCPExecution",cwd:$cwd,tool_name:"switch",mcp_server_name:"nix-agent",tool_input:{}}')"
)" "Cursor nix-agent switch()"

assert_ok_json "$(
  run_before_mcp "$(jq -n --arg cwd "$PWD" '{hook_event_name:"PreToolUse",cwd:$cwd,tool_name:"mcp__nix-agent__build",tool_input:{}}')"
)" PreToolUse

assert_ok_json "$(
  run_before_mcp "$(jq -n --arg cwd "$PWD" '{hook_event_name:"beforeMCPExecution",cwd:$cwd,tool_name:"switch",mcp_server_name:"other",tool_input:{}}')"
)" beforeMCPExecution
