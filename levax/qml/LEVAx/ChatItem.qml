import QtQuick
import LEVAx

// One chat in a list. Its ⋯ button, a right-click, or the menu key (or
// Shift+F10) opens the chat's menu. A chat in a project has a dot in the
// project's colour.
Item {
    id: item

    required property string chatId
    required property string title
    required property bool pinned
    required property string projectId
    required property string projectColor
    property bool selected: false
    property bool drawSelection: true  // false: a RubberHighlight draws it
    property ListView ownerList: null  // the ChatList it is in
    property bool menuOpen: false  // its menu is showing
    signal clicked()
    // Asks for the chat's menu at (x, y) in this item
    signal menuRequested(real x, real y, bool fromKeyboard)

    readonly property string displayTitle: title !== "" ? title : qsTrId("new-chat")
    readonly property bool showMoreButton: hover.hovered || selected || menuOpen || activeFocus

    // Where the menu opens from the ⋯ button: under its outer edge
    function requestMenuFromButton(fromKeyboard) {
        const edge = LayoutMirroring.enabled ? moreButton.x + moreButton.width : moreButton.x
        menuRequested(edge, moreButton.y + moreButton.height + 2, fromKeyboard)
    }

    implicitHeight: 32
    activeFocusOnTab: true
    // Pressed, it sinks in a little (a transform: the list animates scale
    // as rows come in)
    property real pressScale: (area.pressedButtons & Qt.LeftButton) && !selected ? 0.97 : 1
    transform: Scale {
        origin.x: item.width / 2
        origin.y: item.height / 2
        xScale: item.pressScale
        yScale: item.pressScale
    }

    Behavior on pressScale { NumberAnimation { duration: Theme.press; easing.type: Easing.OutCubic } }

    Accessible.role: Accessible.Button
    Accessible.name: displayTitle
    Accessible.onPressAction: item.clicked()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            item.clicked()
            event.accepted = true
        } else if (event.key === Qt.Key_Menu
                   || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
            item.requestMenuFromButton(true)
            event.accepted = true
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 6
        color: area.pressedButtons & Qt.LeftButton ? Theme.itemPressed
             : item.selected ? (item.drawSelection ? Theme.itemSelected : Qt.alpha(Theme.itemHover, 0))
             : hover.hovered || item.menuOpen ? Theme.itemHover
             : Qt.alpha(Theme.itemHover, 0)  // fades in from clear, not from black
        border.width: item.activeFocus ? 2 : (hover.hovered || item.menuOpen) && !item.selected ? 1 : 0
        border.color: item.activeFocus ? Theme.focusRing : Theme.hoverBorder

        Behavior on color { ColorAnimation { duration: Theme.quick } }
    }

    UiText {
        anchors {
            left: parent.left
            leftMargin: 14
            right: item.showMoreButton ? moreButton.left : projectDot.visible ? projectDot.left : parent.right
            rightMargin: item.showMoreButton || projectDot.visible ? 6 : 12
            verticalCenter: parent.verticalCenter
        }
        text: item.displayTitle
        color: item.selected ? Theme.selectedText : Theme.textPrimary
        font.pixelSize: 13
        elide: Text.ElideRight
    }

    Rectangle {
        id: projectDot
        anchors { right: parent.right; rightMargin: 13; verticalCenter: parent.verticalCenter }
        width: 6
        height: 6
        radius: 3
        color: Theme.projectColor(item.projectColor)
        visible: item.projectColor !== "" && !item.showMoreButton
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
        text: qsTrId("chat-options")
        onClicked: item.requestMenuFromButton(false)
    }

    HoverHandler { id: hover }
    // Keeps the click, so nothing over or under the item gets it too. Under
    // the ⋯ button, which takes its own clicks.
    MouseArea {
        id: area
        z: -1
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                item.menuRequested(mouse.x, mouse.y, false)
            else
                item.clicked()
        }
    }
}
