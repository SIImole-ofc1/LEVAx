pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import LEVAx

// Projects keep related chats together. The page shows all projects, active
// or archived, or one open project: its name, description and chats.
Item {
    id: page

    required property var main       // Main.qml
    required property var chatStore  // chats.ChatStore

    property bool showArchived: false
    readonly property string projectId: chatStore.viewedProjectId  // "" for the list
    readonly property var project: chatStore.viewedProject         // {} for the list

    // What the project menu needs to know about the open project
    function projectSummary() {
        return { projectId: project.projectId, name: project.name, colorName: project.colorName,
                 pinned: project.pinned, archived: project.archived }
    }

    onProjectIdChanged: {
        description.text = project.description ?? ""
        viewIn.restart()
    }

    ParallelAnimation {
        id: viewIn
        NumberAnimation { target: views; property: "opacity"; from: 0; to: 1; duration: Theme.moderate }
        NumberAnimation {
            target: viewShift
            property: "y"
            from: 10
            to: 0
            duration: Theme.moderate
            easing.type: Easing.OutCubic
        }
    }

    Item {
        id: views
        anchors.fill: parent
        transform: Translate { id: viewShift }

        // ---- All projects ----

        Item {
            id: listView
            objectName: "projectList"
            anchors.fill: parent
            visible: page.projectId === ""

            RowLayout {
                id: listHeader
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    leftMargin: 36
                    rightMargin: 36
                    topMargin: Math.max(30, Math.min(page.main.pageInset, 44))  // below the sidebar button while it's hidden
                }
                spacing: 12

                UiText {
                    Layout.fillWidth: true
                    text: qsTrId("projects")
                    font.pixelSize: 28
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                UiButton {
                    objectName: "newProjectButton"
                    accent: true
                    iconPath: Icons.plus
                    text: qsTrId("new-project")
                    onClicked: page.main.newProject(projectId => page.main.openProject(projectId))
                }
            }

            ChoiceButtons {
                id: filter
                objectName: "projectFilter"
                anchors { left: parent.left; top: listHeader.bottom; leftMargin: 36; topMargin: 18 }
                Accessible.name: qsTrId("projects")
                options: [qsTrId("active"), qsTrId("archived")]
                currentIndex: page.showArchived ? 1 : 0
                onActivated: index => page.showArchived = index === 1
            }

            GridView {
                id: grid
                objectName: "projectGrid"
                anchors {
                    left: parent.left
                    right: parent.right
                    top: filter.bottom
                    bottom: parent.bottom
                    leftMargin: 30
                    rightMargin: 30
                    topMargin: 18
                }
                readonly property int columns: Math.max(1, Math.floor(width / 270))
                cellWidth: Math.floor(width / columns)
                cellHeight: 148
                topMargin: 4  // room for a card to rise under the pointer
                bottomMargin: 24
                clip: true
                boundsBehavior: Flickable.OvershootBounds  // springs back at the ends, as on macOS
                model: page.showArchived ? page.chatStore.archivedProjects : page.chatStore.projects
                T.ScrollBar.vertical: ThinScrollBar { }

                add: Transition {
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.moderate }
                    NumberAnimation {
                        property: "scale"
                        from: 0.9
                        to: 1
                        duration: Theme.moderate
                        easing.type: Easing.OutCubic
                    }
                }
                remove: Transition {
                    NumberAnimation { property: "opacity"; to: 0; duration: Theme.quick }
                    NumberAnimation { property: "scale"; to: 0.9; duration: Theme.quick }
                }
                displaced: Transition {
                    NumberAnimation { properties: "x,y"; duration: Theme.moderate; easing.type: Easing.OutCubic }
                    NumberAnimation { property: "opacity"; to: 1; duration: Theme.quick }
                    NumberAnimation { property: "scale"; to: 1; duration: Theme.quick }
                }

                delegate: ProjectCard {
                    id: card
                    objectName: "projectCard"
                    width: grid.cellWidth - 12
                    height: grid.cellHeight - 12
                    menuOpen: page.main.projectMenuProjectId === projectId
                    onClicked: page.main.openProject(projectId)
                    onMenuRequested: (x, y, fromKeyboard) => page.main.showProjectMenu(card, x, y, fromKeyboard, {
                        projectId: card.projectId, name: card.name, colorName: card.colorName,
                        pinned: card.pinned, archived: card.archived
                    })
                }
            }

            ColumnLayout {
                anchors.centerIn: grid
                width: Math.min(grid.width - 24, 420)
                visible: grid.count === 0
                spacing: 0

                Icon {
                    Layout.alignment: Qt.AlignHCenter
                    path: page.showArchived ? Icons.archive : Icons.projects
                    size: 40
                    color: Theme.textSecondary
                }
                UiText {
                    Layout.fillWidth: true
                    Layout.topMargin: 16
                    horizontalAlignment: Text.AlignHCenter
                    text: page.showArchived ? qsTrId("archived-empty") : qsTrId("projects-empty-title")
                    font.pixelSize: 18
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                }
                UiText {
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    horizontalAlignment: Text.AlignHCenter
                    visible: !page.showArchived
                    text: qsTrId("projects-empty-text")
                    color: Theme.textSecondary
                    wrapMode: Text.Wrap
                }
            }
        }

        // ---- One project ----

        Item {
            id: projectView
            objectName: "projectView"
            anchors.fill: parent
            visible: page.projectId !== ""

            // Clicking empty space finishes editing the description
            TapHandler { onTapped: projectView.forceActiveFocus() }

            HeaderButton {
                id: backButton
                objectName: "backToProjects"
                anchors { left: parent.left; top: parent.top; leftMargin: Math.max(28, page.main.pageInset); topMargin: 14 }
                text: qsTrId("all-projects")
                iconPath: backButton.LayoutMirroring.enabled ? Icons.forward : Icons.back
                textColor: Theme.textSecondary
                strong: false
                pixelSize: 13
                onClicked: page.chatStore.viewedProjectId = ""
            }

            RowLayout {
                id: projectHeader
                anchors { left: parent.left; right: parent.right; top: backButton.bottom; leftMargin: 36; rightMargin: 36; topMargin: 14 }
                spacing: 8

                Rectangle {
                    readonly property color projectColor: Theme.projectColor(page.project.colorName ?? "")
                    implicitWidth: 44
                    implicitHeight: 44
                    radius: 10
                    color: Qt.rgba(projectColor.r, projectColor.g, projectColor.b, 0.16)
                    border.width: Theme.highContrast ? 1 : 0
                    border.color: projectColor

                    Icon {
                        anchors.centerIn: parent
                        path: Icons.projects
                        size: 22
                        color: parent.projectColor
                    }
                }
                HeaderButton {
                    objectName: "projectTitle"
                    Layout.maximumWidth: Math.max(80, projectHeader.width - 44 - projectMore.width - newChatButton.width - 40)
                    text: page.project.name ?? ""
                    pixelSize: 24
                    toolTip: qsTrId("rename")
                    onClicked: page.main.renameProject(page.projectId, page.project.name)
                }
                IconButton {
                    id: projectMore
                    objectName: "projectMenuButton"
                    iconPath: Icons.more
                    text: qsTrId("project-options")
                    toolTip: text
                    onClicked: {
                        const edge = projectMore.LayoutMirroring.enabled ? projectMore.width : 0
                        page.main.showProjectMenu(projectMore, edge, projectMore.height + 2, false,
                                                  page.projectSummary())
                    }
                }
                Item { Layout.fillWidth: true }
                UiButton {
                    id: newChatButton
                    objectName: "projectNewChat"
                    accent: true
                    iconPath: Icons.plus
                    text: qsTrId("new-chat")
                    onClicked: page.main.newChat(page.projectId)
                }
            }

            // The description, edited in place
            Rectangle {
                id: descriptionBox
                anchors { left: parent.left; right: parent.right; top: projectHeader.bottom; leftMargin: 28; rightMargin: 28; topMargin: 10 }
                height: description.implicitHeight + 16
                radius: 6
                color: description.activeFocus ? Theme.controlBackground : "transparent"
                border.width: description.activeFocus ? 2 : descriptionHover.hovered ? 1 : 0
                border.color: description.activeFocus ? Theme.accent : Theme.controlBorder

                T.TextArea {
                    id: description
                    objectName: "projectDescription"
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 8 }
                    padding: 0
                    horizontalAlignment: TextEdit.AlignLeft  // the start of the layout, as in UiText
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    color: activeFocus ? Theme.textPrimary : Theme.textSecondary
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.accentText
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    placeholderText: qsTrId("add-description")
                    Accessible.name: placeholderText

                    onEditingFinished: page.chatStore.setProjectDescription(page.projectId, text)
                    Keys.onPressed: event => {
                        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                                && !(event.modifiers & Qt.ShiftModifier)) {
                            projectView.forceActiveFocus()
                            event.accepted = true
                        } else if (event.key === Qt.Key_Escape) {
                            text = page.project.description ?? ""
                            projectView.forceActiveFocus()
                            event.accepted = true
                        }
                    }

                    UiText {
                        anchors.fill: parent
                        text: description.placeholderText
                        color: Theme.textSecondary
                        font.pixelSize: 14
                        elide: Text.ElideRight
                        visible: description.length === 0 && description.preeditText.length === 0
                    }
                }

                HoverHandler {
                    id: descriptionHover
                    cursorShape: Qt.IBeamCursor
                }
            }

            Rectangle {
                id: archivedNote
                objectName: "archivedNote"
                anchors { left: parent.left; right: parent.right; top: descriptionBox.bottom; leftMargin: 36; rightMargin: 36; topMargin: 12 }
                visible: page.project.archived === true
                height: visible ? noteRow.implicitHeight + 20 : 0
                radius: 8
                color: Theme.cardBackground
                border.color: Theme.cardBorder

                RowLayout {
                    id: noteRow
                    anchors { fill: parent; margins: 10; leftMargin: 14 }
                    spacing: 10

                    Icon {
                        path: Icons.archive
                        color: Theme.textSecondary
                    }
                    UiText {
                        Layout.fillWidth: true
                        text: qsTrId("project-archived-note")
                        color: Theme.textSecondary
                        font.pixelSize: 13
                        wrapMode: Text.Wrap
                    }
                    UiButton {
                        objectName: "unarchiveButton"
                        text: qsTrId("unarchive")
                        onClicked: page.chatStore.setProjectArchived(page.projectId, false)
                    }
                }
            }

            Flickable {
                id: chatScroll
                anchors {
                    left: parent.left
                    right: parent.right
                    top: archivedNote.visible ? archivedNote.bottom : descriptionBox.bottom
                    bottom: parent.bottom
                    topMargin: 18
                }
                contentHeight: chatColumn.implicitHeight + 24
                clip: true
                boundsBehavior: Flickable.OvershootBounds  // springs back at the ends, as on macOS
                T.ScrollBar.vertical: ThinScrollBar { }

                Column {
                    id: chatColumn
                    anchors { left: parent.left; right: parent.right; leftMargin: 28; rightMargin: 28 }
                    spacing: 2

                    UiText {
                        width: parent.width  // a Column doesn't mirror its items
                        leftPadding: 14
                        rightPadding: 14
                        bottomPadding: 6
                        text: qsTrId("chats")
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                        color: Theme.textSecondary
                    }
                    ChatList {
                        id: projectChatList
                        objectName: "projectChatList"
                        width: parent.width
                        main: page.main
                        model: page.chatStore.projectChats
                    }
                    UiText {
                        width: parent.width
                        leftPadding: 14
                        rightPadding: 14
                        visible: projectChatList.count === 0
                        text: qsTrId("project-chats-empty")
                        color: Theme.textSecondary
                        font.pixelSize: 13
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }
}
