#!/usr/bin/env python3
"""A small Immich server for the tests: made-up photos, no real library.

The path prefix picks the server version, so one process plays them all:
    http://127.0.0.1:18283/v2/api/albums/shared
Usage: fake_immich.py    (runs until it is killed)
"""

import base64
import hashlib
import json
import random
import struct
import time
import zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

PORT = 18283
# The pages of the widget, for a test that loads one in a changed form.
PAGES = Path(__file__).resolve().parent.parent / "contents" / "ui"
# Read by the tests like a page of the widget.
TRANSLATIONS = "translations.json"
SETTINGS = "main.xml"
OWN = "mother"
PAGE_SIZE = 250
FAVORITES = 600
PEOPLE = 5
PEOPLE_PAGE = 2
EMPTY_ALBUM = "bare"

KEY = "key"
KEY_WITHOUT_RIGHTS = "key-without-rights"
# May read, but not change photos.
KEY_READ_ONLY = "key-read-only"
SLOW_SECONDS = 0.6
SILENT_SECONDS = 3
LATE = "late"
# No answer at all, as without a network.
DROP = "drop"
# Without `only` nobody answers behind the proxy, not even the ping.
AWAY = ("404", "503", DROP)
LATE_SECONDS = 0.2

# Servers that are none: a web page for every address, nothing at all, an answer that never comes.
WEB_PAGE, NOTHING, SILENT = "web", "nothing", "silent"

# What a test changes while the widget runs, e.g. GET /v4/api/change?archived=own&fail=503
# `only=second` fails for that album or person alone: with 404 it is deleted. `once` ends with the
# first failure, `fail=late` answers rightly, but too late, `fail=drop` not at all.
CHANGES = {}

# POST /search/smart ranks every photo, as Immich does: those of BEST first. `smart=off` answers as
# with the search by picture content switched off, `smart=none` as a server without it. The query
# "nothing" finds nothing, as before the server has looked at the photos; "many" ranks FAVORITES,
# "posed" the photos of POSED.
# GET /v4/api/requests?bodies=1 has the searches' bodies.

# `taken=own:2026-12-20,daughters:2015-01-01` gives photos these days, all others are of TAKEN.
# The searches keep to takenAfter and takenBefore, and `order: "asc"` lists the oldest first.
# `many=200` has so many photos before ASSETS, many-0000 the newest.
# `extra=five:5` adds an album "five" of five photos, newer than all of `many`. `together=five`
# shares it.

# `uploaded=own:2026-12-20` says when photos came to the server, all others did at TAKEN; the search
# keeps to createdAfter. `nonews=1` fails such a search alone, `nonews=hold` keeps it until the next
# /change.

# `hold=search` keeps every answer to a path that starts so until the next /change.
HOLD_LIMIT = 30

# `edited` names photos cropped in Immich since: another thumbhash, picture and faces, as for the
# ids "edited-…". Without it the edit is undone.

# GET /v4/api/change?albums=300 puts so many in place of the two albums.

# `archived`, `locked`, `trashed`, `deleted`, `forbidden` and `removed` name photos, e.g.
# ?trashed=own,late: `removed` only leaves the lists, as one taken out of an album or no longer
# among the newest, `forbidden` is a record the key may not read any more.
#
# GET /v4/api/change?rights=asset.read,asset.view gives the key these rights alone; rights=none
# leaves them out of its record, as an answer without them.

# GET /v4/api/change?redirect=http://localhost:18283 sends the ping on to that computer.

# GET /v4/api/change?memories=own,late puts these photos on this day a year ago instead of the
# ones below; memories=none has nothing to remember.

# `dice=1` draws the random photos as Immich does; else they are the first ones.
DICE = random.Random(1)

# The favorite marks written by the widget, until the next /change: { "own": True }
MARKED = {}

