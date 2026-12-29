#!/usr/bin/env python3
"""Carries out the commands of qactl.py inside a QA session, and runs its photo server.

Started by qa-desktop.sh in the jail of qa-session.sh, never by hand: it presses keys and takes
pictures of whatever desktop it runs on.
"""
import json
import os
import socket
import subprocess
import sys
import threading
import time
from pathlib import Path

import gi

gi.require_version("Atspi", "2.0")
from gi.repository import Atspi, Gio, GLib  # noqa: E402
from PIL import Image  # noqa: E402

WORK = Path("/work")
SERVER_PORT = "2283"
KEY_FILE = Path("/app/scripts/qa-key.txt")
WALLET = "kdewallet"
# KWallet takes a hash of this length for the password.
WALLET_HASH = bytes(56)
TYPE_DELAY_MS = 40
# Between moving, pressing and releasing, as a hand does it.
HAND_S = 0.15
# Until the desktop has drawn what a command changed.
DRAW_S = 0.5
WAIT_S = 60
POLL_S = 0.5
CALL_MS = 20_000
# The widget as somebody else has left it: on the desktop, not set up.
PLACE = 'desktops()[0].addWidget("io.github.shrippen.immich-photo-widget", 460, 130, 520, 420)'
# QImage::Format of KWin's picture -> the order of its bytes; the fourth is dropped
PIXELS = {4: "BGRA", 5: "BGRA", 6: "BGRA", 16: "RGBA", 17: "RGBA", 18: "RGBA"}
# What a screen reader calls to use something, in this order.
ACTIONS = ("press", "toggle", "click", "activate", "showmenu")


class Failed(Exception):
    """Told to the testing person."""


# ---------------------------------------------------------------------------
# Screen, mouse and keys
# ---------------------------------------------------------------------------

def bus():
    return Gio.bus_get_sync(Gio.BusType.SESSION)


def shot(args):
    """KWin writes the raw picture into a pipe."""
    reader, writer = os.pipe()
    files = Gio.UnixFDList.new()
    number = files.append(writer)
    os.close(writer)
    parts = []

    def read():
        with open(reader, "rb") as pipe:
            parts.append(pipe.read())

    thread = threading.Thread(target=read, daemon=True)
    thread.start()
    options = GLib.Variant("(a{sv}h)", ({"include-cursor": GLib.Variant("b", True)}, number))
    answer, _ = bus().call_with_unix_fd_list_sync(
        "org.kde.KWin", "/org/kde/KWin/ScreenShot2", "org.kde.KWin.ScreenShot2", "CaptureWorkspace",
        options, None, Gio.DBusCallFlags.NONE, CALL_MS, files)
    del files  # the pipe ends with its last writer
    thread.join()

    about = answer.unpack()[0]
    size = about["width"], about["height"]
    order = PIXELS.get(about["format"])
    if order is None:
        raise Failed(f"unknown picture format {about['format']}")
    image = Image.frombuffer("RGBA", size, parts[0], "raw", order, about["stride"], 1)
    name = f"shot-{args['shot']:03}.png"
    image.convert("RGB").save(WORK / name)
    return name


def hand(*words):
    done = subprocess.run(["xdotool", *map(str, words)], check=True, stderr=subprocess.PIPE, text=True)
    # Of an unknown key it only complains.
    if done.stderr:
        raise Failed(done.stderr.strip())
    time.sleep(HAND_S)


def click(args):
    hand("mousemove", args["x"], args["y"])
    hand("click", "--repeat", 2 if args["double"] else 1, 3 if args["right"] else 1)


def drag(args):
    hand("mousemove", args["x1"], args["y1"])
    hand("mousedown", 1)
    # In steps, so that what is dragged follows.
    for part in range(1, 11):
        hand("mousemove", *(round(args[a + "1"] + (args[a + "2"] - args[a + "1"]) * part / 10) for a in "xy"))
    hand("mouseup", 1)


def hover(args):
    hand("mousemove", args["x"], args["y"])


