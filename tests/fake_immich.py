#!/usr/bin/env python3
"""A small Immich server for the tests: made-up photos, no real library.

The path prefix picks the server version, so one process plays them all:
    http://127.0.0.1:18283/v2/api/albums/shared
Usage: fake_immich.py    (runs until it is killed)
"""

import json
import struct
import time
import zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit

PORT = 18283
OWN = "mother"
PAGE_SIZE = 250
FAVORITES = 600
PEOPLE = 5
PEOPLE_PAGE = 2

KEY = "key"
KEY_WITHOUT_RIGHTS = "key-without-rights"
SLOW_SECONDS = 0.6

# Every path that was asked for, for the tests to look at: GET /v4/api/requests
REQUESTS = []


def asset(name, owner=OWN, visibility="timeline", kind="IMAGE", albums=(), favorite=False):
    return {"id": name, "ownerId": owner, "visibility": visibility, "type": kind,
            "albums": list(albums), "isFavorite": favorite}


ASSETS = [
    asset("own", albums=["shared"]),
    asset("daughters", owner="daughter", albums=["shared"]),
    asset("archived", visibility="archive", albums=["shared"]),
    asset("video", kind="VIDEO", albums=["shared"]),
    asset("other-album", albums=["second"]),
]
FAVORITE_ASSETS = [asset(f"favorite-{n:04}", favorite=True) for n in range(FAVORITES)]


def png(name, size=8):
    """A small picture in a color of its own."""
    red, green, blue = zlib.crc32(name.encode()).to_bytes(4, "big")[:3]
    rows = (b"\0" + bytes((red, green, blue)) * size) * size

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    header = struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")


def matches(item, query, version):
    """The filters of POST /search/metadata, as the given version applies them."""
    album = (query.get("albumIds") or [None])[0]
    if album and album not in item["albums"]:
        return False

    # Up to v2 the search only knows own photos, also inside an album.
    if item["ownerId"] != OWN and (version < 3 or not album):
        return False

    # Without a visibility v2 means the timeline, v3 and later everything not locked.
    wanted = query.get("visibility") or ("timeline" if version < 3 else None)
    if wanted and item["visibility"] != wanted:
        return False

    return query.get("type") in (None, item["type"])


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def answer(self, body, status=200, mime="application/json"):
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", mime)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def route(self):
        """'/v3/api/people?page=2' -> (3, 'people', {'page': '2'})"""
        REQUESTS.append(self.path)
        url = urlsplit(self.path)
        version, _, path = url.path.lstrip("/").partition("/api/")
        return int(version[1:]), path, {k: v[0] for k, v in parse_qs(url.query).items()}

    def is_allowed(self, path):
        """Answers 401 or 403 itself. The ping and the key's own record need no permission."""
        if path in ("server/ping", "requests"):
            return True

        key = self.headers.get("x-api-key")
        if key not in (KEY, KEY_WITHOUT_RIGHTS):
            self.answer({"message": "Invalid API key"}, 401)
            return False
        if key == KEY_WITHOUT_RIGHTS and path != "api-keys/me":
            self.answer({"message": "Missing required permission"}, 403)
            return False
        return True

    def photo(self, name):
        """The id says what goes wrong: slow-…, missing-…, damaged-…"""
        if name.startswith("slow"):
            time.sleep(SLOW_SECONDS)
        if name.startswith("missing"):
            return self.answer({"message": "Not found"}, 404)
        if name.startswith("damaged"):
            return self.answer(b"no picture", mime="image/jpeg")
        return self.answer(png(name), mime="image/png")

    def do_GET(self):
        version, path, query = self.route()
        if not self.is_allowed(path):
            return None

        parts = path.split("/")
        if path == "requests":
            return self.answer(REQUESTS)
        if path == "server/ping":
            return self.answer({"res": "pong"})
        if path == "api-keys/me":
            return self.answer({"id": "1", "name": "widget"})
        if path == "albums":
            return self.answer([{"id": a, "albumName": a} for a in ("shared", "second")])
        if parts[0] == "albums":
            return self.album(parts[1], version)
        if path == "people":
            return self.people(int(query.get("page", 1)))
        if parts[0] == "assets":
            return self.photo(parts[1])
        return self.answer({"message": "Not found"}, 404)

    def album(self, name, version):
        inside = [a for a in ASSETS if name in a["albums"]]
        if not inside:
            return self.answer({"message": "Not found or no album.read access"}, 400)

        body = {"id": name, "albumName": name}
        if version < 3:
            body["assets"] = inside
        return self.answer(body)

    def people(self, page):
        everyone = [{"id": f"p{n}", "name": "" if n == 0 else f"Person {n}"} for n in range(PEOPLE)]
        start = (page - 1) * PEOPLE_PAGE
        return self.answer({"people": everyone[start:start + PEOPLE_PAGE],
                            "hasNextPage": start + PEOPLE_PAGE < PEOPLE})

    def do_POST(self):
        version, path, _ = self.route()
        query = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if not self.is_allowed(path):
            return None

        pool = FAVORITE_ASSETS if query.get("isFavorite") else ASSETS
        found = [a for a in pool if matches(a, query, version)]
        size = query.get("size", PAGE_SIZE)
        if path == "search/metadata":
            return self.answer({"assets": self.page(found, query, size, version)})
        if path == "search/random":
            return self.answer(found[:size])
        return self.answer({"message": "Not found"}, 404)

    def page(self, found, query, size, version):
        """v2 and v3 count pages, v4 hands out a cursor."""
        number = int(query.get("cursor", query.get("page", 1)))
        start = (number - 1) * size
        following = str(number + 1) if len(found) > start + size else None
        token = "nextCursor" if version >= 4 else "nextPage"
        return {"items": found[start:start + size], token: following}


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