# Every path that was asked for, for the tests to look at: GET /v4/api/requests
REQUESTS = []
# For the tests alone.
TEST_PATHS = ("requests", "change", "source", "database")
# [path, body] of every search: GET /v4/api/requests?bodies=1, their number: ?searched=1
SEARCHED = []
# The photos a smart search ranks first, by its query
BEST = {"snow": ["other-album"]}
SEARCH_OFF = "Smart search is not enabled"
MAX_SIZE = 1000
# The same with the key that came along: GET /v4/api/requests?keys=1
KEYED = []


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
# Joins the shared album when a test sets `added`.
LATE_ASSET = asset("late", albums=["shared"])
# What Immich remembers: (years ago, photos), newest first as the server sends them. Like Immich
# up to v2 it has videos, and the fake also sends archived ones: the widget leaves both out.
MEMORIES = [(1, ["own", "video", "archived"]), (6, ["daughters", "other-album"])]


def source(name):
    """A page of the widget, its translations or its settings."""
    folders = {TRANSLATIONS: PAGES.parent.parent / "translate", SETTINGS: PAGES.parent / "config"}
    folder = folders.get(name, PAGES)
    return (folder / Path(name).name).read_bytes()


def search_database(folder, secret, control):
    """Whether the files of a database hold the secret, also hashed, and the control word."""
    data = b"".join(f.read_bytes() for f in Path(folder).rglob("*") if f.is_file())
    forms = [secret, base64.b64encode(secret.encode()).decode()]
    forms += [hashlib.new(name, secret.encode()).hexdigest() for name in ("md5", "sha1", "sha256")]
    return {"secret": any(form.encode() in data for form in forms), "control": control.encode() in data}


def shaped(item, version, with_exif):
    """A photo with what Immich tells of its shape: `width` and `height` from v3 on (in truth
    from v2.5), turned as seen; the numbers of the file only with exifInfo."""
    kind = kind_of(item["id"])
    if kind not in SHAPES:
        return item
    width, height = SHAPES[kind]
    out = dict(item)
    if version >= 3:
        out.update(width=width, height=height)
    if with_exif:
        turned = kind == TURNED
        exif = {"exifImageWidth": height if turned else width, "exifImageHeight": width if turned else height,
                "orientation": ON_ITS_SIDE if turned else "1"}
        out["exifInfo"] = dict(out.get("exifInfo") or {}, **exif)
    return out


def person(name, hidden=False):
    return {"id": "p-" + str(name), "name": name, "isHidden": hidden}


# What GET /assets/{id} tells beyond the lists: (localDateTime, exifInfo, people), by the start of
# the id. localDateTime is the time at the place, written as UTC.
TAKEN = "2019-06-15T14:00:00.000Z"
DETAILS = {
    "noplace": (TAKEN, {"city": None, "country": None}, [person("Lina")]),
    "country": (TAKEN, {"city": None, "country": "Italy"}, []),
    "eve": ("2019-12-31T23:30:00.000Z", {"city": "Hamburg", "country": "Germany"}, []),
    "four": (TAKEN, {"city": "Hamburg"}, [person(n) for n in ("Lina", "Ruth", "Ben", "Ole", "Mia")]),
    "unnamed": (TAKEN, {"city": "Hamburg"},
                [person(""), person("Secret", hidden=True), person(None), person("Lina")]),
    # A key without the rights gets no more than this.
    "bare": (None, None, None),
}
PLAIN = (TAKEN, {"city": "Hamburg", "country": "Germany"}, [person("Lina"), person("Ruth")])
# Faces on a photo, by the start of the id: boxes in pixels of a picture of FACE_PICTURE. The
# first is a known person, the others are unassigned. Up to v2 the record has them, from v3 on
# GET /faces alone does.
FACE_PICTURE = (600, 1200)
FACES = {"tall": [(150, 120, 450, 360), (60, 600, 180, 720)]}
# "edited-…" is cut to another shape in Immich; only edited=true gets that picture.
EDITED = "edited"
EDITED_SHAPE = (12, 4)
# The faces of an edited photo, on the edited picture: Immich moves the boxes along with the edit.
EDITED_FACE_PICTURE = (1200, 400)
EDITED_FACES = [(300, 40, 600, 200)]
# Other shapes than the square, by the start of the id.
SHAPES = {"tall": (6, 12), "broad": (12, 6), "turned": (6, 12)}
# Such a file lies on its side: its exifInfo has these numbers, `width` and `height` are as seen.
TURNED, ON_ITS_SIDE = "turned", "6"


