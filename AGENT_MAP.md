# Agent map

Where each area lives. `just check-changed` already picks the checks for the files you touch; the last column lists only what it cannot know.

| Area | Start at | Also |
| --- | --- | --- |
| Hosts | `hosts/`, `home/rupan/`; the laptop is almost all `hosts/laptop/base.nix` | |
| System modules | `modules/nixos/` | enable per host |
| User modules | `modules/home-manager/` | enable in `home/rupan/` |
| Agent CLIs on every host | `modules/home-manager/ai-tools.nix` | the VMs set `ai-tools.desktop = false` |
| Claude Remote Control and archived-session cleanup | `modules/home-manager/claude-remote-control.nix`, `home/scripts/claude-close-archived`, `docs/vm.md` | |
| Agent VMs | `docs/vm.md`, `hosts/vm/configuration.nix`, `home/rupan/vm.nix`; `vm2` and `vm3` import `vm` | boot the qcow2 image for installation changes |
| Activation and deploys | `docs/deployment.md`, `justfile` (`switch`), `hooks/before-shell`, `hooks/before-mcp` | |
| Delivery and CI logs | `home/scripts/nixos-ship`, `home/scripts/nixos-ci`, `docs/deployment.md` | the CI definition lives in the homelab repo |
| Desktop profiles | `modules/home-manager/profiles/`, `modules/home-manager/desktop-profiles.nix`, `lib/desktop-profiles/` | wallpapers are in the separate `~/nixos-assets` repo; `new-profile` scaffolds |
| Profile runtime scripts | `home/scripts/profile-common`, `home/scripts/profile-transition` | |
| Quickshell bar and widgets | `home/configs/quickshell/`, `home/configs/quickshell-folio/`, `tests/quickshell/` | `just quickshell-test` works headless on the VMs; appearance needs the laptop |
| Idle workspace | `docs/idle-workspace.md` | |
| Lid close and stay-awake | `home/scripts/lid-close-action`, `home/rupan/laptop.nix` | |
| Management network | `modules/nixos/homelab.nix`, `home/scripts/homelab-network-event` | |
| Laptop performance and health | `docs/laptop-performance.md`, `docs/laptop-insights.md` | |
| Laptop recovery | `docs/laptop-recovery.md`, `hosts/iso/recover-laptop.sh` | |
| Disk layout | `hosts/laptop/disko.nix` | `just vm-disko` boots the real layout |
| Installer ISO | `hosts/iso/configuration.nix`, `home/rupan/iso.nix`, `home/scripts/get-config` | `just build-iso` |
| Packages and overlays | `pkgs/`, `overlays/local-packages.nix`, `overlays/default.nix` | `just build laptop` |
| Flake inputs | `flake.nix`, `flake.lock` | change with `just update [input]` |
| Obsidian fonts and CSS | `modules/home-manager/obsidian.nix`, `home/configs/obsidian/` | also merged in `home/scripts/profile-common` and `home/scripts/iris-render.py` |
| Agent hooks | `hooks/`, wired from `.claude/settings.json`, `.codex/hooks.json`, `.cursor/hooks.json` | tests in `checks/agent-hooks.bash`; Codex asks the user to trust changed wiring |
| Repo conventions as checks | `checks/agent-invariants.bash`, `checks/agent-docs.bash` | |
| How to write and review tests | `TESTS.md` | |
| Which checks a file selects | `checks/run-changed-checks.bash` | tests in `checks/check-changed.bash` |
| Secrets | `secrets/` (SOPS) | |
