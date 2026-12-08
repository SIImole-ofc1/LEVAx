import QtQuick
import QtQuick.Effects
import LEVAx

// The surface of a menu or dialog: a rounded panel with a soft shadow. High
// contrast has no shadow; its white outline marks the edge instead. In the
// see-through themes the panel is frosted glass (GlassSurface).
Item {
    id: surface

    property real radius: 8

    RectangularShadow {
        anchors.fill: parent
        radius: surface.radius
        blur: 24
        offset.y: 6
        color: Theme.shadow
        visible: !Theme.highContrast
    }

    // In the see-through themes, frosted glass over what is behind; made
    // only while the menu or dialog shows, as it keeps a copy of the window
    Loader {
        anchors.fill: parent
        active: Theme.seeThrough && Theme.backdrop !== null && surface.visible
        sourceComponent: GlassSurface { objectName: "glassSurface"; radius: surface.radius }
    }
    Rectangle {
        anchors.fill: parent
        radius: surface.radius
        color: Theme.seeThrough ? "transparent" : Theme.popupBackground
        border.color: Theme.popupBorder
    }

    // Keeps clicks on the panel, such as on its padding, from reaching
    // whatever is under the menu or dialog
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }
}