def kind_of(name):
    """What the id says of the shape; slow-tall-1 is tall, too."""
    return name.removeprefix("slow-").split("-")[0]


# Answers for the record of such a photo come late.
LATE_RECORD = "tardy"

FAVORITE_ASSETS = [asset(f"favorite-{n:04}", favorite=True) for n in range(FAVORITES)]
# Photos with a shape to tell, in the album "posed" and on the person "models".
POSED = [asset(name, albums=["posed"]) for name in ("tall-a", "broad-b", "turned-c")]
# Persons with many photos, for lists of several pages: "most" is on 250 of the 300 of "many".
TAGGED = {"many": FAVORITE_ASSETS[:300], "most": FAVORITE_ASSETS[50:300], "models": POSED}


# Immich sends thumbnails as WebP unless set otherwise: one gray pixel.
WEBP = base64.b64decode("UklGRjIAAABXRUJQVlA4ICYAAACQAQCdASoBAAEAAsBMJaACdLoAA5gA/uns/61MjHyx+RSLF4AAAA==")


def faces(name):
    """The face records of a photo."""
    width, height = FACE_PICTURE
    boxes = FACES.get(name.split("-")[0], [])
    if is_edited(name):
        (width, height), boxes = EDITED_FACE_PICTURE, EDITED_FACES
    return [{"id": f"face-{n}", "boundingBoxX1": x1, "boundingBoxY1": y1, "boundingBoxX2": x2,
             "boundingBoxY2": y2, "imageWidth": width, "imageHeight": height}
            for n, (x1, y1, x2, y2) in enumerate(boxes)]


def png(name, width=8, height=8):
    """A small picture in a color of its own."""
    red, green, blue = zlib.crc32(name.encode()).to_bytes(4, "big")[:3]
    rows = (b"\0" + bytes((red, green, blue)) * width) * height

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    header = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")


# GET /v4/api/change?theirs=1 adds an album somebody else shared with me.
THEIRS = "theirs"


def own_albums():
    """(album, is shared); the two real ones, or as many as `albums` asks for."""
    if "albums" in CHANGES:
        return [({"id": f"album-{n:03}", "albumName": f"Album {n:03}", "assetCount": n,
                  "albumThumbnailAssetId": f"cover-{n:03}"}, False) for n in range(int(CHANGES["albums"]))]
    return [({"id": "shared", "albumName": "shared", "assetCount": 2, "albumThumbnailAssetId": "own"},
             "unshared" not in CHANGES),
            ({"id": "second", "albumName": "second", "assetCount": 1, "albumThumbnailAssetId": None}, False),
            *(({"id": name, "albumName": name, "assetCount": 1, "albumThumbnailAssetId": None}, True)
              for name in CHANGES.get("together", "").split(",") if name)]


def sharing(is_shared, version):
    """Who an album is shared with. `linked=1` leaves a shared one with its public link alone:
    Immich calls that shared, too. From v3 the users include the owner."""
    linked = "linked" in CHANGES
    users = [{"role": "owner", "user": {"id": OWN}}] if version >= 3 else []
    if is_shared and not linked:
        users.append({"role": "editor", "user": {"id": "daughter"}})
    return {"shared": is_shared, "hasSharedLink": is_shared and linked, "albumUsers": users}


def album_list(version, query):
    """GET /albums. Up to v2 it has only own albums, and with shared=true every shared one, also
    other people's. From v3 it has all, and the parameter `shared` means nothing."""
    theirs = []
    if THEIRS in CHANGES:
        theirs = [({"id": THEIRS, "albumName": THEIRS, "assetCount": 1, "albumThumbnailAssetId": "daughters"}, True)]
    if version >= 3:
        return [dict(album, **sharing(is_shared, version)) for album, is_shared in own_albums() + theirs]

    if query.get("shared") == "true":
        found = [entry for entry in own_albums() + theirs if entry[1]]
    else:
        found = own_albums()
    return [dict(album, assets=[], **sharing(is_shared, version)) for album, is_shared in found]


