# Rupan's development VMs

`nixosConfigurations.vm` is the headless NixOS guest on `homelab-04`.
The hypervisor definition and isolated network belong to the homelab repository.
Sam's `agent-sam` guest has a separate owner and must not be redefined,
restarted, or have its disks touched by this workflow.

`nixosConfigurations.vm2` is a second guest on `homelab-05` with the same
software, users and credentials. `hosts/vm2/configuration.nix` changes only its
identity: hostname `vm2`, MAC `02:00:00:10:00:0a`, address `172.31.10.10/30` and
gateway `172.31.10.9`. It has 4 virtual CPUs and 8 GiB RAM. Everything below
applies to both; replace `vm` with `vm2` in build and switch commands, and
`10.0.30.14` with `10.0.30.15` when connecting.

`nixosConfigurations.vm3` is a third guest on `homelab-06` with the same
software, users and credentials, 12 virtual CPUs and 20 GiB RAM. That host is not
on the homelab LAN, so `vm3` is its own NetBird peer: it reaches the homelab
through the routing peer, and the laptop connects to its NetBird address without
a jump host. From the other guests, `ssh vm3` uses a relay on
`adguard-netbird-01`. Its NetBird key lives in the guest under
`/var/lib/netbird`. Until `homelab-06` moves to the rack it cannot reach OPNsense
or Sam's PC.

`vm` and `vm2` reach each other directly: `ssh vm2` from `vm`, `ssh vm` from
`vm2`. Each accepts the other's key only from the other's address; the homelab
hosts route and admit TCP 22 between them (`docs/runbooks/agent-workspaces.md`
there).

The guest keeps the existing `developer` SSH username, MAC `02:00:00:10:00:02`,
address `172.31.10.2/30`, and gateway `172.31.10.1`. It has 6 virtual CPUs, 10 GiB
RAM, a 600 percent whole-domain CPU limit, and a 256 GiB disk.
It is not a cluster node and has no host filesystem shares. Since 2026-10-26 it
is a full operator workstation equivalent to the laptop: the homelab runbook
`docs/runbooks/agent-workspaces.md` lists the credentials it holds, its
host-enforced egress grants, and how to revoke them. The image itself carries
no credentials; they live in the developer home directory.

