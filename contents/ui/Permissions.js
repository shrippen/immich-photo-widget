.pragma library

// The rights of an Immich API key, under the names Immich shows in every language, and which of
// them the widget uses. GET /api-keys/me lists them; "all" stands for every one.

var Right = {
    ALL: "all",
    FIND: "asset.read",
    VIEW: "asset.view",
    HEART: "asset.update",
    ALBUMS: "album.read",
    PEOPLE: "person.read",
    MEMORIES: "memory.read",
    FACES: "face.read"
};

var NEEDED = [Right.FIND, Right.VIEW];
var OPTIONAL = [Right.HEART, Right.ALBUMS, Right.PEOPLE, Right.MEMORIES, Right.FACES];
// The optional ones a stored key is told to lack. Not the faces: without the right photos are
// only cut in the middle, and Immich v2 needs none for them.
var TOLD = [Right.HEART, Right.ALBUMS, Right.PEOPLE, Right.MEMORIES];

// Which of `wanted` the key lacks. A server which tells nothing about rights allows everything.
function missing(granted, wanted) {
    if (!Array.isArray(granted) || granted.includes(Right.ALL)) {
        return [];
    }
    return wanted.filter(function(right) { return !granted.includes(right); });
}
