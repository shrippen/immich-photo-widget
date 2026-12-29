"""Starts a QA session (scripts/qa-session.sh). Only where Plasma is installed, not in CI."""

import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts" / "qa-session.sh"
TOOLS = ("bwrap", "bsdtar", "xdotool", "kwin_wayland", "plasmashell", "ksecretd", "rsvg-convert")


@unittest.skipUnless(all(map(shutil.which, TOOLS)), "needs Plasma")
class Session(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        folder = tempfile.TemporaryDirectory()
        cls.addClassCleanup(folder.cleanup)
        cls.work = Path(folder.name) / "session"
        cls.addClassCleanup(subprocess.run, [SCRIPT, "stop", cls.work], check=False)
        subprocess.run([SCRIPT, "start", cls.work, "en", "--placed"], check=True, capture_output=True)

    def qa(self, *words):
        return subprocess.run([self.work / "qa", *words], capture_output=True, text=True, check=False)

    def inside(self):
        """The pid of the desk, seen from outside."""
        found = subprocess.run(["pgrep", "-f", "^python3 -B /app/scripts/qa_desk.py"], capture_output=True, text=True,
                               check=True).stdout.split()
        return next(pid for pid in found if f"{self.work}\0" in self.origin(pid))

    def origin(self, pid):
        """The command lines of a process and all its parents."""
        lines = ""
        while pid != "0":
            lines += Path(f"/proc/{pid}/cmdline").read_text(errors="replace")
            pid = Path(f"/proc/{pid}/stat").read_text().rpartition(")")[2].split()[1]
        return lines

    def test_shows_the_widget(self):
        self.assertEqual(self.qa("shot").stdout.strip(), "shot-001.png")
        self.assertTrue((self.work / "shot-001.png").stat().st_size > 0)
        self.assertIn("Step 1 of 3", self.qa("tree").stdout)
        self.assertIn("shot=1 tree", (self.work / "actions.log").read_text())

    def test_sees_no_own_files(self):
        root = Path(f"/proc/{self.inside()}/root")
        self.assertEqual({p.name for p in (root / "home").iterdir()}, {"run", "user"})
        for folder in (ROOT, Path.home()):
            self.assertFalse((root / str(folder).lstrip("/")).exists(), folder)

    def test_stop_leaves_nothing(self):
        other = self.work.parent / "other"
        subprocess.run([SCRIPT, "start", other], check=True, capture_output=True)
        pid = (other / "pid").read_text().strip()
        subprocess.run([other / "qa", "stop"], check=True)
        left = subprocess.run(["pgrep", "-s", pid], capture_output=True, text=True, check=False)
        self.assertEqual(left.stdout, "")

    def test_has_no_network(self):
        links = Path(f"/proc/{self.inside()}/net/dev").read_text().splitlines()[2:]
        self.assertEqual([link.split(":")[0].strip() for link in links], ["lo"])


if __name__ == "__main__":
    unittest.main()