`networking.hosts` maps `git.internal`, `s3.internal`, `ci.internal` and
`OPNsense.internal` (`192.168.1.1`, matching homelab's DNS inventory), since
the guest uses public DNS. `earlyoom` kills the largest build or evaluation
process before memory pressure starves `sshd`. Pull updates over
`git-agent:JEFF7712/nixos-config.git`; `git.rupan.dev` sits behind Cloudflare
Access and rejects the guest.

OPNsense diagnostics also require the homelab hypervisor's Rupan-only TCP 443
egress grant. This hostname mapping alone does not grant network access. Use
the scoped read-only API credentials and retain CA and hostname verification.

## Shared environment

`home/rupan/vm.nix` imports the same `ai-tools.nix` module as the laptop.
Codex, Claude Code, OpenCode and Pi therefore use the same flake input pins.
`ai-tools.desktop = false` omits graphical Antigravity; the CLI remains installed.
`programs.mosh` with `openFirewall` installs `mosh-server` and opens UDP
60000-61000 in the guest firewall for the homelab launcher's Mosh transport;
the host and NetBird UDP grants live in the homelab repository.
The VM adds fish, tmux, Git, Node, Python/uv, build tools, and Nix development
shell support. Project-specific dependencies still belong in each project's
development shell. Updates happen by rebuilding this host from the same lock,
not by independently updating globally installed CLI binaries.

Provider logins, MCP credentials, and mutable conversation state are runtime
data. They are not embedded in the image and are not copied from the laptop by
building this configuration.

The VM preconfigures the signed homelab binary cache (`niks3`) and accepts flake settings,
as the laptop does. This avoids an interactive Nix configuration prompt inside
direnv, which has no terminal input. Signature verification remains enabled;
the developer user is not added to `trusted-users`. The hypervisor must grant
this guest TCP access to the NAS cache at `10.0.30.20:8090` (niks3).

## Interactive shell

The guests import the laptop's `terminal.nix`, `nixvim.nix`, `cli-tools.nix` and
`cli-toys.nix`, so fish, its aliases, Starship, zoxide, Atuin and Neovim match.
`terminal.desktop = false` omits kitty itself; its terminfo is installed
system-wide. `njs` switches the guest it runs on.

Theme colors follow the laptop's active profile: `vm-theme-sync.nix` copies them
to every guest when they change, and every 30 minutes as a retry. Run
`sync-vm-theme` on the laptop to copy them immediately.

Shell history syncs through `atuin.rupan.dev`. The Atuin login and encryption
key are runtime data: run `atuin login` once per guest (homelab
`docs/runbooks/atuin.md`).

## Shared agent setup

`agent-sync.nix` gives the laptop and every guest the same Claude instructions
and project memory. They are private and this repository is mirrored publicly,
so they live in a bare Git repository, `~/agent-shared.git` on `vm`. Every two
minutes each machine commits, merges and pushes its clone
(`~/.local/share/agent-shared`). `~/.claude/CLAUDE.md` and each project's memory
directory are links into that clone, so edit them as usual. Anything a link
replaced is kept in `~/.local/state/agent-sync/replaced`.

The module also fills in default Claude settings and MCP servers where a machine
has none. `claude-settings.nix` enforces permissions, transcript retention and
the RTK hook.

`agents` shows the load and running agents of every machine; Enter opens
the selected one. `agents --once` prints it.

## Claude Remote Control

Two user services run `claude remote-control`, so the Claude mobile app and
claude.ai/code can start sessions on this guest. A server only offers the
directory it runs in:

- `claude-remote-control` runs in `~/workspace/homelab` and gives each session
  its own git worktree.
- `claude-remote-control-workspace` runs in `~/workspace`. Its sessions share
  that directory and can work in any project below it, so name the project in
  the first message.

Neither sets `--capacity`, so Claude's default of 32 sessions per server
applies; the practical limit is the guest's RAM. Sessions run with
`bypassPermissions`, matching the Codex daemon.

Archiving a session in the app frees its memory. Sessions started from the app
stop by themselves. One started in a terminal would only lose Remote Control, so
the `claude-close-archived` timer stops it within about a minute if it runs in
tmux, once it is idle; that also ends its tmux session. `claude --resume` still
opens the conversation. Worktrees are kept.

The Codex daemon is runtime state: install it once per guest with
`codex app-server daemon bootstrap --remote-control`. The `codex-daemon` user
service then starts it at every boot; stopping that service leaves the daemon
running.

Claude must trust a directory before a server can run there: run `claude` in
it once and accept the prompt. The servers use the developer's Claude login
(runtime data); if it lapses, run `claude` once interactively and restart both.

`just switch vm` does not restart a running server, because that ends its
sessions. Apply unit changes with
`systemctl --user restart claude-remote-control claude-remote-control-workspace`
when no session is active.

The units come from `modules/home-manager/claude-remote-control.nix`. The
laptop uses the same module for `~/projects`, `~/nixos` and `~/homelab`.

`modules/nixos/claude-settings.nix` writes `/etc/claude-code/managed-settings.json`
on every host: sessions default to `bypassPermissions` and accept messages from
other sessions. Claude otherwise holds messages between bypassing and prompting
sessions for approval.

The laptop does not idle-suspend on AC so
that those servers stay reachable; battery idle and closing the lid still
suspend it.

## Browser and screenshots

The VM enables `agent-browser` in `home/rupan/vm.nix`. The Nix lock pins
Playwright MCP, its matching Chromium binaries, and the `playwright` CLI.
The module excludes Firefox and WebKit from the upstream browser bundle.
`agent-browser-mcp` starts Chromium headlessly on demand over stdio, with a
fresh isolated profile for each client and no listening port. DejaVu and emoji
fonts support screenshots without a desktop session.

Home Manager activation merges a `playwright` server into the developer's
Codex, Claude Code and OpenCode settings. It retains other settings and servers;
provider credentials remain runtime data. Restart existing agent sessions to
load the new tools. Other clients can use `agent-browser-mcp` as a stdio MCP
server, or run the `playwright` CLI from the shell.

Screenshots default to private session directories under
`~/.local/state/agent-browser/`. Agents should use page snapshots for interaction,
capture desktop and mobile screenshots for visual checks, inspect the resulting
images, and call `browser_close` when finished to release memory. The pinned MCP
version has no idle-timeout flag. Closing the client also closes its browser.
Profiles are disposable; authenticated testing can pass a dedicated
`--storage-state` file rather than sharing a personal browser profile.

Verify navigation, a JavaScript button click, and both screenshot sizes with:

```sh
agent-browser-check --output-dir ~/.local/state/agent-browser/acceptance --url https://example.com
```

The check uses a loopback HTTP fixture, verifies the resulting PNG dimensions,
retains `desktop.png` and `mobile.png`, and closes the browser. Omit `--url` for
an offline check. Inspect both images separately to verify visual rendering.
Registration preservation and failure cases are tested by
`lib/agent-browser/test_register.py` with the activation interpreter (Python
plus `tomlkit`).

To remove the integration, disable `agent-browser.enable`, rebuild the VM,
and remove only the `playwright` server from `.codex/config.toml`,
`.claude.json`, and `.config/opencode/opencode.json`. These mutable entries
survive a system-generation rollback; they refer to the user's current profile.

## Build and access

Build the installed BIOS qcow2 image with:

```sh
nix build .#nixosConfigurations.vm.config.system.build.qcow2
```

This produces `result/nixos.qcow2`. Building is safe; installing that image over
an existing VM disk is destructive and requires explicit replacement authorization.
Use the homelab workspace runbook and its Rupan-specific domain XML for installation.
Do not use the Ubuntu cloud-image workspace provisioner for this guest.

The installation artifact is 16 GiB; the closure outgrew 8 GiB in January 2027. Expand its installed copy to 256 GiB with
`qemu-img resize` before boot; the guest grows its partition and ext4 filesystem
on first boot. Building a compact artifact also avoids the pinned LKL builder's
[large-volume hang](https://github.com/lkl/linux/issues/466), caused by its small
internal kernel memory allocation. Increasing `memSize` only changes the later
bootloader-installation VM and does not increase the filesystem copier's memory.

Connect through the actual hypervisor:

```sh
ssh -J rupan@10.0.30.14 developer@172.31.10.2
```

Run agents inside tmux. User linger and `KillUserProcesses = false` keep the
terminal and its processes alive after an SSH disconnect. Reattach after
reconnecting. A guest reboot terminates running processes; saved conversations
can be resumed, but tmux does not preserve a live process across reboot.

For subsequent updates, copy or clone this configuration onto the guest, retain
the lock file, and build/switch the `vm` target inside the guest.
After landing the source with `just ship`, run `just switch vm` from the clean
main checkout. This retains the activation lock and cascade guard and uses the
guest's one-build/two-core limits. It does not restart the guest.
The guest's developer account has administrative access within this VM only.
No unattended update service or laptop deployment branch controls this host.

## T3 Code and GPU jobs

Home Manager runs the pinned T3 server on loopback, port 3774 on each VM
and 3773 on the laptop. The laptop reaches `vm` at 3774 `vm2` at 3775
and `vm3` at 3776
through tunnels over their SSH aliases. Keep the desktop's embedded environment disabled when using these
services. Use NixOS to update the server and desktop together. T3 account
links, project data and provider credentials remain in the user's home.
Check both endpoints after a switch and check T3 Connect separately.

For shared repositories use repository grouping and clean default-branch
auto-pull. In the desktop client's Environments settings prefer the VM and
set the laptop to manual for hardware and desktop work. Client settings
are independent on other devices.

Both machines expose the gpu-pool skill and CLI. Enroll a separate agent key
per machine with gpu-pool login. The VM submits jobs only. GPU lending and
the idle helper remain laptop-specific. Check gpu-pool status before use.

Every machine also has `pool` and the poolhouse skill, for the compute pool at
`pool.rupan.dev` that is replacing the GPU hub and already holds the homelab's
GPUs. Make a key per machine with `pool key create MACHINE` where a member is
signed in, and pass it to `pool login https://pool.rupan.dev` on standard input.
`pkgs/poolhouse` pins the client's commit.
