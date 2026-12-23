import QtQuick

// Stands in for PlasmaCore.Types, as far as main.qml uses them.
QtObject {
    enum FormFactor { Planar, MediaCenter, Horizontal, Vertical }
    enum Background { NoBackground, DefaultBackground }
    enum Status { UnknownStatus, PassiveStatus, ActiveStatus, AcceptingInputStatus }
}
