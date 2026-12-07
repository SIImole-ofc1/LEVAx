pragma ComponentBehavior: Bound
import QtQuick
import LEVAx

// Chats in a list as tall as its contents, to put in a scrolling page or
// the sidebar. New chats fade in, the others slide out of the way, and the
// list folds away when collapsed.
ListView {
    id: list

    required property var main  // Main.qml: opens chats and their menu
    property bool collapsed: false

    implicitHeight: collapsed ? 0 : contentHeight
    height: implicitHeight
    interactive: false
    clip: true
    spacing: 2

    Behavior on implicitHeight { NumberAnimation { duration: Theme.moderate; easing.type: Easing.OutCubic } }

    add: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.moderate }
        NumberAnimation {
            property: "scale"
            from: 0.92
            to: 1
            duration: Theme.moderate
            easing.type: Easing.OutCubic
        }
    }
    remove: Transition {
        NumberAnimation { property: "opacity"; to: 0; duration: Theme.quick }
    }
    displaced: Transition {
        NumberAnimation { property: "y"; duration: Theme.moderate; easing.type: Easing.OutCubic }
        // Finish a fade-in this move interrupted
        NumberAnimation { property: "opacity"; to: 1; duration: Theme.quick }
        NumberAnimation { property: "scale"; to: 1; duration: Theme.quick }
    }

    delegate: ChatItem {
        id: row
        width: list.width
        selected: list.main.isChatOpen(chatId)
        menuOpen: list.main.chatMenuChatId === chatId
        onClicked: list.main.openChat(chatId)
        onMenuRequested: (x, y, fromKeyboard) => list.main.showChatMenu(row, x, y, fromKeyboard, {
            chatId: row.chatId, title: row.title, pinned: row.pinned, projectId: row.projectId
        })
    }
}
