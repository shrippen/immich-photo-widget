#!/usr/bin/env python3
"""A small Immich server (v4) with the made-up photos of the demo world, for the demo alone.

Usage: server.py <pictures> <de|en>    prints "READY <port>", runs until it is killed
Pictures: see draw_photos.py. Any key is right; hearts last until the end.
"""
import datetime
import json
import os
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

PICTURES, LANG = Path(sys.argv[1]), sys.argv[2]
WORLD = json.loads((Path(__file__).resolve().parent / "world.json").read_text(encoding="utf-8"))
GALLERY = WORLD["gallery"]
PEOPLE = {p["id"]: {"id": p["id"], "name": p["alias"], "isHidden": False}
          for p in WORLD["people"] + WORLD["circle"]}


def text(value):
    """{"de": …, "en": …} -> the text in this language"""
    return value[LANG] if isinstance(value, dict) else value


def taken(day):
    """The world counts days from the Monday of the week of today."""
    today = datetime.date.fromisoformat(os.environ.get("DEMO_TODAY") or WORLD["screenshot_today"])
    date = today + datetime.timedelta(days=day - today.weekday())
    return f"{date}T12:00:00.000Z"


def asset(photo):
    return {"id": photo["id"], "type": "IMAGE", "visibility": "timeline", "isTrashed": False,
            "isFavorite": photo["favorite"], "localDateTime": taken(photo["day"]),
            "exifInfo": {"city": text(photo["place"]), "country": None},
            "people": [PEOPLE[p] for p in photo["people"]]}


def album(entry):
    return {"id": entry["id"], "albumName": text(entry["name"]), "albumThumbnailAssetId": entry["cover"],
            "assetCount": sum(p["album"] == entry["id"] for p in GALLERY["photos"])}


def search(query):
    """The photos a search asks for, newest first."""
    found = [p for p in GALLERY["photos"]
             if p["album"] in query.get("albumIds", [p["album"]])
             and set(query.get("personIds", [])) <= set(p["people"])
             and (p["favorite"] or not query.get("isFavorite"))]
    return [asset(p) for p in sorted(found, key=lambda p: -p["day"])]


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def answer(self, body, status=200):
        is_picture = isinstance(body, bytes)
        data = body if is_picture else json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "image/png" if is_picture else "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def body(self):
        return json.loads(self.rfile.read(int(self.headers["Content-Length"])))

    def do_GET(self):
        path = urlsplit(self.path).path.removeprefix("/api/")
        fixed = {"server/ping": {"res": "pong"}, "api-keys/me": {"id": "demo", "permissions": ["all"]},
                 "people": {"people": list(PEOPLE.values()), "hasNextPage": False}}
        if path in fixed:
            return self.answer(fixed[path])
        if path == "albums":
            return self.answer([album(a) for a in GALLERY["albums"]])

        kind, name, *rest = path.split("/") + [""]
        if kind == "people" and name in PEOPLE:
            return self.answer((PICTURES / f"face-{name}.png").read_bytes())
        found = [e for e in GALLERY["albums" if kind == "albums" else "photos"] if e["id"] == name]
        if not found:
            return self.answer({"message": "Not found"}, 404)
        if kind == "albums":
            return self.answer(album(found[0]))
        return self.answer((PICTURES / f"{name}.png").read_bytes() if rest[0] else asset(found[0]))

    def do_POST(self):
        found = search(self.body())
        is_random = self.path.endswith("random")
        return self.answer(found if is_random else {"assets": {"items": found, "nextCursor": None}})

    def do_PATCH(self):
        name, mark = self.path.rpartition("/")[2], self.body()["isFavorite"]
        photo = next(p for p in GALLERY["photos"] if p["id"] == name)
        photo["favorite"] = mark
        return self.answer(asset(photo))


if __name__ == "__main__":
    server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
    print("READY", server.server_port, flush=True)
    server.serve_forever()
