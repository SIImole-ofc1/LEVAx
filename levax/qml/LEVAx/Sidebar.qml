pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import QtCore
import LEVAx

// The left column: the LEVAx name, the main actions, pinned chats, the
// other chats (latest first), and Settings at the bottom. Main.qml hides it
// by narrowing it to nothing; the content keeps its width and slides away.
Item {
    id: sidebar

    required property var main       // Main.qml, which carries out the actions
    required property var chatStore  // chats.ChatStore
    property string currentPage: "chat"
    property real topInset: 0  // room for the macOS traffic-light buttons

    readonly property real fullWidth: 260
    readonly property bool codeMode: chatStore.mode === "code"
    readonly property string shortcutPrefix: Qt.platform.os === "osx" ? "⌘" : "Ctrl+"

    implicitWidth: fullWidth

    component Hint: UiText {
        leftPadding: 14
        rightPadding: 14
        topPadding: 2
        bottomPadding: 6
        font.pixelSize: 12
        color: Theme.textSecondary
        wrapMode: Text.Wrap
    }

    Settings {
        id: saved
        category: "sidebar"
        property bool pinnedCollapsed: false
        property bool chatsCollapsed: false
    }

    // The open page's background, Projects or Plugins: when the page
    // changes, it moves like rubber
    RubberHighlight {
        objectName: "navHighlight"
        x: column.x
        y: column.y
        width: column.width
        height: column.height
        marker: true
        selected: projectsButton.selected ? projectsButton : pluginsButton.selected ? pluginsButton : null
        targetStart: current ? current.y : 0
        targetLength: current ? current.height : 0
    }

    ColumnLayout {
        id: column
        anchors {
            top: parent.top
            bottom: parent.bottom
            right: parent.right
            topMargin: sidebar.topInset
            rightMargin: 12
            bottomMargin: 12
        }
        width: sidebar.fullWidth - 24
        spacing: 2

        // The name, in Code mode a tag that says so, and the button that
        // hides the sidebar. The row lines up with the page's title.
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 14
            Layout.topMargin: 1
            Layout.preferredHeight: 44
            spacing: 8

            UiText {
                text: "LEVAx"
                font.pixelSize: 17
                font.weight: Font.DemiBold
            }
            Rectangle {
                objectName: "codeTag"
                implicitWidth: codeTagRow.implicitWidth + 14
                implicitHeight: 22
                radius: 11
                color: Theme.accent
                opacity: sidebar.codeMode ? 1 : 0
                scale: sidebar.codeMode ? 1 : 0.8
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: Theme.quick } }
                Behavior on scale { NumberAnimation { duration: Theme.moderate; easing.type: Easing.OutBack } }

                Row {
                    id: codeTagRow
                    anchors.centerIn: parent
                    spacing: 4
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        path: Icons.code
                        size: 13
                        color: Theme.accentText
                    }
                    UiText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTrId("code")
                        color: Theme.accentText
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                }
            }
            Item { Layout.fillWidth: true }
            IconButton {
                objectName: "sidebarToggle"
                Layout.rightMargin: 4
                iconPath: Icons.sidebar
                text: qsTrId("hide-sidebar")
                toolTip: text + "   " + (Qt.platform.os === "osx" ? "⌃⌘S" : "Ctrl+Meta+S")
                onClicked: sidebar.main.toggleSidebar()
            }
        }

        NavItem {
            objectName: "newChatButton"
            Layout.fillWidth: true
            text: qsTrId("new-chat")
            iconPath: Icons.plus
            accentIcon: true
            hint: sidebar.shortcutPrefix + "N"
            onClicked: sidebar.main.newChat("")
        }
        NavItem {
            objectName: "searchButton"
            Layout.fillWidth: true
            text: qsTrId("search-chats")
            iconPath: Icons.search
            hint: sidebar.shortcutPrefix + "K"
            onClicked: sidebar.main.openSearch()
        }
        NavItem {
            id: projectsButton
            objectName: "projectsButton"
            Layout.fillWidth: true
            text: qsTrId("projects")
            iconPath: Icons.projects
            selected: sidebar.currentPage === "projects"
            drawSelection: false
            onClicked: sidebar.main.showProjects()
        }
        // Into Code mode, and in it, back to chats
        NavItem {
            objectName: "modeButton"
            Layout.fillWidth: true
            text: sidebar.codeMode ? qsTrId("back-to-chat") : qsTrId("code")
            iconPath: sidebar.codeMode ? Icons.chat : Icons.code
            hint: sidebar.shortcutPrefix + "⇧C"
            onClicked: sidebar.main.setMode(sidebar.codeMode ? "chat" : "code")
        }
        NavItem {
            id: pluginsButton
            objectName: "pluginsButton"
            Layout.fillWidth: true
            text: qsTrId("plugins")
            iconPath: Icons.plugins
            selected: sidebar.currentPage === "plugins"
            drawSelection: false
            onClicked: sidebar.main.showPage("plugins")
        }

        // Pinned chats, then the others; they scroll together
        Flickable {
            id: lists
            objectName: "chatLists"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: 8
            contentHeight: listColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.OvershootBounds  // springs back at the ends, as on macOS
            T.ScrollBar.vertical: ThinScrollBar { }

            // The open chat's background, under the rows: when another chat
            // opens, it moves there like rubber
            RubberHighlight {
                objectName: "chatHighlight"
                width: listColumn.width
                height: listColumn.height
                selected: !saved.pinnedCollapsed && pinnedList.selectedItem ? pinnedList.selectedItem
                        : !saved.chatsCollapsed && chatList.selectedItem ? chatList.selectedItem : null
                readonly property ChatItem row: current as ChatItem
                targetStart: row && row.ownerList
                             ? listColumn.y + row.ownerList.y + row.y - row.ownerList.contentY : 0
                targetLength: current ? current.height : 0
            }

            Column {
                id: listColumn
                width: lists.width
                spacing: 2

                SectionHeader {
                    objectName: "pinnedHeader"
                    width: parent.width
                    text: qsTrId("pinned")
                    iconPath: Icons.pin
                    collapsed: saved.pinnedCollapsed
                    onToggled: saved.pinnedCollapsed = !saved.pinnedCollapsed
                }
                ChatList {
                    id: pinnedList
                    objectName: "pinnedList"
                    width: parent.width
                    main: sidebar.main
                    model: sidebar.chatStore.pinnedChats
                    collapsed: saved.pinnedCollapsed
                    rubberSelection: true
                }
                Hint {
                    width: parent.width
                    visible: !saved.pinnedCollapsed && pinnedList.count === 0
                    text: qsTrId("pinned-empty")
                }

                Item { width: 1; height: 6 }

                SectionHeader {
                    objectName: "chatsHeader"
                    width: parent.width
                    text: qsTrId("chats")
                    iconPath: Icons.thought
                    collapsed: saved.chatsCollapsed
                    onToggled: saved.chatsCollapsed = !saved.chatsCollapsed
                }
                ChatList {
                    id: chatList
                    objectName: "chatList"
                    width: parent.width
                    main: sidebar.main
                    model: sidebar.chatStore.recentChats
                    collapsed: saved.chatsCollapsed
                    rubberSelection: true
                }
                Hint {
                    width: parent.width
                    visible: !saved.chatsCollapsed && chatList.count === 0
                    text: qsTrId("chats-empty")
                }
            }
        }

        NavItem {
            objectName: "settingsButton"
            Layout.fillWidth: true
            Layout.topMargin: 6
            text: qsTrId("settings")
            iconPath: Icons.settings
            hint: sidebar.shortcutPrefix + ","
            onClicked: sidebar.main.openSettings()
        }
    }
}
