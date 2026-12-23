#!/usr/bin/env python3
"""A small Immich server for the tests: made-up photos, no real library.

The path prefix picks the server version, so one process plays them all:
    http://127.0.0.1:18283/v2/api/albums/shared
Usage: fake_immich.py    (runs until it is killed)
"""

import json
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PORT = 18283
OWN = "mother"
PAGE_SIZE = 250


def asset(name, owner=OWN, visibility="timeline", kind="IMAGE", albums=()):
    return {"id": name, "ownerId": owner, "visibility": visibility, "type": kind, "albums": list(albums)}


ASSETS = [
    asset("own", albums=["shared"]),
    asset("daughters", owner="daughter", albums=["shared"]),
    asset("archived", visibility="archive", albums=["shared"]),
    asset("video", kind="VIDEO", albums=["shared"]),
    asset("other-album", albums=["second"]),
]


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

    def answer(self, body, status=200):
        data = json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def route(self):
        """'/v3/api/albums/shared' -> (3, 'albums/shared')"""
        version, _, path = self.path.lstrip("/").partition("/api/")
        return int(version[1:]), path

    def do_GET(self):
        version, path = self.route()
        if path.startswith("albums/"):
            album = path.split("/")[1]
            body = {"id": album, "albumName": album}
            if version < 3:
                body["assets"] = [a for a in ASSETS if album in a["albums"]]
            return self.answer(body)

        return self.answer({"message": "Not found"}, 404)

    def do_POST(self):
        version, path = self.route()
        query = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        found = [a for a in ASSETS if matches(a, query, version)]
        if path == "search/metadata":
            size = query.get("size", PAGE_SIZE)
            start = (query.get("page", 1) - 1) * size
            more = len(found) > start + size
            page = str(query.get("page", 1) + 1) if more else None
            return self.answer({"assets": {"items": found[start:start + size], "nextPage": page}})

        if path == "search/random":
            return self.answer(found[:query.get("size", PAGE_SIZE)])

        return self.answer({"message": "Not found"}, 404)


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
