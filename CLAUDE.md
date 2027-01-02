# Agent guide

NixOS flake with home-manager for `laptop` (the daily driver), `iso` (live installer), and `vm`/`vm2`/`vm3` (headless agent VMs, user `developer`). Agents do all the work here. `AGENT_MAP.md` says where each area lives and which doc covers it.

## Delivery

Work in your own worktree, since other agents share this checkout: `git worktree add .worktrees/<topic> -b <topic> origin/main`. Keep changes that are not yours.

Commit history here is disposable: when asked to commit, commit freely (batching unrelated changes is fine). Relaxes the global commit rules for this repo only. A request to deliver, land, or ship a change authorizes `just ship` end to end: push the branch, open the PR, merge once Woodpecker is green, sync `main`. Never push to `main` directly or merge on red.

Forgejo CI runs formatting and `nix flake check`, whose `scripts` check runs the shell, hook, doc, and QML lint tests. It skips the flake for pull requests that touch only docs, QML, or check scripts, and never runs the Quickshell suite: before the merge those run only through `just check-changed`, which `just ship` runs for you, so do not pass `--no-checks` to get past a failure.

Merging does not change a running host; `docs/deployment.md` covers how it gets there. Check the live behavior you changed, or say what you could not check from this machine.

## Commands

| Need | Command |
| --- | --- |
| Check your change | `just check-changed [origin/main]`: picks the checks for the files you touched |
| Format | `just fmt` |
| Evaluate or build one host | `just eval <host>`, `just plan <host>` (what would build), `just build <host>` |
| Deliver | `just ship` |
| See why CI failed | `just ci` (also a branch, commit, `--pr N`, `--step NAME`) |
| Activate on this machine | `just switch [host]` |

`just eval` is cached and takes seconds after the first run, but does not catch build failures: also run `just build <host>` for package, overlay, and input changes. `just check` runs everything; `just --list` has the rest.

## Rules

- Activate only with `just switch`, when the user asks for it. It takes the build lock, refuses toolchain rebuilds, and pauses comin. Hooks deny `nixos-rebuild`/`nh` activation and nix-agent `switch()`. Read `docs/deployment.md` before touching activation, sudo, comin, or publication.
- Flakes see only git-tracked files. The edit hook stages files you create with an edit tool; run `git add <path>` for files created in the shell. Name files: `git add .` and `-A` are denied.
- `modules/nixos/`, `modules/home-manager/` are imported automatically, so never add imports for them, except in `home/rupan/vm.nix`, which lists the home modules the VMs use. Scaffold with `new-nixos-module <name>` or `new-home-module <name>`: kebab-case file, matching option, `mkEnableOption` + `mkIf`. Leave existing camelCase options alone. Profile modules declare no options.
- Use `config.repoPath` for paths that must point at the checkout, never a literal home path.
- No `nix.gc` or `system.autoUpgrade`: `nh clean` and comin own those.
- Put mutable desktop config under `home/configs/` or `home/scripts/`, not inline in modules, and check `lib/desktop-profiles/` for a helper before adding profile file logic.
- Use the `mcp-nixos` tools for package and option questions. nix-agent tools read the main checkout, not your worktree.
- Follow [TESTS.md](TESTS.md) whenever you create, change or review a test.
- When something here misled you or cost you time, fix it in the same change: a check if it can be tested, otherwise the doc line.

## How it behaves

- **Live files:** `home/configs/` and, on the laptop, `home/scripts/` (as `~/.local/bin/`) are linked out of the store, so edits in the main checkout take effect without a rebuild. Edits in a worktree do not. The ISO gets a store copy.
- **Desktop profiles:** themes switch at runtime with `switch-profile <name>` and `toggle-variant`; the active names are plain files in `~/.config/desktop-profiles/`. Each profile's `colorEngine` is matugen (default), iris, or temperature. `folio` runs its own vendored shell instead of the repo bar.
- **Quickshell:** `profile-transition` and `toggle-bar` start the bar from `home/configs/quickshell/shell.qml`; no `home.file` entry or `sync_live_config` covers it. `just qml-lint` skips unresolved imports and types, so a clean lint does not prove the UI loads.
- **Git diffs:** `git diff` goes through difftastic. Pass `--no-ext-diff` after the subcommand for a patch; the hook adds it to simple read-only commands.
- **Home-manager conflicts:** activation renames conflicting files to `*.backup` instead of failing.
- **VM variant:** `just eval laptop` does not cover `virtualisation.vmVariant`; `just eval-vm` does.
- **GPU:** Intel with NVIDIA offload, plus a `performance` specialisation for sync mode.
