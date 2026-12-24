"""Checks the demo's scripts as far as they run without Plasma."""

import subprocess
import tempfile
import unittest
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


if __name__ == "__main__":
    unittest.main()
