import QtQuick
import QtQuick.Layouts
import LEVAx

// The main window: the sidebar on the left, the current page on the right.
// On macOS the content reaches under a transparent title bar, and the native
// traffic-light buttons sit on top of the sidebar.
Window {
    id: window

    required property url logoSource
    required property var appInfo    // version, Qt and Python versions (set from Python)
    required property var chatStore  // chats.ChatStore (set from Python)

    readonly property list<string> pages: ["chat", "projects", "design", "plugins", "settings"]

    function newChat() {
        chatStore.newChat()
        sidebar.currentPage = "chat"
        chatPage.focusComposer()
    }

    function openChat(chatId) {
        chatStore.openChat(chatId)
        sidebar.currentPage = "chat"
    }

    function confirmDelete(chatId, title) {
        deleteDialog.chatId = chatId
        deleteDialog.message = "“" + title + "” and its messages will be deleted. "
                               + "This can't be undone."
        deleteDialog.open()
    }

    width: 1100
    height: 720
    minimumWidth: 800
    minimumHeight: 520
    title: "LEVAx"
    color: Theme.windowBackground
    flags: Qt.platform.os === "osx"
           ? Qt.Window | Qt.ExpandedClientAreaHint | Qt.NoTitleBarBackgroundHint
           : Qt.Window

    Shortcut {
        sequences: [StandardKey.New]  // ⌘N on macOS
        onActivated: window.newChat()
    }
    Shortcut {
        sequence: "Ctrl+K"  // ⌘K on macOS
        onActivated: searchPopup.open()
    }
    Shortcut {
        sequences: [StandardKey.Preferences]  // ⌘, on macOS
        onActivated: sidebar.currentPage = "settings"
    }

    Item {
        id: root
        anchors.fill: parent

        // Height of the macOS title bar strip (0 on other systems)
        readonly property real titleBarHeight: SafeArea.margins.top

        // Empty space along the top moves the window, like a title bar,
        // and double-clicking it zooms the window.
        Item {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: root.titleBarHeight + 40

            DragHandler {
                target: null
                onActiveChanged: if (active) window.startSystemMove()
            }
            TapHandler {
                onDoubleTapped: window.visibility === Window.Maximized
                                ? window.showNormal() : window.showMaximized()
            }
        }

        Sidebar {
            id: sidebar
            objectName: "sidebar"
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            topInset: root.titleBarHeight
            chatStore: window.chatStore
            onNewChatRequested: window.newChat()
            onSearchRequested: searchPopup.open()
            onDeleteRequested: (chatId, title) => window.confirmDelete(chatId, title)
        }

        // Page area: a lighter layer with a rounded top-left corner (Fluent
        // style). It runs 1 px past the right and bottom edges, so only its
        // top and left borders show.
        Rectangle {
            anchors {
                left: sidebar.right
                right: parent.right
                top: parent.top
                bottom: parent.bottom
                topMargin: root.titleBarHeight
                rightMargin: -1
                bottomMargin: -1
            }
            color: Theme.layerBackground
            border.color: Theme.layerBorder
            topLeftRadius: 8

            StackLayout {
                anchors { fill: parent; leftMargin: 1; topMargin: 1 }  // inside the border
                currentIndex: window.pages.indexOf(sidebar.currentPage)

                ChatPage {
                    id: chatPage
                    chatStore: window.chatStore
                }
                PlaceholderPage {
                    title: "Projects"
                    iconPath: Icons.projects
                    heading: "No projects yet"
                    description: "Projects will group related chats and files."
                }
                PlaceholderPage {
                    title: "Design"
                    iconPath: Icons.design
                    heading: "No designs yet"
                    description: "Designs you make will appear here."
                }
                PlaceholderPage {
                    title: "Plugins"
                    iconPath: Icons.plugins
                    heading: "No plugins installed"
                    description: "Plugins will add new tools to LEVAx."
                }
                SettingsPage {
                    logoSource: window.logoSource
                    appInfo: window.appInfo
                }
            }
        }
    }

    SearchPopup {
        id: searchPopup
        objectName: "searchPopup"
        chatStore: window.chatStore
        onChatChosen: chatId => window.openChat(chatId)
    }

    ConfirmDialog {
        id: deleteDialog
        objectName: "deleteDialog"

        property string chatId

        heading: "Delete chat?"
        confirmText: "Delete"
        destructive: true
        onConfirmed: window.chatStore.deleteChat(chatId)
    }
}
