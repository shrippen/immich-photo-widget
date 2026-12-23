import QtQuick

/** The tiles of the people. */
TilePicker {
    // The ServerLink that asks
    required property var link

    noneText: i18n("No people selected")
    countText: i18np("1 person", "%1 people selected", chosenCount)
    emptyText: i18n("People appear here once you have given them a name in Immich.")
    shape: ChoiceTile.Shape.Face
    iconName: "user-identity"
    fetch: link.fetchPeople
    loadPicture: link.loadFace
    entryOf: function(person) {
        const name = (person.name || "").trim();
        return { entryId: person.id, entryName: name, count: -1, pictureId: person.id,
                 isUnlisted: name === "" };
    }
}
