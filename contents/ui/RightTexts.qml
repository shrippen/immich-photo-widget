import QtQuick

import "Permissions.js" as Permissions

/** What the rights of a key are good for, in words behind Immich's own names. */
QtObject {
    function purpose(right) {
        switch (right) {
        case Permissions.Right.FIND:
            return i18n("find photos");
        case Permissions.Right.VIEW:
            return i18n("show photos");
        case Permissions.Right.HEART:
            return i18n("set the heart");
        case Permissions.Right.ALBUMS:
            return i18n("choose albums");
        case Permissions.Right.MEMORIES:
            return i18n("show photos from earlier years");
        case Permissions.Right.FACES:
            return i18n("keep faces in the picture");
        default:
            return i18n("choose people");
        }
    }

    // e.g. "asset.view (show photos), album.read (choose albums)"
    function named(rights) {
        const each = rights.map(function(right) { return i18n("%1 (%2)", right, purpose(right)); });
        return each.length === 0 ? "" : each.reduce(function(list, one) { return i18n("%1, %2", list, one); });
    }

    function missing(rights) {
        return i18n("The key is missing: %1", named(rights));
    }
}
