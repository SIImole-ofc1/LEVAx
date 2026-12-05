import QtQuick
import LEVAx

// One chat in the sidebar. Its ⋯ button, a right-click, or the menu key
// (or Shift+F10) opens the chat's menu.
Item {
    id: item

    required property string chatId
    required property string title
    required property bool pinned
    property bool selected: false
    property bool menuOpen: false  // its menu is showing
    signal clicked()
    // Asks for the chat's menu at (x, y) in this item
    signal menuRequested(real x, real y, bool fromKeyboard)

    readonly property bool showMoreButton: hover.hovered || selected || menuOpen || activeFocus

    implicitHeight: 32
    activeFocusOnTab: true

    Accessible.role: Accessible.Button
    Accessible.name: title
    Accessible.onPressAction: item.clicked()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            item.clicked()
            event.accepted = true
        } else if (event.key === Qt.Key_Menu
                   || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
            item.menuRequested(moreButton.x, moreButton.y + moreButton.height + 2, true)
            event.accepted = true
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 6
        color: tap.pressed ? Theme.itemPressed
             : item.selected ? Theme.itemSelected
             : hover.hovered || item.menuOpen ? Theme.itemHover
             : "transparent"
        border.width: item.activeFocus ? 2 : (hover.hovered || item.menuOpen) && !item.selected ? 1 : 0
        border.color: item.activeFocus ? Theme.focusRing : Theme.hoverBorder
    }

    UiText {
        anchors {
            left: parent.left
            leftMargin: 14
            right: item.showMoreButton ? moreButton.left : parent.right
            rightMargin: item.showMoreButton ? 4 : 12
            verticalCenter: parent.verticalCenter
        }
        text: item.title
        color: item.selected ? Theme.selectedText : Theme.textPrimary
        font.pixelSize: 13
        elide: Text.ElideRight
    }

    IconButton {
        id: moreButton
        objectName: "moreButton"
        anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
        width: 24
        height: 24
        visible: item.showMoreButton
        focusPolicy: Qt.NoFocus
        iconPath: Icons.more
        iconColor: item.selected ? Theme.selectedText : Theme.textPrimary
        text: "Chat options"
        onClicked: item.menuRequested(x, y + height + 2, false)
    }

    HoverHandler { id: hover }
    TapHandler {
        id: tap
        onTapped: item.clicked()
    }
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: eventPoint => item.menuRequested(eventPoint.position.x, eventPoint.position.y, false)
    }
}
