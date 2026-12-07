import QtQuick
import QtQuick.Effects
import LEVAx

// A project on the Projects page: its colour and name, the start of its
// description, and how many chats it has. Clicking opens it. Its ⋯ button,
// a right-click or the menu key (or Shift+F10) opens the project's menu.
Item {
    id: card

    required property string projectId
    required property string name
    required property string description
    required property string colorName
    required property bool pinned
    required property bool archived
    required property int chatCount
    property bool menuOpen: false
    signal clicked()
    // Asks for the project's menu at (x, y) in this item
    signal menuRequested(real x, real y, bool fromKeyboard)

    readonly property color projectColor: Theme.projectColor(colorName)
    readonly property bool raised: hover.hovered || menuOpen

    function requestMenuFromButton(fromKeyboard) {
        const edge = LayoutMirroring.enabled ? moreButton.x + moreButton.width : moreButton.x
        menuRequested(edge, moreButton.y + moreButton.height + 2, fromKeyboard)
    }

    activeFocusOnTab: true

    Accessible.role: Accessible.Button
    Accessible.name: name
    Accessible.description: description
    Accessible.onPressAction: card.clicked()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            card.clicked()
            event.accepted = true
        } else if (event.key === Qt.Key_Menu
                   || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
            card.requestMenuFromButton(true)
            event.accepted = true
        }
    }

    // Rises a little under the pointer
    transform: Translate {
        y: card.raised ? -2 : 0
        Behavior on y { NumberAnimation { duration: Theme.quick; easing.type: Easing.OutCubic } }
    }

    RectangularShadow {
        anchors.fill: surface
        radius: surface.radius
        blur: 18
        offset.y: 4
        color: Theme.shadow
        visible: !Theme.highContrast
        opacity: card.raised ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: Theme.quick } }
    }

    Rectangle {
        id: surface
        anchors.fill: parent
        radius: 10
        color: area.pressedButtons & Qt.LeftButton ? Qt.darker(Theme.cardBackground, Theme.dark ? 0.9 : 1.03) : Theme.cardBackground
        border.width: card.activeFocus ? 2 : 1
        border.color: card.activeFocus ? Theme.focusRing
                    : card.raised ? (Theme.highContrast ? Theme.accent : Theme.controlBorder)
                    : Theme.cardBorder
    }

    Rectangle {
        id: badge
        anchors { left: parent.left; top: parent.top; leftMargin: 16; topMargin: 16 }
        width: 36
        height: 36
        radius: 8
        color: Qt.rgba(card.projectColor.r, card.projectColor.g, card.projectColor.b, 0.16)
        border.width: Theme.highContrast ? 1 : 0
        border.color: card.projectColor

        Icon {
            anchors.centerIn: parent
            path: Icons.projects
            size: 18
            color: card.projectColor
        }
    }

    Icon {
        anchors { right: parent.right; top: parent.top; rightMargin: 18; topMargin: 18 }
        path: Icons.pin
        color: Theme.textSecondary
        visible: card.pinned && !moreButton.visible
    }

    IconButton {
        id: moreButton
        objectName: "projectMore"
        anchors { right: parent.right; top: parent.top; rightMargin: 12; topMargin: 12 }
        visible: card.raised || card.activeFocus
        focusPolicy: Qt.NoFocus
        iconPath: Icons.more
        text: qsTrId("project-options")
        onClicked: card.requestMenuFromButton(false)
    }

    UiText {
        id: nameText
        anchors { left: parent.left; right: parent.right; top: badge.bottom; leftMargin: 16; rightMargin: 16; topMargin: 12 }
        text: card.name
        font.pixelSize: 15
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }

    UiText {
        anchors { left: nameText.left; right: nameText.right; top: nameText.bottom; topMargin: 4 }
        text: card.description
        color: Theme.textSecondary
        font.pixelSize: 12
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }

    Row {
        anchors { left: parent.left; bottom: parent.bottom; leftMargin: 16; bottomMargin: 12 }
        spacing: 6

        Icon {
            anchors.verticalCenter: parent.verticalCenter
            path: Icons.chat
            size: 14
            color: Theme.textSecondary
        }
        UiText {
            anchors.verticalCenter: parent.verticalCenter
            text: Qt.locale().toString(card.chatCount)
            color: Theme.textSecondary
            font.pixelSize: 12
        }
    }

    HoverHandler { id: hover }
    // Keeps the click, so nothing over or under the card gets it too. Under
    // the ⋯ button, which takes its own clicks.
    MouseArea {
        id: area
        z: -1
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                card.menuRequested(mouse.x, mouse.y, false)
            else
                card.clicked()
        }
    }
}
