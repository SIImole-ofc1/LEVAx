pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import LEVAx

// Left column: the LEVAx name, the main actions, pinned chats, all other
// chats (newest first), and Settings at the bottom.
Item {
    id: sidebar

    required property var chatStore  // chats.ChatStore
    property real topInset: 0  // room for the macOS traffic-light buttons
    // The page on the right: "chat", "projects", "design", "plugins" or "settings"
    property string currentPage: "chat"

    signal newChatRequested()
    signal searchRequested()
    signal deleteRequested(string chatId, string title)

    readonly property string shortcutPrefix: Qt.platform.os === "osx" ? "⌘" : "Ctrl+"

    function openChat(chatId) {
        chatStore.openChat(chatId)
        currentPage = "chat"
    }

    function isOpen(chatId) {
        return currentPage === "chat" && chatStore.currentChatId === chatId
    }

    implicitWidth: 260

    component SectionLabel: UiText {
        leftPadding: 14  // lines up with the icons above
        topPadding: 16
        bottomPadding: 6
        font.pixelSize: 12
        font.weight: Font.DemiBold
        color: Theme.textSecondary
    }

    component Hint: UiText {
        leftPadding: 14
        rightPadding: 14
        topPadding: 4
        bottomPadding: 4
        font.pixelSize: 12
        color: Theme.textSecondary
        wrapMode: Text.Wrap
    }

    // A chat in either list
    Component {
        id: chatRow

        ChatItem {
            id: row
            width: chatList.width
            selected: sidebar.isOpen(chatId)
            menuOpen: chatMenu.opened && chatMenu.chatId === chatId
            onClicked: sidebar.openChat(chatId)
            onMenuRequested: (x, y, fromKeyboard) =>
                chatMenu.openFor(row, x, y, chatId, title, pinned, fromKeyboard)
        }
    }

    ColumnLayout {
        anchors {
            fill: parent
            topMargin: sidebar.topInset
            leftMargin: 12
            rightMargin: 12
            bottomMargin: 12
        }
        spacing: 2

        UiText {
            Layout.leftMargin: 14
            Layout.preferredHeight: 40
            verticalAlignment: Text.AlignVCenter
            text: "LEVAx"
            font.pixelSize: 17
            font.weight: Font.DemiBold
        }

        NavItem {
            objectName: "newChatButton"
            Layout.fillWidth: true
            text: "New chat"
            iconPath: Icons.newChat
            hint: sidebar.shortcutPrefix + "N"
            selected: sidebar.currentPage === "chat" && sidebar.chatStore.currentChatId === ""
            onClicked: sidebar.newChatRequested()
        }
        NavItem {
            objectName: "searchButton"
            Layout.fillWidth: true
            text: "Search chats"
            iconPath: Icons.search
            hint: sidebar.shortcutPrefix + "K"
            onClicked: sidebar.searchRequested()
        }
        NavItem {
            objectName: "projectsButton"
            Layout.fillWidth: true
            text: "Projects"
            iconPath: Icons.projects
            selected: sidebar.currentPage === "projects"
            onClicked: sidebar.currentPage = "projects"
        }
        NavItem {
            objectName: "designButton"
            Layout.fillWidth: true
            text: "Design"
            iconPath: Icons.design
            selected: sidebar.currentPage === "design"
            onClicked: sidebar.currentPage = "design"
        }
        NavItem {
            objectName: "pluginsButton"
            Layout.fillWidth: true
            text: "Plugins"
            iconPath: Icons.plugins
            selected: sidebar.currentPage === "plugins"
            onClicked: sidebar.currentPage = "plugins"
        }

        // Pinned chats, then the others; they scroll together
        ListView {
            id: chatList
            objectName: "chatList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: 6
            clip: true
            spacing: 2
            boundsBehavior: Flickable.StopAtBounds
            model: sidebar.chatStore.recentChats
            T.ScrollBar.vertical: ThinScrollBar { }

            header: Column {
                width: chatList.width
                spacing: 2

                SectionLabel {
                    objectName: "pinnedLabel"
                    text: "Pinned"
                }
                Repeater {
                    id: pinnedChats
                    model: sidebar.chatStore.pinnedChats
                    delegate: chatRow
                }
                Hint {
                    width: chatList.width
                    visible: pinnedChats.count === 0
                    text: "Pin a chat to keep it here"
                }
                SectionLabel {
                    objectName: "chatsLabel"
                    text: "Chats"
                }
            }

            delegate: chatRow

            footer: Hint {
                width: chatList.width
                height: visible ? implicitHeight : 0
                visible: chatList.count === 0
                text: "Your chats will appear here"
            }
        }

        NavItem {
            objectName: "settingsButton"
            Layout.fillWidth: true
            Layout.topMargin: 6
            text: "Settings"
            iconPath: Icons.settings
            selected: sidebar.currentPage === "settings"
            onClicked: sidebar.currentPage = "settings"
        }
    }

    ChatMenu {
        id: chatMenu
        objectName: "chatMenu"
        onPinToggled: (chatId, pinned) => sidebar.chatStore.setPinned(chatId, pinned)
        onDeleteChosen: (chatId, title) => sidebar.deleteRequested(chatId, title)
    }
}
