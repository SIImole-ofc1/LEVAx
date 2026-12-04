import QtQuick
import LEVAx

// One page in the sidebar list, styled like a Fluent NavigationView item.
Item {
    id: item

    property string text
    property string iconPath
    property bool selected: false
    signal clicked()

    implicitHeight: 36
    activeFocusOnTab: true

    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: item.clicked()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            item.clicked()
            event.accepted = true
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 6
        color: tap.pressed ? Theme.itemPressed
             : item.selected ? Theme.itemSelected
             : hover.hovered ? Theme.itemHover
             : "transparent"
        border.width: item.activeFocus ? 2 : 0  // keyboard focus ring
        border.color: Theme.textPrimary
    }

    // Accent marker on the selected page
    Rectangle {
        width: 3
        height: 16
        radius: 1.5
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.accent
        visible: item.selected
    }

    Icon {
        id: icon
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        path: item.iconPath
        color: Theme.textPrimary
    }

    Text {
        anchors {
            left: icon.right
            leftMargin: 12
            right: parent.right
            rightMargin: 12
            verticalCenter: parent.verticalCenter
        }
        text: item.text
        color: Theme.textPrimary
        font.pixelSize: 14
        elide: Text.ElideRight
    }

    HoverHandler { id: hover }
    TapHandler {
        id: tap
        onTapped: item.clicked()
    }
}