def pairs(query):
    """{"shared": "true"} -> ["shared=true"]"""
    return [f"{k}={v}" for k, v in query.items()]


def within(item, query):
    """The bounds by time of a search."""
    taken = item.get("fileCreatedAt", TAKEN)
    if query.get("takenAfter") and taken < query["takenAfter"]:
        return False
    if query.get("takenBefore") and taken > query["takenBefore"]:
        return False
    return not query.get("createdAfter") or item.get("createdAt", TAKEN) >= query["createdAfter"]


def matches(item, query, version):
    """The filters of POST /search/metadata, as the given version applies them."""
    album = (query.get("albumIds") or [None])[0]
    if album and album not in item["albums"]:
        return False

    # Up to v2 the search only knows own photos, also inside an album.
    if item["ownerId"] != OWN and (version < 3 or not album):
        return False

    # Without a visibility v2 means the timeline, v3 and later everything not locked.
    if not within(item, query):
        return False

    wanted = query.get("visibility") or ("timeline" if version < 3 else None)
    if wanted and item["visibility"] != wanted:
        return False

    return query.get("type") in (None, item["type"])


def pool_of(query):
    """The photos a search looks through."""
    person = (query.get("personIds") or [None])[0]
    everything = POSED if query.get("albumIds") == ["posed"] else library()
    return listed(FAVORITE_ASSETS if query.get("isFavorite") else TAGGED.get(person, everything))


def changed(name):
    """The photos a change names."""
    return CHANGES.get(name, "").split(",")


def is_edited(name):
    return name.startswith(EDITED) or name in changed("edited")


def thumbhash(name):
    """Immich hashes the picture itself: an edit changes it, a heart or a description does not."""
    return name + ("-edited" if is_edited(name) else "")


def with_changes(assets):
    """The assets as they are after /change."""
    late = [LATE_ASSET] if "added" in CHANGES else []
    current = [dict(a, isFavorite=MARKED.get(a["id"], a["isFavorite"]), thumbhash=thumbhash(a["id"]))
               for a in assets + late]
    for field, value, ids in (("visibility", "archive", changed("archived")),
                              ("visibility", "locked", changed("locked")),
                              ("isTrashed", True, changed("trashed"))):
        current = [dict(a, **{field: value}) if a["id"] in ids else a for a in current]
    return current


def dated(assets):
    """Each photo with the time it was taken."""
    taken, uploaded = days_of("taken"), days_of("uploaded")
    return [dict(a, localDateTime=taken.get(a["id"], TAKEN), fileCreatedAt=taken.get(a["id"], TAKEN),
                 createdAt=uploaded.get(a["id"], TAKEN)) for a in assets]


def days_of(name):
    """{id: time} of a change like taken=own:2026-12-20."""
    pairs = (pair.split(":") for pair in CHANGES.get(name, "").split(",") if pair)
    return {asset_id: day + "T12:00:00.000Z" for asset_id, day in pairs}


def library():
    """ASSETS, behind as many further photos as `many` asks for; `new` puts one before all."""
    newest = [asset(CHANGES["new"])] if "new" in CHANGES else []
    for name, size in (pair.split(":") for pair in CHANGES.get("extra", "").split(",") if pair):
        newest += [asset(f"{name}-{n:04}", albums=[name]) for n in range(int(size))]
    return newest + [asset(f"many-{n:04}") for n in range(int(CHANGES.get("many", 0)))] + ASSETS


