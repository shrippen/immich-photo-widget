#!/usr/bin/env python3
"""Mouse, keys and eyes of a testing person in a QA session (scripts/qa-session.sh).

Runs through the wrapper of the session:

    ./qa shot                              picture of the screen: shot-<n>.png, prints its name
    ./qa click X Y [--right] [--double]
    ./qa drag X1 Y1 X2 Y2                  press, move, release
    ./qa hover X Y
    ./qa scroll X Y up|down [STEPS]
    ./qa key KEYS                          e.g. Return, Tab, ctrl+a, Escape
    ./qa type TEXT                         into the field that has the focus
    ./qa server on|off|newkey              switches the photo server; newkey: only the second key of
                                           qa-key.txt is right from now on
    ./qa stop                              ends the session

What a screen reader sees:

    ./qa tree                              role 'name' of everything shown
    ./qa find [--role R] NAME              what has NAME in its name, any case
    ./qa press [--role R] NAME             presses the first of these
    ./qa text [--role R] NAME              its text
    ./qa focus                             what has the keyboard

Coordinates are pixels of the picture. actions.log keeps every command with its time and the
number of the last picture, FAILED where it did not work.
"""
import argparse
import json
import os
import re
import shlex
import socket
import sys
import time
from pathlib import Path

SOCKET = "qa.sock"
SHOT = re.compile(r"shot-(\d+)\.png")


def parser():
    top = argparse.ArgumentParser(prog="qa", description=__doc__,
                                  formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = top.add_subparsers(dest="command", required=True, metavar="COMMAND")
    for name in ("shot", "tree", "focus"):
        sub.add_parser(name)
    for name, fields in (("click", "x y"), ("drag", "x1 y1 x2 y2"), ("hover", "x y"), ("scroll", "x y")):
        command = sub.add_parser(name)
        for field in fields.split():
            command.add_argument(field, type=int)
    sub.choices["click"].add_argument("--right", action="store_true")
    sub.choices["click"].add_argument("--double", action="store_true")
    sub.choices["scroll"].add_argument("direction", choices=("up", "down"))
    sub.choices["scroll"].add_argument("steps", type=int, nargs="?", default=3)
    sub.add_parser("key").add_argument("keys")
    sub.add_parser("type").add_argument("text")
    sub.add_parser("server").add_argument("state", choices=("on", "off", "newkey"))
    for name in ("find", "press", "text"):
        command = sub.add_parser(name)
        command.add_argument("--role")
        command.add_argument("name")
    return top


def last_shot(work):
    return max((int(m[1]) for p in work.iterdir() if (m := SHOT.fullmatch(p.name))), default=0)


def ask(work, request):
    """One command for qa_desk.py; (ok, text)."""
    os.chdir(work)  # the path of a socket has room for about 100 characters
    with socket.socket(socket.AF_UNIX) as client:
        try:
            client.connect(SOCKET)
        except OSError:
            sys.exit(f"qa: no session runs in {work}")
        client.sendall(json.dumps(request).encode() + b"\n")
        with client.makefile() as answer:
            line = answer.readline()
    if not line:
        return False, "the session ended"
    reply = json.loads(line)
    return reply["ok"], reply["text"]


def main():
    work, words = Path(sys.argv[1]), sys.argv[2:]
    request = vars(parser().parse_args(words))
    request["shot"] = last_shot(work) + 1

    is_done, text = ask(work, request)
    line = f"{time.strftime('%H:%M:%S')} shot={last_shot(work)} {shlex.join(words)}"
    with (work / "actions.log").open("a", encoding="utf-8") as log:
        log.write(line + ("\n" if is_done else " FAILED\n"))

    if text:
        print(text, file=sys.stdout if is_done else sys.stderr)
    sys.exit(0 if is_done else 1)


if __name__ == "__main__":
    main()
