import QtQuick
import LEVAx

// One entry in the sidebar, styled like a Fluent NavigationView item.
Item {
    id: item

    property string text
    property string iconPath
    property string hint  // a keyboard shortcut, shown under the pointer
    property bool selected: false
    signal clicked()

    readonly property color contentColor: selected ? Theme.selectedText : Theme.textPrimary

    implicitHeight: 36
    activeFocusOnTab: true

    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.description: hint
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
        // Keyboard focus ring; in high contrast, also an outline under the pointer
        border.width: item.activeFocus ? 2 : hover.hovered && !item.selected ? 1 : 0
        border.color: item.activeFocus ? Theme.focusRing : Theme.hoverBorder
    }

    // Accent marker on the selected entry (high contrast fills it instead)
    Rectangle {
        width: 3
        height: 16
        radius: 1.5
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.accent
        visible: item.selected && !Theme.highContrast
    }

    Icon {
        id: icon
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        path: item.iconPath
        color: item.contentColor
    }

    UiText {
        anchors {
            left: icon.right
            leftMargin: 12
            right: hintText.visible ? hintText.left : parent.right
            rightMargin: hintText.visible ? 8 : 12
            verticalCenter: parent.verticalCenter
        }
        text: item.text
        color: item.contentColor
        elide: Text.ElideRight
    }

    UiText {
        id: hintText
        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        text: item.hint
        color: item.selected ? Theme.selectedText : Theme.textSecondary
        font.pixelSize: 12
        visible: item.hint !== "" && hover.hovered
    }

    HoverHandler { id: hover }
    TapHandler {
        id: tap
        onTapped: item.clicked()
    }
}
