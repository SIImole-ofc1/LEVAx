pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import LEVAx

// Finds chats by their name, messages or attached files, forgiving typos.
// Up and Down move through the results, Return opens one, Escape closes.
UiDialog {
    id: popup

    required property var chatStore  // chats.ChatStore
    signal chatChosen(string chatId)

    property var results: []      // [{chatId, title, pinned, projectId, projectColor}], best first
    property int highlighted: 0   // the result Return opens

    function refresh() {
        results = chatStore.search(field.text)
        highlighted = 0
    }

    function choose(index) {
        if (index < 0 || index >= results.length)
            return
        const chatId = results[index].chatId
        close()
        chatChosen(chatId)
    }

    function move(step) {
        if (results.length === 0)
            return
        highlighted = Math.max(0, Math.min(results.length - 1, highlighted + step))
        resultList.positionViewAtIndex(highlighted, ListView.Contain)
    }

    y: Math.round(Math.min(parent.height * 0.14, 120))
    width: Math.min(560, parent.width - 48)
    padding: 0
    transformOrigin: Item.Top

    onAboutToShow: {
        field.clear()
        refresh()
    }
    onOpened: field.forceActiveFocus()

    contentItem: ColumnLayout {
        spacing: 0

        Item {
            Layout.fillWidth: true
            implicitHeight: 52

            Icon {
                id: searchIcon
                anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
                path: Icons.search
                size: 18
                color: Theme.textSecondary
            }

            TextInput {
                id: field
                objectName: "searchField"
                anchors {
                    left: searchIcon.right
                    leftMargin: 12
                    right: parent.right
                    rightMargin: 18
                    verticalCenter: parent.verticalCenter
                }
                clip: true
                color: Theme.textPrimary
                selectionColor: Theme.accent
                selectedTextColor: Theme.accentText
                font.family: Theme.fontFamily
                font.pixelSize: 15
                Accessible.role: Accessible.EditableText
                Accessible.name: qsTrId("search-chats")

                onTextEdited: popup.refresh()
                Keys.onUpPressed: popup.move(-1)
                Keys.onDownPressed: popup.move(1)
                Keys.onReturnPressed: popup.choose(popup.highlighted)
                Keys.onEnterPressed: popup.choose(popup.highlighted)

                UiText {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    text: qsTrId("search-chats")
                    color: Theme.textSecondary
                    font.pixelSize: 15
                    visible: field.length === 0 && field.preeditText.length === 0
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Theme.popupBorder
        }

        ListView {
            id: resultList
            objectName: "searchResults"
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 320)
            Layout.topMargin: 6
            Layout.bottomMargin: 6
            visible: count > 0
            clip: true
            boundsBehavior: Flickable.OvershootBounds  // springs back at the ends, as on macOS
            model: popup.results
            T.ScrollBar.vertical: ThinScrollBar { }

            delegate: Rectangle {
                id: result

                required property int index
                required property var modelData
                readonly property bool highlighted: index === popup.highlighted
                readonly property color contentColor: highlighted ? Theme.selectedText : Theme.textPrimary
                readonly property string title: modelData.title !== "" ? modelData.title : qsTrId("new-chat")

                x: 6  // the same margin on both sides, so also right for right-to-left
                width: resultList.width - 12
                height: 36
                radius: 6
                color: highlighted ? Theme.itemSelected : "transparent"

                Accessible.role: Accessible.ListItem
                Accessible.name: title
                Accessible.onPressAction: popup.choose(index)

                Icon {
                    id: resultIcon
                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                    path: result.modelData.pinned ? Icons.pin : Icons.chat
                    color: result.contentColor
                }
                UiText {
                    anchors {
                        left: resultIcon.right
                        leftMargin: 12
                        right: projectDot.visible ? projectDot.left : parent.right
                        rightMargin: 12
                        verticalCenter: parent.verticalCenter
                    }
                    text: result.title
                    color: result.contentColor
                    elide: Text.ElideRight
                }
                Rectangle {
                    id: projectDot
                    anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    width: 6
                    height: 6
                    radius: 3
                    color: Theme.projectColor(result.modelData.projectColor)
                    visible: result.modelData.projectColor !== ""
                }

                // Keeps the click, so nothing under the dialog gets it too
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: popup.highlighted = result.index
                    onClicked: popup.choose(result.index)
                }
            }
        }

        UiText {
            Layout.fillWidth: true
            Layout.margins: 20
            visible: popup.results.length === 0
            horizontalAlignment: Text.AlignHCenter
            text: field.text.trim() === "" ? qsTrId("no-chats-yet") : qsTrId("no-chats-match")
            color: Theme.textSecondary
        }
    }
}
