#!/usr/bin/env python3
"""A small Immich server (v4) with the made-up photos of the demo world, for the demo alone.

Usage: server.py <pictures> <de|en> [port]    prints "READY <port>", runs until it is killed
Pictures: see draw_photos.py. Any key is right, or only DEMO_KEY where that is set; hearts last
until the end. DEMO_TODAY is the day the photos are dated from, e.g. 2026-12-24.
"""
import datetime
import json
import os
import random
import struct
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

PICTURES, LANG = Path(sys.argv[1]), sys.argv[2]
WORLD = json.loads((Path(__file__).resolve().parent / "world.json").read_text(encoding="utf-8"))
GALLERY = WORLD["gallery"]
PEOPLE = {p["id"]: {"id": p["id"], "name": p["alias"], "isHidden": False}
          for p in WORLD["people"] + WORLD["circle"]}
KEY = os.environ.get("DEMO_KEY")
PORT = int(sys.argv[3]) if len(sys.argv) > 3 else 0

# What Immich's search by picture content sees, in words of the widget's themes (Themes.js).
SEEN = {"lighthouse": "beach sea", "sailing": "beach sea", "lake": "mountains snow", "cabin": "snow mountains",
        "poppies": "flowers", "breakfast": "food plate", "forest": "trees", "tent": "stars"}
# Taken on this day so many years ago, whatever day it is: for "On this day".
YEARS_AGO = {"tent": 1, "forest": 2}
# Came to the server so many days ago, all others when they were taken: "new" in the shared album.
UPLOADED = {"poppies": 2}
SHARED_ALBUM = "graufeld"
PAGE_SIZE = 250


def text(value):
    """{"de": …, "en": …} -> the text in this language"""
    return value[LANG] if isinstance(value, dict) else value


def today():
    return datetime.date.fromisoformat(os.environ.get("DEMO_TODAY") or WORLD["screenshot_today"])


def noon(date):
    return f"{date}T12:00:00.000Z"


def years_before(date, years):
    """The same day of an earlier year; February 29 becomes the 28th."""
    day = 28 if (date.month, date.day) == (2, 29) else date.day
    return date.replace(year=date.year - years, day=day)


def taken(photo):
    """The world counts days from the Monday of the week of today."""
    if photo["id"] in YEARS_AGO:
        return noon(years_before(today(), YEARS_AGO[photo["id"]]))
    return noon(today() + datetime.timedelta(days=photo["day"] - today().weekday()))


def uploaded(photo):
    if photo["id"] in UPLOADED:
        return noon(today() - datetime.timedelta(days=UPLOADED[photo["id"]]))
    return taken(photo)


def picture_size(name):
    """(width, height), from the head of the PNG file"""
    with (PICTURES / f"{name}.png").open("rb") as file:
        return struct.unpack(">II", file.read(24)[16:])


def asset(photo):
    width, height = picture_size(photo["id"])
    return {"id": photo["id"], "type": "IMAGE", "visibility": "timeline", "isTrashed": False,
            "isFavorite": photo["favorite"], "localDateTime": taken(photo), "createdAt": uploaded(photo),
            "width": width, "height": height,
            "exifInfo": {"city": text(photo["place"]), "country": None},
            "people": [PEOPLE[p] for p in photo["people"]]}


def album(entry):
    return {"id": entry["id"], "albumName": text(entry["name"]), "albumThumbnailAssetId": entry["cover"],
            "assetCount": sum(p["album"] == entry["id"] for p in GALLERY["photos"]), **sharing(entry["id"])}


def sharing(album_id):
    users = [{"role": "owner", "user": {"id": "mara"}}]
    if album_id == SHARED_ALBUM:
        users.append({"role": "editor", "user": {"id": "theo"}})
    return {"shared": len(users) > 1, "hasSharedLink": False, "albumUsers": users}


def in_time(photo, query):
    """The bounds by time of a search."""
    return (query.get("takenAfter") or "") <= taken(photo) <= (query.get("takenBefore") or "9999") \
        and (query.get("createdAfter") or "") <= uploaded(photo)


def search(query):
    """The photos a search asks for, newest first."""
    found = [p for p in GALLERY["photos"]
             if p["album"] in query.get("albumIds", [p["album"]])
             and set(query.get("personIds", [])) <= set(p["people"])
             and (p["favorite"] or not query.get("isFavorite"))
             and in_time(p, query)]
    return [asset(p) for p in sorted(found, key=taken, reverse=query.get("order") != "asc")]


def ranked(photos, words):
    """As Immich does: every photo, those that show the words first."""
    wanted = set(words.lower().split())
    return sorted(photos, key=lambda a: -len(wanted & set(SEEN.get(a["id"], "").split())))


def memories(day):
    """What Immich remembers for a day, e.g. "2026-12-24"."""
    date = datetime.date.fromisoformat(day[:10])
    found = {}
    for photo in GALLERY["photos"]:
        year = int(taken(photo)[:4])
        if year < date.year and taken(photo) == noon(years_before(date, date.year - year)):
            found.setdefault(year, []).append(asset(photo))
    return [{"id": f"memory-{year}", "type": "on_this_day", "data": {"year": year}, "assets": photos}
            for year, photos in sorted(found.items(), reverse=True)]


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

    def is_refused(self):
        """Answers 401 itself. The ping needs no key."""
        if KEY is None or self.path == "/api/server/ping" or self.headers.get("x-api-key") == KEY:
            return False
        self.answer({"message": "Invalid API key"}, 401)
        return True

    def do_GET(self):
        if self.is_refused():
            return None
        url = urlsplit(self.path)
        path = url.path.removeprefix("/api/")
        fixed = {"server/ping": {"res": "pong"}, "api-keys/me": {"id": "demo", "permissions": ["all"]},
                 "people": {"people": list(PEOPLE.values()), "hasNextPage": False}}
        if path in fixed:
            return self.answer(fixed[path])
        if path == "memories":
            return self.answer(memories(parse_qs(url.query)["for"][0]))
        if path == "faces":
            return self.answer([])  # nobody on the drawings has a face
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
        query = self.body()
        if self.is_refused():
            return None
        found, size = search(query), query.get("size", PAGE_SIZE)
        if self.path.endswith("random"):
            return self.answer(random.sample(found, min(size, len(found))))
        if self.path.endswith("smart"):
            return self.answer({"assets": {"items": ranked(found, query["query"])[:size], "nextPage": None}})
        start = int(query.get("cursor", 0))
        following = str(start + size) if len(found) > start + size else None
        return self.answer({"assets": {"items": found[start:start + size], "nextCursor": following}})

    def do_PATCH(self):
        name, mark = self.path.rpartition("/")[2], self.body()["isFavorite"]
        if self.is_refused():
            return None
        photo = next(p for p in GALLERY["photos"] if p["id"] == name)
        photo["favorite"] = mark
        return self.answer(asset(photo))


if __name__ == "__main__":
    server = ThreadingHTTPServer(("127.0.0.1", PORT), Handler)
    print("READY", server.server_port, flush=True)
    server.serve_forever()
