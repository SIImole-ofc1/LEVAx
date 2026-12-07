pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import LEVAx

// Moves a chat into a project: the projects to choose from (the chat's own
// one is ticked), and a button to make a new one. Up and Down move through
// the list, Return chooses.
UiDialog {
    id: picker

    required property var chatStore  // chats.ChatStore
    property string chatId
    property string currentProjectId
    property int highlighted: 0
    signal newProjectRequested(string chatId)

    function ask(chatId, projectId) {
        picker.chatId = chatId
        currentProjectId = projectId
        highlighted = 0
        open()
    }

    function moveTo(projectId) {
        close()
        chatStore.moveChatToProject(chatId, projectId)
    }

    function chooseHighlighted() {
        const project = chatStore.projects.get(highlighted)
        if (project.projectId)
            moveTo(project.projectId)
    }

    function move(step) {
        if (projectList.count === 0)
            return
        highlighted = Math.max(0, Math.min(projectList.count - 1, highlighted + step))
        projectList.positionViewAtIndex(highlighted, ListView.Contain)
    }

    width: Math.min(400, parent.width - 48)

    onOpened: projectList.forceActiveFocus()

    contentItem: ColumnLayout {
        spacing: 0

        UiText {
            Layout.fillWidth: true
            text: qsTrId("move-to-project")
            font.pixelSize: 18
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
        }

        ListView {
            id: projectList
            objectName: "projectPickerList"
            Layout.fillWidth: true
            Layout.topMargin: 12
            Layout.preferredHeight: Math.min(contentHeight, 300)
            visible: count > 0
            clip: true
            boundsBehavior: Flickable.OvershootBounds  // springs back at the ends, as on macOS
            model: picker.chatStore.projects
            T.ScrollBar.vertical: ThinScrollBar { }

            Keys.onUpPressed: picker.move(-1)
            Keys.onDownPressed: picker.move(1)
            Keys.onReturnPressed: picker.chooseHighlighted()
            Keys.onEnterPressed: picker.chooseHighlighted()

            delegate: Rectangle {
                id: row

                required property int index
                required property string projectId
                required property string name
                required property string colorName
                readonly property bool highlighted: picker.highlighted === index
                readonly property color contentColor: highlighted ? Theme.selectedText : Theme.textPrimary

                width: projectList.width
                height: 36
                radius: 6
                color: highlighted ? Theme.itemSelected : "transparent"

                Accessible.role: Accessible.ListItem
                Accessible.name: name
                Accessible.onPressAction: picker.moveTo(projectId)

                Icon {
                    id: folder
                    anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                    path: Icons.projects
                    color: row.highlighted && Theme.highContrast ? Theme.selectedText
                                                               : Theme.projectColor(row.colorName)
                }
                UiText {
                    anchors {
                        left: folder.right
                        leftMargin: 10
                        right: tick.left
                        rightMargin: 8
                        verticalCenter: parent.verticalCenter
                    }
                    text: row.name
                    color: row.contentColor
                    elide: Text.ElideRight
                }
                Icon {
                    id: tick
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    visible: row.projectId === picker.currentProjectId
                    path: Icons.check
                    color: row.contentColor
                }

                // Keeps the click, so nothing under the dialog gets it too
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: picker.highlighted = row.index
                    onClicked: picker.moveTo(row.projectId)
                }
            }
        }

        UiText {
            Layout.fillWidth: true
            Layout.topMargin: 12
            visible: projectList.count === 0
            text: qsTrId("projects-empty-title")
            color: Theme.textSecondary
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 20
            spacing: 8

            UiButton {
                objectName: "pickerNewProject"
                iconPath: Icons.plus
                text: qsTrId("new-project")
                onClicked: {
                    const chatId = picker.chatId
                    picker.close()
                    picker.newProjectRequested(chatId)
                }
            }
            Item { Layout.fillWidth: true }
            UiButton {
                text: qsTrId("cancel")
                onClicked: picker.close()
            }
        }
    }
}
