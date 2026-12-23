import QtQuick

import "Kante"

/**
 * A Kante option tile with its name right under what stands above it. Kante puts the name at the
 * foot, so where a row is higher than the tile needs, a gap opened above the name.
 */
KanteOptionTile {
    id: tile

    // Kept free below the hint, for what a tile adds there.
    property real footRoom: 0

    // The software renderer draws Kante's frame shapes outside the clip of a scroll area, e.g.
    // over the buttons below the setup. As a layer the frame is an image and clipped. Only the
    // background: a layer around the whole tile turned it black.
    Binding {
        target: tile.background
        property: "layer.enabled"
        value: tile.visible && tile.GraphicsInfo.api === GraphicsInfo.Software
    }

    bottomPadding: Math.max(padding + footRoom, height - topPadding - implicitContentHeight)
    // Without the room left over, or height and padding would chase each other.
    implicitHeight: implicitContentHeight + topPadding + padding + footRoom
}
