import subprocess
import tempfile
import unittest
from pathlib import Path

from agent_sync import Sync, encode, fill


class AgentSyncTest(unittest.TestCase):
    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        base = Path(temporary.name)
        self.remote = base / "shared.git"
        subprocess.run(
            ["git", "init", "--quiet", "--bare", "-b", "main", str(self.remote)],
            check=True,
        )
        self.laptop = self.machine(base / "laptop")
        (base / "vm/workspace/homelab/.git").mkdir(parents=True)
        (base / "vm/workspace/projects/app/.checkout/.git").mkdir(parents=True)
        self.vm = self.machine(base / "vm")

    def machine(self, home: Path) -> Sync:
        home.mkdir(exist_ok=True)
        return Sync(home, str(self.remote), home.name)

    def memory(self, sync: Sync, project: str) -> Path:
        return sync.projects / encode(sync.root / project) / "memory"

    def write(self, sync: Sync, project: str, **files: str) -> Path:
        memory = self.memory(sync, project)
        memory.mkdir(parents=True, exist_ok=True)
        for name, text in files.items():
            (memory / f"{name}.md").write_text(text)
        return memory

    def sync(self, *machines: Sync) -> None:
        for machine in machines:
            machine.run()

    def test_merges_existing_memory_of_the_same_project(self) -> None:
        self.write(self.laptop, "homelab", MEMORY="- a\n", a="from laptop")
        self.write(self.vm, "homelab", MEMORY="- b\n", b="from vm")
        self.sync(self.laptop, self.vm, self.laptop)
        for machine in (self.laptop, self.vm):
            memory = self.memory(machine, "homelab")
            self.assertEqual(
                sorted((memory / "MEMORY.md").read_text().split("\n")),
                ["", "- a", "- b"],
            )
            self.assertEqual((memory / "a.md").read_text(), "from laptop")
            self.assertEqual((memory / "b.md").read_text(), "from vm")

    def test_maps_vm_checkouts_to_laptop_projects(self) -> None:
        self.write(self.laptop, "projects/app", note="x")
        self.sync(self.laptop, self.vm)
        self.assertEqual(
            (self.memory(self.vm, "projects/app/.checkout") / "note.md").read_text(),
            "x",
        )

    def test_concurrent_edits_and_deletes_keep_every_written_fact(self) -> None:
        self.write(self.laptop, "homelab", MEMORY="- a\n", old="1", gone="1")
        self.sync(self.laptop, self.vm)
        self.write(self.vm, "homelab", MEMORY="- a\n- vm\n", old="edited")
        (self.memory(self.vm, "homelab") / "gone.md").unlink()
        self.write(self.laptop, "homelab", MEMORY="- a\n- laptop\n")
        (self.memory(self.laptop, "homelab") / "old.md").unlink()
        self.sync(self.laptop, self.vm, self.laptop)
        for machine in (self.laptop, self.vm):
            memory = self.memory(machine, "homelab")
            index = (memory / "MEMORY.md").read_text()
            self.assertIn("- vm", index)
            self.assertIn("- laptop", index)
            self.assertNotIn("<<<<", index)
            self.assertEqual((memory / "old.md").read_text(), "edited")
            self.assertFalse((memory / "gone.md").exists())

    def test_instructions_survive_an_editor_replacing_the_link(self) -> None:
        path = self.laptop.home / ".claude/CLAUDE.md"
        path.parent.mkdir(parents=True)
        path.write_text("one")
        other = self.vm.home / ".claude/CLAUDE.md"
        other.parent.mkdir(parents=True)
        other.write_text("stale")
        self.sync(self.laptop, self.vm)
        self.assertEqual(other.read_text(), "one")
        other.unlink()
        other.write_text("two")
        self.sync(self.vm, self.laptop)
        self.assertEqual(path.read_text(), "two")
        self.assertTrue(other.is_symlink())

    def test_ignores_worktrees_and_unrelated_directories(self) -> None:
        home = encode(self.vm.home)
        for name in (
            f"{home}-workspace-homelab--claude-worktrees-x",
            f"{home}-workspace-homelab--worktrees-x",
            "-tmp-x",
        ):
            self.assertIsNone(self.vm.key(name), name)
        self.assertEqual(self.vm.key(f"{home}-nixos"), "nixos")
        self.assertEqual(self.vm.key(f"{home}-workspace"), "home")

    def test_defaults_never_replace_a_local_choice(self) -> None:
        self.assertEqual(
            fill({"a": 1, "b": {"x": False}}, {"a": 2, "b": {"x": True, "y": 3}}),
            {"a": 1, "b": {"x": False, "y": 3}},
        )


if __name__ == "__main__":
    unittest.main()
