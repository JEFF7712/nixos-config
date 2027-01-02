# NixOS Configuration

https://github.com/user-attachments/assets/7353f7df-9e9b-4f9d-a3ef-53f3f6bb75a5

This repo is the source of truth for my NixOS system, home-manager setup, desktop theming, and install ISO.

## Repo Map

- `flake.nix` - flake entrypoint and host outputs
- `hosts/` - machine-specific NixOS configs
- `home/rupan/` - user home-manager entrypoints
- `modules/nixos/` - reusable system modules
- `modules/home-manager/` - reusable user modules (auto-imported via import-tree)
- `lib/` - shared Nix helpers, including desktop profile file generation and theme builders
- `overlays/` - package overlays wired into the flake
- `pkgs/` - local packages
- `home/configs/` - live config defaults copied or linked into `$HOME` where mutability is intentional
- `home/scripts/` - user scripts symlinked into `~/.local/bin`
- `home/assets/` - small assets; wallpapers and previews live in the sibling `~/nixos-assets` repo (`assetsPath` option) to keep flake source copies small
- `justfile` - common maintenance, eval, dry-activate, and switch commands

## Try The ISO

1. Download the ISO from https://nix.rupan.dev
2. Flash it to a USB drive
3. Boot from the USB drive
4. Connect to Wi-Fi with `nmtui`
5. Run `get-config`

## Working With AI Agents

Coding agents do all the work in this repo:

- `CLAUDE.md` (also `AGENTS.md`) - delivery, commands, and rules that cannot be read from the code.
- `AGENT_MAP.md` - where each area lives.
- `hooks/` - shared by Claude, Codex, and Cursor: route activation through `just switch`, block bulk staging, and format and parse-check edits.
- `checks/` - conventions as tests; `just check-changed` picks the ones a change needs.
- `just ship` and `just ci` - deliver a branch, and read the log when CI fails.
