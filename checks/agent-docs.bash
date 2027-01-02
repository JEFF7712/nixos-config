#!/usr/bin/env bash
# The agent docs must not point at files, recipes, or modules that are gone.
set -euo pipefail

cd "$(dirname "$0")/.."

failures=0
fail() {
  echo "agent-docs: $*" >&2
  failures=$((failures + 1))
}

docs=(CLAUDE.md AGENT_MAP.md README.md docs/*.md)

[ "$(readlink AGENTS.md)" = CLAUDE.md ] || fail "AGENTS.md must stay a symlink to CLAUDE.md"

# Backticked repo paths, in any doc. Only tokens under a tracked top-level
# directory count, so URLs, branches and other repositories' paths are skipped.
while IFS=: read -r doc token; do
  case "$token" in *[\<\>\*\$\{]*) continue ;; esac
  # Ignored paths are local state, or a guest's home directory.
  git check-ignore -q -- "$token" && continue
  git ls-files --error-unmatch -- "${token%/}" >/dev/null 2>&1 \
    || fail "$doc names \`$token\`, which does not exist; fix or remove the reference"
done < <(
  tops=$(git ls-files | rg -o '^[^/]+/' | sort -u | tr -d / | rg -v '^docs$' | sed 's/\./\\./g' | paste -sd '|')
  rg -No --with-filename "\`((?:$tops)/[^\` ]+)\`" -r '$1' "${docs[@]}"
)

# The map's first column of paths is its whole purpose: cover docs/ there too.
while IFS= read -r token; do
  [ -e "$token" ] || fail "missing doc: $token"
done < <(rg -No '`(docs/[A-Za-z0-9_./-]+)`' -r '$1' CLAUDE.md AGENT_MAP.md --no-filename | sort -u)

recipes=" $(just --summary) "
while IFS= read -r recipe; do
  [[ $recipes == *" $recipe "* ]] || fail "docs name \`just $recipe\`, which is not a recipe"
done < <(rg -No '`just ([a-z][a-z0-9-]*)' -r '$1' "${docs[@]}" --no-filename | sort -u)

for doc in docs/*.md; do
  rg -qF "$doc" AGENT_MAP.md || fail "$doc is not listed in AGENT_MAP.md"
done

# Every client runs the same hook scripts.
for config in .cursor/hooks.json .claude/settings.json .codex/hooks.json; do
  for hook in after-edit before-mcp before-shell session-start; do
    rg -q "hooks/$hook" "$config" || fail "$config does not run hooks/$hook"
  done
done

[ "$failures" -eq 0 ]