def listed(assets):
    """What lists and searches still name."""
    out = changed("trashed") + changed("deleted") + changed("removed")
    return dated([a for a in with_changes(assets) if a["id"] not in out])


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

    def held(self, path):
        """Waits while a test holds this path back."""
        end = time.monotonic() + HOLD_LIMIT
        while "hold" in CHANGES and path.startswith(CHANGES["hold"]) and time.monotonic() < end:
            time.sleep(0.02)

    def route(self):
        """'/v3/api/people?page=2' -> (3, 'people', {'page': '2'}); no version: answered already"""
        REQUESTS.append(self.path)
        KEYED.append([self.path, self.headers.get("x-api-key")])
        url = urlsplit(self.path)
        folders, _, path = url.path.lstrip("/").partition("/api/")
        # Immich may live in a folder, e.g. "/photos/v4/api/…"
        server = folders.rpartition("/")[2]
        query = {k: v[0] for k, v in parse_qs(url.query).items()}
        self.held(path)
        if server == WEB_PAGE:
            self.answer(b"<html>Welcome</html>", mime="text/html")
        elif server == NOTHING:
            self.answer(b"", 404)
        elif server == SILENT:
            time.sleep(SILENT_SECONDS)
        elif self.redirects(path):
            pass
        else:
            return int(server[1:]), path, query
        return None, path, query

    def fails(self, path, chosen):
        """Plays the failure that a test asked for; True when that was the answer."""
        only = CHANGES.get("only")
        if "fail" not in CHANGES or (only and only not in path.split("/") + chosen):
            return False
        if path == "server/ping" and CHANGES["fail"] not in AWAY:
            return False
        if CHANGES["fail"] == LATE:
            time.sleep(LATE_SECONDS)
            return False
        if CHANGES["fail"] == DROP:
            self.close_connection = True
            return True
        status = int(CHANGES["fail"])
        if "once" in CHANGES:
            CHANGES.clear()
        self.answer({"message": "On purpose"}, status)
        return True

    def is_allowed(self, path, chosen=()):
        """Answers 401 or 403 itself. The ping and the key's own record need no permission."""
        if path in TEST_PATHS:
            return True
        if self.fails(path, list(chosen)):
            return False
        if path == "server/ping":
            return True

        key = self.headers.get("x-api-key")
        # revoked=key: deleted in Immich, e.g. after the widget made a new one.
        if key not in (KEY, KEY_WITHOUT_RIGHTS, KEY_READ_ONLY) or key == CHANGES.get("revoked"):
            self.answer({"message": "Invalid API key"}, 401)
            return False
        if key == KEY_WITHOUT_RIGHTS and path != "api-keys/me":
            self.answer({"message": "Missing required permission"}, 403)
            return False
        return True

    def photo(self, name, size=None, edited=None):
        """The id says what goes wrong: slow-…, missing-…, damaged-…, truncated-…, failing-…;
        webp-… is WebP in every size."""
        if name.startswith("slow"):
            time.sleep(SLOW_SECONDS)
        if name.startswith("missing"):
            return self.answer({"message": "Not found"}, 404)
        if name.startswith(("failing", "slow-failing")):
            return self.answer({"message": "Internal server error"}, 500)
        if name.startswith("damaged"):
            return self.answer(b"no picture", mime="image/jpeg")
        if name.startswith("truncated"):
            return self.answer(png(name)[:40], mime="image/png")
        # Immich before v2.5 knows no `edited` and passes over it.
        if is_edited(name) and edited == "true":
            return self.answer(png(name, *EDITED_SHAPE), mime="image/png")
        # cover-…, the many albums, stay PNG: a picture for every Qt.
        if name.startswith("webp") or size == "thumbnail" and not name.startswith("cover-"):
            return self.answer(WEBP, mime="image/webp")
        return self.answer(png(name, *SHAPES.get(kind_of(name), ())), mime="image/png")

    def redirects(self, path):
        """Sends the ping on, once: the target does not send it on again."""
        target = CHANGES.get("redirect")
        if path != "server/ping" or not target or self.headers.get("Host") == urlsplit(target).netloc:
            return False
        self.send_response(302)
        self.send_header("Location", target + self.path)
        self.send_header("Content-Length", "0")
        self.end_headers()
        return True

    def for_tests(self, path, query):
        """What a test asks of the server itself; these never fail."""
        if path == "requests":
            if "searched" in query:
                return self.answer(len(SEARCHED))
            return self.answer(SEARCHED if "bodies" in query else (REQUESTS, KEYED)["keys" in query])
        if path == "change":
            CHANGES.clear()
            CHANGES.update(query)
            MARKED.clear()
            return self.answer({})
        if path == "database":
            return self.answer(search_database(query["path"], query["secret"], query["control"]))
        return self.answer(source(query["file"]), mime="text/plain")

    def do_GET(self):
        version, path, query = self.route()
        # `only=shared=true` fails for the request with this query alone.
        if version is None or not self.is_allowed(path, pairs(query)):
            return None

        parts = path.split("/")
        if path in TEST_PATHS:
            return self.for_tests(path, query)
        if path == "server/ping":
            return self.answer({"res": "pong"})
        records = {"api-keys/me": self.key_record, "memories": lambda: self.memories(version, query)}
        if path in records:
            return records[path]()
        if path == "albums":
            return self.answer(album_list(version, query))
        if parts[0] == "albums":
            return self.album(parts[1], version)
        if path == "people":
            return self.people(int(query.get("page", 1)))
        if parts[0] == "people":
            return self.photo(parts[1])
        if parts[0] == "assets" and len(parts) == 2:
            return self.record(parts[1], version)
        if path == "faces":
            return self.answer(faces(query["id"]))
        if parts[0] == "assets":
            return self.photo(parts[1], query.get("size"), query.get("edited"))
        return self.answer({"message": "Not found"}, 404)

    def key_record(self):
        body = {"id": "1", "name": "widget"}
        rights = CHANGES.get("rights", "all")
        if rights != "none":
            body["permissions"] = rights.split(",")
        return self.answer(body)

    def record(self, name, version):
        if name.startswith("missing") or name in changed("deleted"):
            return self.answer({"message": "Not found"}, 400)
        if name in changed("forbidden"):
            return self.answer({"message": "Missing required permission"}, 403)
        if name.startswith(LATE_RECORD):
            time.sleep(SLOW_SECONDS)

        body = dict({"isTrashed": False}, **with_changes([asset(name)])[0])
        taken, exif, people = DETAILS.get(name.split("-")[0], PLAIN)
        for field, value in (("localDateTime", taken), ("exifInfo", exif), ("people", people)):
            if value is not None:
                body[field] = value
        body = shaped(body, version, body.get("exifInfo") is not None)
        if is_edited(name):
            body["isEdited"] = True
        if version < 3:
            found = faces(name)
            body["people"] = [dict(p, faces=found[:1] if n == 0 else []) for n, p in enumerate(body.get("people", []))]
            body["unassignedFaces"] = found[1:]
        # Read before a change, answered after it.
        if "slow_record" in CHANGES:
            time.sleep(LATE_SECONDS)
        return self.answer(body)

    def do_PUT(self):
        self.mark(lambda version: version < 4)

    def do_PATCH(self):
        self.mark(lambda version: version >= 4)

    def mark(self, has_method):
        """Changes one photo: PUT up to v3, PATCH from v4."""
        version, path, _ = self.route()
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if version is None:
            return None
        if not has_method(version):
            return self.answer({"message": "Cannot " + self.command}, 404)
        if not self.is_allowed(path):
            return None
        if self.headers.get("x-api-key") == KEY_READ_ONLY:
            return self.answer({"message": "Missing required permission: asset.update"}, 403)

        name = path.split("/")[1]
        others = [a["id"] for a in ASSETS if a["ownerId"] != OWN]
        if name.startswith("missing") or name in others:
            return self.answer({"message": "Not found or no asset.update access"}, 400)
        MARKED[name] = body["isFavorite"]
        return self.answer(dict(asset(name), isFavorite=MARKED[name]))

    def album(self, name, version):
        inside = [a for a in listed(library() + POSED) if name in a["albums"]]
        if not any(name in a["albums"] for a in library() + POSED) and name != EMPTY_ALBUM:
            return self.answer({"message": "Not found or no album.read access"}, 400)

        is_shared = any(album["id"] == name and shared for album, shared in own_albums())
        body = dict({"id": name, "albumName": name}, **sharing(is_shared, version))
        if version < 3:
            # An album has exifInfo without being asked.
            body["assets"] = [shaped(a, version, True) for a in inside]
        return self.answer(body)

    def memories(self, version, query):
        """GET /memories. `for` is the day; Immich 3.0 wants a time on it, v4 none, v2 takes both."""
        day, _, clock = query.get("for", "").partition("T")
        if (version == 3 and not clock) or (version >= 4 and clock):
            return self.answer({"message": "for: Invalid input"}, 400)

        years = MEMORIES
        if "memories" in CHANGES:
            years = [] if CHANGES["memories"] == "none" else [(1, changed("memories"))]

        known = {a["id"]: a for a in listed(ASSETS + [LATE_ASSET] + POSED)}
        body = []
        for ago, names in years:
            year = int(day[:4]) - ago
            found = [dict(shaped(known[n], version, False), isTrashed=False) for n in names if n in known]
            body.append({"id": f"memory-{year}", "type": "on_this_day", "data": {"year": year},
                         "assets": found})
        return self.answer(body)

    def people(self, page):
        everyone = [{"id": f"p{n}", "name": "" if n == 0 else f"Person {n}"} for n in range(PEOPLE)]
        start = (page - 1) * PEOPLE_PAGE
        return self.answer({"people": everyone[start:start + PEOPLE_PAGE],
                            "hasNextPage": start + PEOPLE_PAGE < PEOPLE})

    def do_POST(self):
        version, path, _ = self.route()
        query = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        chosen = query.get("albumIds", []) + query.get("personIds", [])
        if version is None or not self.is_allowed(path, chosen):
            return None
        SEARCHED.append([self.path, query])
        if "nonews" in CHANGES and query.get("createdAfter"):
            return self.news_trouble()
        if path == "search/smart":
            return self.smart(query, version)

        found = [a for a in pool_of(query) if matches(a, query, version)]
        if query.get("order") == "asc":
            found.sort(key=lambda a: a["fileCreatedAt"])
        found = [shaped(a, version, query.get("withExif")) for a in found]
        size = query.get("size", PAGE_SIZE)
        if path == "search/metadata":
            body = {"assets": self.page(found, query, size, version)}
            # Read before a change, answered after it.
            if "slow_list" in CHANGES:
                time.sleep(SLOW_SECONDS)
            return self.answer(body)
        if path == "search/random":
            return self.answer(DICE.sample(found, min(size, len(found))) if "dice" in CHANGES else found[:size])
        return self.answer({"message": "Not found"}, 404)

    def news_trouble(self):
        """The search for new photos fails or hangs."""
        if CHANGES["nonews"] != "hold":
            return self.answer({"message": "On purpose"}, 500)
        end = time.monotonic() + HOLD_LIMIT
        while CHANGES.get("nonews") == "hold" and time.monotonic() < end:
            time.sleep(0.02)
        return self.answer({"assets": {"items": [], "nextPage": None}})

    def smart(self, query, version):
        """POST /search/smart: no threshold, the best first. Without `filter` or `cursor` every
        version counts pages, v4 too."""
        off = CHANGES.get("smart")
        if off == "none":
            return self.answer({"message": "Cannot POST " + self.path}, 404)
        if off == "off":
            return self.answer({"message": SEARCH_OFF, "statusCode": 400}, 400)

        words, size = query.get("query", ""), query.get("size", 100)
        if not words or not 1 <= size <= MAX_SIZE:
            return self.answer({"message": "Bad Request"}, 400)
        pools = {"nothing": [], "many": FAVORITE_ASSETS, "posed": POSED}
        pool = listed(pools.get(words, library()))
        best = BEST.get(words, [])
        found = sorted((shaped(a, version, query.get("withExif")) for a in pool if matches(a, query, version)),
                       key=lambda a: best.index(a["id"]) if a["id"] in best else len(best))
        number = query.get("page", 1)
        start = (number - 1) * size
        following = str(number + 1) if len(found) > start + size else None
        return self.answer({"assets": {"items": found[start:start + size], "nextPage": following}})

    def page(self, found, query, size, version):
        """v2 and v3 count pages, v4 hands out a cursor."""
        number = int(query.get("cursor", query.get("page", 1)))
        start = (number - 1) * size
        following = str(number + 1) if len(found) > start + size else None
        token = "nextCursor" if version >= 4 else "nextPage"
        return {"items": found[start:start + size], token: following}


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", PORT), Handler).serve_forever()
