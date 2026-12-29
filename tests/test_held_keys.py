"""A key held down on a button of the photo presses it once. Needs PySide6, skipped without."""
import importlib.util
import os
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
# What Qt sends for a key held down: press, then release and press with each repeat, then release.
HOLD = """
import sys
from PySide6.QtCore import QEvent, Qt, QUrl
from PySide6.QtGui import QGuiApplication, QKeyEvent
from PySide6.QtQuick import QQuickView

app = QGuiApplication(sys.argv)
view = QQuickView()
view.engine().addImportPath(sys.argv[1] + "/tests/stubs")
view.setSource(QUrl.fromLocalFile(sys.argv[1] + "/tests/held/Bar.qml"))
view.show()
view.requestActivate()
app.processEvents()
key = Qt.Key[sys.argv[2]]

def send(kind, is_repeat):
    app.sendEvent(view, QKeyEvent(kind, key, Qt.NoModifier, "", is_repeat))
    app.processEvents()

send(QEvent.KeyPress, False)
for _ in range(3):
    send(QEvent.KeyRelease, True)
    send(QEvent.KeyPress, True)
send(QEvent.KeyRelease, False)
print("hidden", view.rootObject().property("hidden"))
"""


@unittest.skipUnless(importlib.util.find_spec("PySide6"), "PySide6 is missing")
class HeldKeys(unittest.TestCase):
    def test_hides_once(self):
        for key in ("Key_Space", "Key_Return", "Key_Enter"):
            with self.subTest(key=key):
                run = subprocess.run([sys.executable, "-c", HOLD, str(ROOT), key], text=True,
                                     capture_output=True, timeout=60,
                                     env={**os.environ, "QT_QPA_PLATFORM": "offscreen"})
                self.assertIn("hidden 1\n", run.stdout, run.stderr)


if __name__ == "__main__":
    unittest.main()