def scroll(args):
    hover(args)
    hand("click", "--repeat", args["steps"], 4 if args["direction"] == "up" else 5)


def key(args):
    hand("key", *args["keys"].split())


def write(args):
    hand("type", "--delay", TYPE_DELAY_MS, "--", args["text"])


# ---------------------------------------------------------------------------
# What a screen reader sees
# ---------------------------------------------------------------------------

def nodes(node, depth=0):
    """(depth, node) of everything that shows."""
    for i in range(node.get_child_count()):
        try:
            child = node.get_child_at_index(i)
            # A program itself has no state.
            if child is None or depth > 0 and not child.get_state_set().contains(Atspi.StateType.SHOWING):
                continue
        except GLib.Error:
            continue  # gone meanwhile
        yield depth, child
        yield from nodes(child, depth + 1)


def everything():
    return nodes(Atspi.get_desktop(0))


def described(node):
    states = node.get_state_set()
    marks = [name for name, state in (("focus", Atspi.StateType.FOCUSED), ("on", Atspi.StateType.CHECKED))
             if states.contains(state)]
    about = node.get_description()
    return f"{node.get_role_name()} '{node.get_name()}'" + (f" ({about})" if about else "") \
        + (f" [{', '.join(marks)}]" if marks else "")


def tree(_args):
    # Unnamed groups only make it long.
    return "\n".join("  " * depth + described(node) for depth, node in everything()
                     if node.get_name() or node.get_role_name() not in ("filler", "panel", "layered pane"))


def matching(args):
    found = [node for _, node in everything()
             if args["name"].lower() in (node.get_name() or "").lower()
             and args["role"] in (None, node.get_role_name())]
    if not found:
        raise Failed(f"nothing named '{args['name']}'")
    return found


def find(args):
    return "\n".join(described(node) for node in matching(args))


def press(args):
    for node in matching(args):
        names = [Atspi.Action.get_action_name(node, i).lower() for i in range(Atspi.Action.get_n_actions(node))]
        wanted = next((a for a in ACTIONS if a in names), None)
        if wanted:
            # Named before: it may be gone afterwards.
            name = described(node)
            Atspi.Action.do_action(node, names.index(wanted))
            return "pressed " + name
    raise Failed(f"'{args['name']}' cannot be pressed")


def text(args):
    node = matching(args)[0]
    try:
        return Atspi.Text.get_text(node, 0, Atspi.Text.get_character_count(node))
    except GLib.Error:
        return node.get_name()


class Heard:
    """What had the keyboard last, as told by the programs. A menu is in no list of windows: a
    screen reader learns of its entries only this way."""

    def __init__(self):
        self._last = None
        self._listener = Atspi.EventListener.new(self._hear)
        for event in ("object:state-changed:focused", "object:state-changed:selected"):
            self._listener.register(event)

    def _hear(self, event):
        if event.detail1:
            self._last = event.source

    def menu_entry(self):
        """The entry of an open menu that has the keyboard, or None."""
        while GLib.MainContext.default().iteration(False):
            pass
        try:
            if self._last and "menu" in self._last.get_role_name() \
                    and self._last.get_state_set().contains(Atspi.StateType.SHOWING):
                return self._last
        except GLib.Error:
            pass  # closed meanwhile
        return None


def focus(heard):
    entry = heard.menu_entry()
    if entry:
        return described(entry)
    found = [node for _, node in everything() if node.get_state_set().contains(Atspi.StateType.FOCUSED)]
    # The window has it, too; the innermost comes last.
    return described(found[-1]) if found else "nothing has the keyboard"


# ---------------------------------------------------------------------------
# The photo server
# ---------------------------------------------------------------------------

