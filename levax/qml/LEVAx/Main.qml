pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import QtCore
import LEVAx

// The main window: the sidebar, which can be hidden, and the current page.
// On macOS the content reaches under a transparent title bar, whose strip
// holds the traffic-light buttons. The sidebar button sits on the row of
// the LEVAx name, or of the page title while the sidebar is hidden.
//
// Main also carries out the actions the rest of the interface asks for:
// the sidebar and the pages call its functions to open chats, menus and
// dialogs.
Window {
    id: window

    required property url logoSource
    required property var appInfo    // {version}: LEVAx's version (set from Python)
    required property var chatStore  // chats.ChatStore
    required property var language   // i18n.Language
    required property var desktop    // desktop.Desktop
    required property var updater      // updates.Updater
    required property var uninstaller  // uninstall.Uninstaller
    required property var models       // models.ModelManager
    required property var assistant    // assistant.Assistant, which replies
    required property var speech       // voice.Speech: speaking and listening
    required property var computer     // computer.Computer: the Mac control plugin

    readonly property list<string> pages: ["chat", "projects", "plugins"]
    property string currentPage: "chat"
    readonly property bool macOS: Qt.platform.os === "osx"
    readonly property string shortcutPrefix: macOS ? "⌘" : "Ctrl+"
    // The chat or project whose menu is showing, if any
    readonly property string chatMenuChatId: chatMenu.opened ? chatMenu.chat.chatId : ""
    readonly property string projectMenuProjectId: projectMenu.opened ? projectMenu.project.projectId : ""

    // --- Pages ---

    function showPage(page) {
        currentPage = page
    }

    // Into Code mode ("code"), or back to chats ("chat"): the sidebar then
    // lists that mode's chats, and replies come from its model
    function setMode(mode) {
        chatStore.setMode(mode)
        currentPage = "chat"
        chatPage.focusComposer()
    }

    function showProjects() {
        chatStore.viewedProjectId = ""
        currentPage = "projects"
    }

    function openProject(projectId) {
        chatStore.viewedProjectId = projectId
        currentPage = "projects"
    }

    function openSearch() {
        searchPopup.open()
    }

    function openSettings() {
        settingsDialog.open()
    }

    // The Plugins page, where the voice plugins download
    function openPlugins() {
        settingsDialog.close()
        currentPage = "plugins"
    }

    // Settings, at the list of models to download
    function openModels() {
        settingsDialog.tab = "models"
        settingsDialog.open()
    }

    // Checks for a new version, with the dialog that tells what it found
    function checkForUpdates() {
        updater.check()
        updateDialog.open()
    }

    function toggleSidebar() {
        layout.sidebarOpen = !layout.sidebarOpen
    }

    // Room the pages leave at the start of their title row while the
    // sidebar is hidden, for the buttons that sit there then
    property real pageInset: layout.sidebarOpen ? 0 : pageButtons.width + 20
    Behavior on pageInset { NumberAnimation { duration: Theme.moderate; easing.type: Easing.OutCubic } }

    // --- Chats; chat is {chatId, title, pinned, projectId} ---

    function newChat(projectId) {
        chatStore.newChat(projectId)
        currentPage = "chat"
        chatPage.focusComposer()
    }

    function openChat(chatId) {
        chatStore.openChat(chatId)
        currentPage = "chat"
    }

    function isChatOpen(chatId) {
        return currentPage === "chat" && chatStore.currentChatId === chatId
    }

    function showChatMenu(item, x, y, fromKeyboard, chat) {
        chatMenu.chat = chat
        chatMenu.openAt(item, x, y, fromKeyboard)
    }

    function renameChat(chatId, title) {
        textDialog.ask(qsTrId("rename-chat"), qsTrId("chat-name"), title, qsTrId("save"),
                       text => chatStore.renameChat(chatId, text))
    }

    function deleteChat(chatId, title) {
        confirmDialog.ask(qsTrId("delete-chat-title"),
                          qsTrId("delete-chat-message").arg(title !== "" ? title : qsTrId("new-chat")),
                          qsTrId("delete"),
                          () => chatStore.deleteChat(chatId))
    }

    // --- Projects; project is {projectId, name, colorName, pinned, archived} ---

    // then, if given, is called with the new project's id
    function newProject(then) {
        textDialog.ask(qsTrId("new-project"), qsTrId("project-name"), "", qsTrId("create"), name => {
            const projectId = chatStore.createProject(name, "")
            if (then && projectId !== "")
                then(projectId)
        })
    }

    function renameProject(projectId, name) {
        textDialog.ask(qsTrId("rename-project"), qsTrId("project-name"), name, qsTrId("save"),
                       text => chatStore.renameProject(projectId, text))
    }

    function deleteProject(projectId, name) {
        confirmDialog.ask(qsTrId("delete-project-title"),
                          qsTrId("delete-project-message").arg(name),
                          qsTrId("delete"),
                          () => chatStore.deleteProject(projectId))
    }

    function showProjectMenu(item, x, y, fromKeyboard, project) {
        projectMenu.project = project
        projectMenu.openAt(item, x, y, fromKeyboard)
    }

    // Settings > Appearance > Interface size. The whole content (root,
    // below), and the layer menus and dialogs open in, are drawn this much
    // bigger or smaller, laid out for the room that leaves, so a new size
    // shows at once. Not the window's own content item: Qt finds what the
    // pointer is over in the wrong place when that one is zoomed.
    readonly property real zoom: desktop.scale / 100

    // Qt keeps the layer window-sized and at the top left: zoom it again
    function fitOverlay() {
        const overlay = root.T.Overlay.overlay
        if (!overlay)
            return
        overlay.transformOrigin = Item.TopLeft
        if (overlay.scale !== zoom)
            overlay.scale = zoom
        if (overlay.width !== width / zoom)
            overlay.width = width / zoom
        if (overlay.height !== height / zoom)
            overlay.height = height / zoom
        if (overlay.x !== 0)
            overlay.x = 0
        if (overlay.y !== 0)
            overlay.y = 0
    }

    onZoomChanged: fitOverlay()
    onWidthChanged: fitOverlay()
    onHeightChanged: fitOverlay()
    Component.onCompleted: fitOverlay()
    Connections {
        target: root.T.Overlay.overlay
        function onXChanged() { window.fitOverlay() }
        function onYChanged() { window.fitOverlay() }
        function onWidthChanged() { window.fitOverlay() }
        function onHeightChanged() { window.fitOverlay() }
    }

    width: 1100
    height: 720
    minimumWidth: Math.round(800 * zoom)
    minimumHeight: Math.round(520 * zoom)
    title: "LEVAx"
    color: Theme.windowFill  // transparent in the see-through themes: the desktop shows
    flags: macOS ? Qt.Window | Qt.ExpandedClientAreaHint | Qt.NoTitleBarBackgroundHint : Qt.Window

    // Right-to-left languages mirror the whole layout
    LayoutMirroring.enabled: language.rightToLeft
    LayoutMirroring.childrenInherit: true

    // A timer set with Mac control is up: say so in its chat, and aloud
    Connections {
        target: window.computer
        function onTimerDone(chatId, label, minutes) {
            const text = label !== "" ? qsTrId("timer-done-named").arg(label)
                                      : qsTrId("timer-done").arg(Math.round(minutes * 10) / 10)
            window.chatStore.addNote(chatId, text)
            if (window.speech.canSpeak)
                window.speech.speak(text)
        }
    }

    // The listening model that suits the interface's language
    Binding {
        target: window.speech
        property: "language"
        value: window.language.code
    }

    Settings {
        id: layout
        category: "layout"
        property bool sidebarOpen: true
    }

    Shortcut {
        sequences: [StandardKey.New]  // ⌘N on macOS
        onActivated: window.newChat("")
    }
    Shortcut {
        sequence: "Ctrl+K"  // ⌘K on macOS
        onActivated: window.openSearch()
    }
    Shortcut {
        sequences: [StandardKey.Preferences]  // ⌘, on macOS
        onActivated: window.openSettings()
    }
    Shortcut {
        sequence: "Ctrl+Meta+S"  // ⌃⌘S on macOS, as in Finder and Mail
        onActivated: window.toggleSidebar()
    }
    Shortcut {
        sequence: "Ctrl+Shift+C"  // ⌘⇧C on macOS: Code mode and back
        onActivated: window.setMode(window.chatStore.mode === "code" ? "chat" : "code")
    }

    Item {
        id: root
        width: window.width / window.zoom
        height: window.height / window.zoom
        scale: window.zoom
        transformOrigin: Item.TopLeft

        // Frosted menus and dialogs blur what is under them in here
        Component.onCompleted: Theme.backdrop = root

        // Height of the strip along the top: the macOS title bar, none in
        // full screen or on other systems. The traffic lights keep their
        // size at every interface size, so their strip does too (SafeArea
        // gives it in this zoomed item's own units).
        readonly property real titleBarHeight: window.macOS ? SafeArea.margins.top : 0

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
            width: layout.sidebarOpen ? fullWidth : 0
            visible: width > 0
            clip: true
            topInset: root.titleBarHeight
            main: window
            chatStore: window.chatStore
            currentPage: window.currentPage

            Behavior on width { NumberAnimation { duration: Theme.moderate; easing.type: Easing.OutCubic } }
        }

        // Page area: a lighter layer with a rounded corner by the sidebar
        // (Fluent style). It runs 1 px past the window edges, so only the
        // borders facing the sidebar and the title bar show. In Liquid
        // glass it floats instead: a pane of glass, rounded all round, with
        // lit edges.
        Rectangle {
            id: content
            readonly property bool mirrored: LayoutMirroring.enabled
            readonly property real corner: sidebar.visible ? 8 : 0
            readonly property real gap: Theme.glass ? 8 : -1  // from the window's edges

            anchors {
                left: sidebar.right
                right: parent.right
                top: parent.top
                bottom: parent.bottom
                leftMargin: sidebar.visible ? 0 : content.gap
                topMargin: root.titleBarHeight
                rightMargin: content.gap
                bottomMargin: content.gap
            }
            color: Theme.layerBackground
            border.color: Theme.layerBorder
            topLeftRadius: Theme.glass ? 14 : mirrored ? 0 : corner
            topRightRadius: Theme.glass ? 14 : mirrored ? corner : 0
            bottomLeftRadius: Theme.glass ? 14 : 0
            bottomRightRadius: Theme.glass ? 14 : 0

            GlassRim {
                anchors.fill: parent
                radius: 14
                z: 1  // over the page
            }

            StackLayout {
                id: stack
                anchors { fill: parent; leftMargin: 1; topMargin: 1 }  // inside the border
                currentIndex: window.pages.indexOf(window.currentPage)
                transform: Translate { id: stackShift }
                onCurrentIndexChanged: pageIn.restart()

                ChatPage {
                    id: chatPage
                    objectName: "chatPage"
                    main: window
                    chatStore: window.chatStore
                    desktop: window.desktop
                    models: window.models
                    assistant: window.assistant
                    speech: window.speech
                    logoSource: window.logoSource
                }
                ProjectsPage {
                    objectName: "projectsPage"
                    main: window
                    chatStore: window.chatStore
                }
                PluginsPage {
                    objectName: "pluginsPage"
                    main: window
                    models: window.models
                    speech: window.speech
                    computer: window.computer
                    language: window.language
                }
            }

            // A new page fades in, rising a little
            ParallelAnimation {
                id: pageIn
                NumberAnimation { target: stack; property: "opacity"; from: 0; to: 1; duration: Theme.moderate }
                NumberAnimation {
                    target: stackShift
                    property: "y"
                    from: 10
                    to: 0
                    duration: Theme.moderate
                    easing.type: Easing.OutCubic
                }
            }

            // While the sidebar is hidden, its button and New chat sit at
            // the start of the page's title row
            Row {
                id: pageButtons
                anchors { left: parent.left; top: parent.top; leftMargin: 12; topMargin: 9 }
                spacing: 2
                opacity: layout.sidebarOpen ? 0 : 1
                visible: opacity > 0

                Behavior on opacity { NumberAnimation { duration: Theme.moderate } }

                IconButton {
                    objectName: "showSidebar"
                    iconPath: Icons.sidebar
                    text: qsTrId("show-sidebar")
                    toolTip: text + "   " + (window.macOS ? "⌃⌘S" : "Ctrl+Meta+S")
                    onClicked: window.toggleSidebar()
                }
                IconButton {
                    objectName: "titleNewChat"
                    iconPath: Icons.newChat
                    text: qsTrId("new-chat")
                    toolTip: text + "   " + window.shortcutPrefix + "N"
                    onClicked: window.newChat("")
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

    UiMenu {
        id: chatMenu
        objectName: "chatMenu"

        property var chat: ({ chatId: "", title: "", pinned: false, projectId: "" })

        entries: {
            const entries = [
                { id: "rename", text: qsTrId("rename"), iconPath: Icons.edit },
                { id: "pin", text: chat.pinned ? qsTrId("unpin") : qsTrId("pin"), iconPath: Icons.pin },
                { id: "move", text: qsTrId("move-to-project"), iconPath: Icons.projects },
            ]
            if (chat.projectId !== "")
                entries.push({ id: "remove", text: qsTrId("remove-from-project"), iconPath: Icons.close })
            entries.push({ id: "delete", text: qsTrId("delete"), iconPath: Icons.trash,
                           danger: true, dividerAbove: true })
            return entries
        }

        onChosen: choice => {
            const chat = chatMenu.chat
            if (choice === "rename")
                window.renameChat(chat.chatId, chat.title)
            else if (choice === "pin")
                window.chatStore.setPinned(chat.chatId, !chat.pinned)
            else if (choice === "move")
                projectPicker.ask(chat.chatId, chat.projectId)
            else if (choice === "remove")
                window.chatStore.moveChatToProject(chat.chatId, "")
            else if (choice === "delete")
                window.deleteChat(chat.chatId, chat.title)
        }
    }

    UiMenu {
        id: projectMenu
        objectName: "projectMenu"

        property var project: ({ projectId: "", name: "", colorName: "", pinned: false, archived: false })

        entries: [
            { id: "rename", text: qsTrId("rename"), iconPath: Icons.edit },
            { id: "color", text: qsTrId("change-color"), iconPath: Icons.droplet },
            { id: "pin", text: project.pinned ? qsTrId("unpin") : qsTrId("pin"), iconPath: Icons.pin },
            { id: "archive", text: project.archived ? qsTrId("unarchive") : qsTrId("archive"),
              iconPath: Icons.archive },
            { id: "delete", text: qsTrId("delete"), iconPath: Icons.trash, danger: true, dividerAbove: true },
        ]

        onChosen: choice => {
            const project = projectMenu.project
            if (choice === "rename")
                window.renameProject(project.projectId, project.name)
            else if (choice === "color")
                // In the menu's place, from the same edge
                colorPopup.openFor(projectMenu.rightToLeft ? projectMenu.x + projectMenu.width : projectMenu.x,
                                   projectMenu.y, project.projectId, project.colorName)
            else if (choice === "pin")
                window.chatStore.setProjectPinned(project.projectId, !project.pinned)
            else if (choice === "archive")
                window.chatStore.setProjectArchived(project.projectId, !project.archived)
            else if (choice === "delete")
                window.deleteProject(project.projectId, project.name)
        }
    }

    ColorPopup {
        id: colorPopup
        objectName: "colorPopup"
        onChosen: (projectId, colorName) => window.chatStore.setProjectColor(projectId, colorName)
    }

    ProjectPicker {
        id: projectPicker
        objectName: "projectPicker"
        chatStore: window.chatStore
        onNewProjectRequested: chatId => window.newProject(
            projectId => window.chatStore.moveChatToProject(chatId, projectId))
    }

    TextDialog {
        id: textDialog
        objectName: "textDialog"
    }

    ConfirmDialog {
        id: confirmDialog
        objectName: "confirmDialog"
        z: 1  // also over Settings, which asks it before deleting a model
    }

    SettingsDialog {
        id: settingsDialog
        objectName: "settingsDialog"
        language: window.language
        logoSource: window.logoSource
        appInfo: window.appInfo
        updater: window.updater
        uninstaller: window.uninstaller
        models: window.models
        speech: window.speech
        desktop: window.desktop
        onCheckForUpdatesRequested: window.checkForUpdates()
        onDeleteAppRequested: deleteAppDialog.open()
        onPluginsRequested: window.openPlugins()
        onDeleteModelRequested: (modelId, name, size) => confirmDialog.ask(
            qsTrId("delete-model-title").arg(name),
            qsTrId("delete-model-message").arg(qsTrId("size-gb").arg(
                (size / 1e9).toLocaleString(Qt.locale(window.language.code), "f", 1))),
            qsTrId("delete"),
            () => window.models.remove(modelId))
    }

    UpdateDialog {
        id: updateDialog
        objectName: "updateDialog"
        updater: window.updater
        logoSource: window.logoSource
    }

    DeleteAppDialog {
        id: deleteAppDialog
        objectName: "deleteAppDialog"
        uninstaller: window.uninstaller
    }
}
