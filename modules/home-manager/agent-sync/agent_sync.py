"""Share Claude's instructions and project memory between machines through Git.

Each machine holds a clone of one private repository. ~/.claude/CLAUDE.md and
every project's memory directory are links into that clone, and this script
commits, merges and pushes it. Project directories have different paths on the
laptop and the VMs, so memory is stored under a path-independent project key.
"""

import argparse
import fcntl
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import time
from pathlib import Path

INSTRUCTIONS = {
    "CLAUDE.md": ".claude/CLAUDE.md",
    "RTK.md": ".claude/RTK.md",
    "statusline-command.sh": ".claude/statusline-command.sh",
    "agent-profile.md": ".agent-profile.md",
}
WORKTREE = re.compile(r"-worktrees-")


def encode(path: Path) -> str:
    """The directory name Claude gives a project below ~/.claude/projects."""
    return re.sub(r"[^A-Za-z0-9]", "-", str(path))


class Sync:
    def __init__(self, home: Path, remote: str, host: str) -> None:
        self.home = home
        self.remote = remote
        self.host = host
        self.store = home / ".local/share/agent-shared"
        self.projects = home / ".claude/projects"
        self.replaced = home / ".local/state/agent-sync/replaced"
        # The VMs keep checkouts in ~/workspace; the laptop uses the home directory.
        self.workspace = home / "workspace"
        self.root = self.workspace if self.workspace.is_dir() else home

    def git(self, *args: str, check: bool = True) -> subprocess.CompletedProcess:
        return subprocess.run(
            [
                "git",
                "-c",
                f"user.name=agent-sync {self.host}",
                "-c",
                f"user.email=agent-sync@{self.host}",
                "-c",
                "commit.gpgsign=false",
                "-C",
                str(self.store),
                *args,
            ],
            check=check,
            capture_output=True,
            text=True,
            timeout=90,
        )

    def clone(self) -> None:
        if (self.store / ".git").is_dir():
            return
        self.store.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(
            ["git", "clone", "--quiet", self.remote, str(self.store)],
            check=True,
            timeout=90,
        )
        self.git("symbolic-ref", "HEAD", "refs/heads/main")

    def key(self, name: str) -> str | None:
        """Project key for a directory in ~/.claude/projects, None to skip it."""
        if WORKTREE.search(name):
            return None
        for root in dict.fromkeys((self.root, self.home)):
            prefix = encode(root)
            if name == prefix:
                return "home"
            if name.startswith(prefix + "-"):
                return name[len(prefix) + 1 :].removesuffix("--checkout") or None
        return None

    def backup(self, path: Path) -> Path:
        self.replaced.mkdir(parents=True, exist_ok=True)
        target = self.replaced / f"{time.time_ns()}-{encode(path)}"
        path.rename(target)
        return target

    def link(self, path: Path, target: Path) -> None:
        if path.is_symlink():
            if path.readlink() == target:
                return
            path.unlink()
        path.parent.mkdir(parents=True, exist_ok=True)
        path.symlink_to(target)

    def link_instructions(self) -> None:
        linked = self.replaced.parent / "linked"
        linked.mkdir(parents=True, exist_ok=True)
        for name, relative in INSTRUCTIONS.items():
            shared, path = self.store / "instructions" / name, self.home / relative
            if path.is_file() and not path.is_symlink():
                # An editor that replaces files turns our link into a file whose
                # content is the newest. On first contact the shared copy wins.
                if not shared.exists() or (linked / name).exists():
                    shared.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(path, shared)
                self.backup(path)
            if shared.exists():
                self.link(path, shared)
                (linked / name).touch()

    def adopt(self, memory: Path, shared: Path) -> None:
        """Merge a machine's own memory directory into the shared one."""
        for source in sorted(p for p in memory.rglob("*") if p.is_file()):
            target = shared / source.relative_to(memory)
            target.parent.mkdir(parents=True, exist_ok=True)
            if not target.exists():
                shutil.copy2(source, target)
            elif source.name == "MEMORY.md":
                lines = target.read_text().splitlines()
                lines += [
                    line
                    for line in source.read_text().splitlines()
                    if line.strip() and line not in lines
                ]
                target.write_text("\n".join(lines) + "\n")
            elif source.read_bytes() != target.read_bytes():
                if source.stat().st_mtime > target.stat().st_mtime:
                    shutil.copy2(source, target)
        self.backup(memory)

    def local_projects(self) -> list[str]:
        """Names of project directories that should have their shared memory."""
        names = {p.name for p in self.projects.iterdir() if p.is_dir()}
        if self.root == self.home:
            prefix = encode(self.home)
            for shared in (self.store / "memory").glob("*"):
                names.add(
                    prefix if shared.name == "home" else f"{prefix}-{shared.name}"
                )
        else:
            paths = [self.workspace, self.home / "nixos"]
            for pattern in ("*", "projects/*", "projects/*/*"):
                for path in self.workspace.glob(pattern):
                    if path.name == ".checkout" or (path / ".git").exists():
                        paths.append(path)
                    if (path / ".checkout").is_dir():
                        paths.append(path / ".checkout")
            names.update(encode(path) for path in paths if path.is_dir())
        return sorted(names)

    def link_memory(self) -> None:
        self.projects.mkdir(parents=True, exist_ok=True)
        for name in self.local_projects():
            key = self.key(name)
            if key is None:
                continue
            memory, shared = (
                self.projects / name / "memory",
                self.store / "memory" / key,
            )
            if memory.is_dir() and not memory.is_symlink():
                if any(p.is_file() for p in memory.rglob("*")):
                    self.adopt(memory, shared)
                elif shared.is_dir():
                    self.backup(memory)
            if shared.is_dir():
                self.link(memory, shared)

    def commit(self, message: str) -> None:
        self.git("add", "--all")
        if self.git("diff", "--cached", "--quiet", check=False).returncode:
            self.git("commit", "--quiet", "--message", message)

    def exchange(self) -> None:
        attributes = self.store / ".gitattributes"
        if not attributes.exists():
            attributes.write_text("*.md merge=union\n")
        for _ in range(4):
            self.commit(f"Update from {self.host}")
            self.git("fetch", "--quiet", "origin")
            if not self.git(
                "rev-parse", "--verify", "--quiet", "origin/main", check=False
            ).returncode:
                merge = self.git(
                    "merge",
                    "--quiet",
                    "--no-edit",
                    "--allow-unrelated-histories",
                    "origin/main",
                    check=False,
                )
                if merge.returncode:
                    if not (self.store / ".git/MERGE_HEAD").exists():
                        # An agent wrote a file between the commit and the merge.
                        continue
                    # Only edit-versus-delete is left after a union merge. Git
                    # leaves the edited file in place, so keep it.
                    self.commit(f"Merge into {self.host}")
            if not self.git(
                "push", "--quiet", "origin", "main", check=False
            ).returncode:
                return
        raise RuntimeError("could not merge and push after four attempts")

    def run(self) -> None:
        state = self.replaced.parent
        state.mkdir(parents=True, exist_ok=True)
        with (state / "lock").open("w") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            self.clone()
            self.link_instructions()
            self.link_memory()
            self.exchange()
            self.link_instructions()
            self.link_memory()