class PhotoServer:
    def __init__(self):
        self._process = None
        self._key, self._next_key = KEY_FILE.read_text().split()

    def switch(self, args):
        if args["state"] != "on":
            self._stop()
        if args["state"] == "newkey":
            self._key = self._next_key
        if args["state"] != "off":
            self._start()

    def _start(self):
        if self._process:
            return
        env = dict(os.environ, DEMO_KEY=self._key, DEMO_TODAY=os.environ["QA_TODAY"])
        self._process = subprocess.Popen(
            [sys.executable, "-B", "/app/demo/server.py", "/app/files/pictures", os.environ["QA_LANG"], SERVER_PORT],
            env=env, stdout=subprocess.PIPE)
        self._process.stdout.readline()

    def _stop(self):
        if self._process:
            self._process.kill()
            self._process.wait()
            self._process = None


# ---------------------------------------------------------------------------
# The session
# ---------------------------------------------------------------------------

def open_wallet():
    """As the sign-in to Plasma does it (pam_kwallet): ksecretd reads the password's hash from a
    pipe and the environment from a socket, and nobody is asked for a password."""
    reader, writer = os.pipe()
    path = os.environ["XDG_RUNTIME_DIR"] + "/wallet"
    with socket.socket(socket.AF_UNIX) as listener:
        listener.bind(path)
        subprocess.Popen(["ksecretd", "--pam-login", str(reader), str(listener.fileno())],
                         pass_fds=(reader, listener.fileno()), env=dict(os.environ, PAM_KWALLET5_LOGIN=path))
        os.close(reader)
        os.write(writer, WALLET_HASH)
        os.close(writer)

        listener.listen()
        with socket.socket(socket.AF_UNIX) as client:
            client.connect(path)
            client.sendall("".join(f"{name}={value}\n" for name, value in os.environ.items()).encode())

    question = GLib.Variant("(ss)", ("org.freedesktop.Secret.Collection", "Locked"))
    for _ in range(int(WAIT_S / POLL_S)):
        try:
            answer = bus().call_sync("org.freedesktop.secrets", "/org/freedesktop/secrets/collection/" + WALLET,
                                     "org.freedesktop.DBus.Properties", "Get", question, None,
                                     Gio.DBusCallFlags.NONE, CALL_MS, None)
            if not answer.unpack()[0]:
                return
        except GLib.Error:
            pass  # not there yet
        time.sleep(POLL_S)
    sys.exit("qa_desk: the wallet stayed closed")


def run_in_plasma(script):
    """What the script prints."""
    answer = bus().call_sync("org.kde.plasmashell", "/PlasmaShell", "org.kde.PlasmaShell", "evaluateScript",
                             GLib.Variant("(s)", (script,)), None, Gio.DBusCallFlags.NONE, CALL_MS, None)
    return answer.unpack()[0].strip()


def wait_for_desktop():
    """Until Plasma has its panel."""
    for _ in range(int(WAIT_S / POLL_S)):
        try:
            if run_in_plasma("print(panels().length)") not in ("", "0"):
                return
        except GLib.Error:
            pass  # not there yet
        time.sleep(POLL_S)
    sys.exit("qa_desk: no panel")


def carry_out(commands, args):
    try:
        said = commands[args["command"]](args)
    except (Failed, GLib.Error, subprocess.CalledProcessError) as problem:
        return {"ok": False, "text": str(problem)}
    time.sleep(DRAW_S)
    return {"ok": True, "text": said or ""}


def main():
    Atspi.init()
    heard = Heard()
    server = PhotoServer()
    server.switch({"state": "on"})
    open_wallet()
    wait_for_desktop()
    if os.environ["QA_PLACED"]:
        run_in_plasma(PLACE)

    commands = {"shot": shot, "click": click, "drag": drag, "hover": hover, "scroll": scroll, "key": key,
                "type": write, "tree": tree, "find": find, "press": press, "text": text, "focus": lambda _args: focus(heard),
                "server": server.switch}
    with socket.socket(socket.AF_UNIX) as listener:
        listener.bind(str(WORK / "qa.sock"))
        listener.listen()
        (WORK / "ready").touch()
        while True:
            client, _ = listener.accept()
            with client, client.makefile("rw", encoding="utf-8") as stream:
                line = stream.readline()
                if line:
                    stream.write(json.dumps(carry_out(commands, json.loads(line))) + "\n")


if __name__ == "__main__":
    main()
