import QtQuick
import LEVAx

// A heading over a list in the sidebar, such as Chats. Clicking it hides
// the list or shows it again; the arrow points down while it shows.
Item {
    id: header

    property string text
    property string iconPath
    property bool collapsed: false
    signal toggled()

    implicitHeight: 30
    activeFocusOnTab: true

    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: header.toggled()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            header.toggled()
            event.accepted = true
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 6
        color: hover.hovered ? Theme.itemHover : "transparent"
        border.width: header.activeFocus ? 2 : hover.hovered ? 1 : 0
        border.color: header.activeFocus ? Theme.focusRing : Theme.hoverBorder
    }

    Icon {
        id: icon
        anchors { left: parent.left; leftMargin: 14; verticalCenter: parent.verticalCenter }
        path: header.iconPath
        size: 15
        color: Theme.textSecondary
    }

    UiText {
        id: label
        anchors { left: icon.right; leftMargin: 8; verticalCenter: parent.verticalCenter }
        text: header.text
        font.pixelSize: 12
        font.weight: Font.DemiBold
        color: Theme.textSecondary
    }

    Icon {
        anchors { left: label.right; leftMargin: 4; verticalCenter: parent.verticalCenter }
        path: Icons.chevronDown
        size: 12
        color: Theme.textSecondary
        // Points down while the list shows, and sideways (towards the text)
        // while it is hidden
        rotation: !header.collapsed ? 0 : header.LayoutMirroring.enabled ? 90 : -90
        opacity: hover.hovered || header.collapsed || header.activeFocus ? 1 : 0

        Behavior on rotation { NumberAnimation { duration: Theme.moderate; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Theme.quick } }
    }

    HoverHandler { id: hover }
    // Keeps the click, so nothing over or under the header gets it too
    MouseArea {
        anchors.fill: parent
        onClicked: header.toggled()
    }
}
