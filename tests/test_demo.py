"""Checks the demo's scripts as far as they run without Plasma."""

import json
import os
import struct
import subprocess
import sys
import tempfile
import unittest
import urllib.error
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Like KWin: goes on for a moment after its parent has ended, and writes a file.
LATE_WRITER = """
source "$1/demo/session.sh"
setsid timeout 20 bash -c '(trap "" TERM; touch "$0/started"; sleep 1; touch "$0/late") & wait' "$2" &
SESSION=$!
until [[ -e "$2/started" ]]; do sleep 0.05; done
end_session "$SESSION"
[[ -e "$2/late" ]]
"""


class EndSession(unittest.TestCase):
    def test_waits_for_every_process(self):
        with tempfile.TemporaryDirectory() as folder:
            done = subprocess.run(["bash", "-c", LATE_WRITER, "test", ROOT, folder], check=False)
            self.assertEqual(done.returncode, 0, "a process of the session was still running")


class DemoServer(unittest.TestCase):
    """demo/server.py answers what the widget asks Immich for; the pictures are only their heads."""

    @classmethod
    def setUpClass(cls):
        folder = tempfile.TemporaryDirectory()
        cls.addClassCleanup(folder.cleanup)
        world = json.loads((ROOT / "demo" / "world.json").read_text(encoding="utf-8"))
        for photo in world["gallery"]["photos"]:
            head = b"\x89PNG\r\n\x1a\n\0\0\0\rIHDR" + struct.pack(">II", 640, 960)
            (Path(folder.name) / f"{photo['id']}.png").write_bytes(head)

        env = dict(os.environ, DEMO_KEY="right", DEMO_TODAY="2026-12-29")
        server = subprocess.Popen([sys.executable, "-B", ROOT / "demo" / "server.py", folder.name, "en"],
                                  env=env, stdout=subprocess.PIPE, text=True)
        cls.addClassCleanup(server.stdout.close)
        cls.addClassCleanup(server.wait)
        cls.addClassCleanup(server.kill)
        cls.base = f"http://127.0.0.1:{server.stdout.readline().split()[1]}/api/"

    def ask(self, path, body=None, key="right"):
        data = None if body is None else json.dumps(body).encode()
        request = urllib.request.Request(self.base + path, data, {"x-api-key": key})
        with urllib.request.urlopen(request, timeout=10) as answer:
            return json.load(answer)

    def found(self, path, **query):
        return [a["id"] for a in self.ask(path, query)["assets"]["items"]]

    def test_wrong_key(self):
        self.assertEqual(self.ask("server/ping", key="wrong"), {"res": "pong"})
        with self.assertRaises(urllib.error.HTTPError) as caught:
            self.ask("albums", key="wrong")
        self.assertEqual(caught.exception.code, 401)
        caught.exception.close()

    def test_on_this_day(self):
        years = {m["data"]["year"]: [a["id"] for a in m["assets"]] for m in self.ask("memories?for=2026-12-29")}
        self.assertEqual(years, {2025: ["tent"], 2024: ["forest"]})
        self.assertEqual(self.ask("memories?for=2026-12-30"), [])

    def test_theme(self):
        self.assertEqual(self.found("search/smart", query="flowers", size=1), ["poppies"])

    def test_time(self):
        self.assertEqual(self.found("search/metadata", takenBefore="2025-01-01T00:00:00.000Z"), ["forest"])
        self.assertEqual(self.found("search/metadata", createdAfter="2026-12-24T00:00:00.000Z"), ["poppies"])

    def test_pages(self):
        first = self.ask("search/metadata", {"size": 6})["assets"]
        second = self.ask("search/metadata", {"size": 6, "cursor": first["nextCursor"]})["assets"]
        self.assertEqual(len({a["id"] for a in first["items"] + second["items"]}), 10)
        self.assertIsNone(second["nextCursor"])

    def test_shared_album(self):
        shared = [a["id"] for a in self.ask("albums") if a["shared"]]
        self.assertEqual(shared, ["graufeld"])


if __name__ == "__main__":
    unittest.main()
