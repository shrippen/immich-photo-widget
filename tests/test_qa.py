"""Starts a QA session (scripts/qa-session.sh). Only where Plasma is installed, not in CI."""

import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCRIPT = ROOT / "scripts" / "qa-session.sh"
TOOLS = ("bwrap", "bsdtar", "xdotool", "kwin_wayland", "plasmashell", "ksecretd", "rsvg-convert", "magick")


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

    def family(self, pid):
        """A process and all its descendants."""
        children = subprocess.run(["pgrep", "-P", pid], capture_output=True, text=True, check=False).stdout.split()
        return [pid] + [p for child in children for p in self.family(child)]

    def test_tells_an_unknown_key(self):
        self.assertEqual(self.qa("key", "NoSuchKey").returncode, 1)
        self.assertIn("NoSuchKey FAILED", (self.work / "actions.log").read_text())

    def test_hears_a_menu(self):
        self.qa("click", "200", "500", "--right")
        self.qa("key", "Down")
        self.assertIn("menu item", self.qa("focus").stdout)
        self.qa("key", "Escape")

    def test_shows_the_widget(self):
        name = self.qa("shot").stdout.strip()
        self.assertTrue((self.work / name).stat().st_size > 0)
        self.assertIn("Step 1 of 3", self.qa("tree").stdout)
        self.assertIn(" tree\n", (self.work / "actions.log").read_text())

    def test_shows_true_colours(self):
        # The bar above the current step has the blue of Breeze.
        name = self.qa("shot").stdout.strip()
        pixels = subprocess.run(["magick", self.work / name, "-crop", "104x3+563+137", "-resize", "1x1!", "-depth", "8",
                                 "rgb:-"], capture_output=True, check=True).stdout
        self.assertGreater(pixels[2], pixels[0], "red and blue have changed places")

    def test_sees_no_own_files(self):
        root = Path(f"/proc/{self.inside()}/root")
        self.assertEqual({p.name for p in (root / "home").iterdir()}, {"run", "user"})
        for folder in (ROOT, Path.home()):
            self.assertFalse((root / str(folder).lstrip("/")).exists(), folder)

    def test_stop_leaves_nothing(self):
        other = self.work.parent / "other"
        subprocess.run([SCRIPT, "start", other], check=True, capture_output=True)
        family = self.family((other / "pid").read_text().strip())
        self.assertGreater(len(family), 5)
        subprocess.run([other / "qa", "stop"], check=True)
        self.assertEqual([pid for pid in family if Path(f"/proc/{pid}").exists()], [])

    def test_starts_together(self):
        # Each packs the widget into the same file.
        folders = [self.work.parent / f"together-{n}" for n in range(4)]
        started = [subprocess.Popen([SCRIPT, "start", folder], stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, text=True)
                   for folder in folders]
        problems = [process.communicate()[1] for process in started]
        for folder in folders:
            subprocess.run([SCRIPT, "stop", folder], check=True)
        self.assertEqual([(process.returncode, problem) for process, problem in zip(started, problems)], [(0, "")] * 4)

    def test_has_no_network(self):
        links = Path(f"/proc/{self.inside()}/net/dev").read_text().splitlines()[2:]
        self.assertEqual([link.split(":")[0].strip() for link in links], ["lo"])


if __name__ == "__main__":
    unittest.main()