def fill(current: dict, defaults: dict) -> dict:
    """Add missing keys only; a choice made on the machine stays."""
    result = dict(current)
    for key, value in defaults.items():
        if key not in result:
            result[key] = value
        elif isinstance(value, dict) and isinstance(result[key], dict):
            result[key] = fill(result[key], value)
    return result


def fill_file(path: Path, defaults: dict) -> None:
    current = json.loads(path.read_text()) if path.exists() else {}
    merged = fill(current, defaults)
    if merged == current:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(f"{path.name}.agent-sync")
    temporary.touch(mode=0o600)
    temporary.write_text(json.dumps(merged, indent=2) + "\n")
    os.replace(temporary, path)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--remote")
    parser.add_argument("--defaults", type=Path)
    args = parser.parse_args()
    home = Path.home()
    if args.defaults:
        defaults = json.loads(args.defaults.read_text())
        fill_file(home / ".claude/settings.json", defaults["settings"])
        fill_file(home / ".claude.json", {"mcpServers": defaults["mcpServers"]})
    if args.remote:
        try:
            Sync(home, args.remote, socket.gethostname()).run()
        except (RuntimeError, subprocess.SubprocessError) as error:
            detail = getattr(error, "stderr", None) or ""
            sys.exit(f"agent-sync: {error}\n{detail}".strip())


if __name__ == "__main__":
    main()
