"""Checks code/keystore.sh with a secret-tool that keeps its entries in a folder."""

import os
import subprocess
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent.parent / "contents" / "code" / "keystore.sh"
NOT_INSTALLED = 127

# secret-tool lookup|store [--label=…] service S server URL; also writes down its arguments.
SECRET_TOOL = """#!/bin/sh
echo "$*" >> "$STORE/arguments"
for server; do :; done
entry="$STORE/$(printf %s "$server" | cksum | cut -d' ' -f1)"
case "$1" in
    lookup) cat "$entry" 2>/dev/null ;;
    store) cat > "$entry" ;;
esac
"""


class KeyStore(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = Path(folder.name)
        tool = self.folder / "secret-tool"
        tool.write_text(SECRET_TOOL, encoding="utf-8")
        tool.chmod(0o755)

    def run_script(self, *args, key="", path=None):
        env = {"PATH": path or f"{self.folder}:{os.environ['PATH']}", "STORE": str(self.folder)}
        if key:
            env["IMMICH_KEY"] = key
        return subprocess.run(["/bin/sh", str(SCRIPT), *args], env=env, capture_output=True, text=True)

    def test_one_key_per_server(self):
        for server, key in (("https://a.example", "key a"), ("https://b.example", "it's $b")):
            self.assertEqual(self.run_script("store", server, key=key).returncode, 0)

        self.assertEqual(self.run_script("load", "https://a.example").stdout, "key a")
        self.assertEqual(self.run_script("load", "https://b.example").stdout, "it's $b")

    def test_no_key_yet(self):
        self.assertEqual(self.run_script("load", "https://a.example").returncode, 1)

    def test_key_is_no_argument(self):
        # Every user of the machine can read the arguments of a running program.
        self.run_script("store", "https://a.example", key="topsecret")
        self.assertNotIn("topsecret", (self.folder / "arguments").read_text(encoding="utf-8"))

    def test_tool_is_missing(self):
        self.assertEqual(self.run_script("load", "https://a.example", path="/nowhere").returncode, NOT_INSTALLED)

    def test_configuration_has_no_key(self):
        settings = SCRIPT.parent.parent / "config" / "main.xml"
        self.assertNotIn("apiKey", settings.read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
