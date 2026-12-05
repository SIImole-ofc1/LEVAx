pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import LEVAx

// Finds chats by their title or messages, forgiving typos. Up and Down move
// through the results, Return opens one, Escape closes.
T.Popup {
    id: popup

    required property var chatStore  // chats.ChatStore
    signal chatChosen(string chatId)

    property var results: []      // [{chatId, title, pinned}], best match first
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

    parent: T.Overlay.overlay
    x: Math.round((parent.width - width) / 2)
    y: Math.round(Math.min(parent.height * 0.14, 120))
    width: Math.min(560, parent.width - 48)
    implicitHeight: content.implicitHeight
    padding: 0
    modal: true
    dim: true
    focus: true

    onAboutToShow: {
        field.clear()
        refresh()
    }
    onOpened: field.forceActiveFocus()

    T.Overlay.modal: Rectangle { color: Theme.dimmer }

    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 100 } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 80 } }

    background: Rectangle {
        radius: 10
        color: Theme.popupBackground
        border.color: Theme.popupBorder
    }

    contentItem: ColumnLayout {
        id: content
        spacing: 0

        Item {
            Layout.fillWidth: true
            implicitHeight: 52

            Icon {
                id: searchIcon
                x: 18
                anchors.verticalCenter: parent.verticalCenter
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
                Accessible.name: "Search chats"

                onTextEdited: popup.refresh()
                Keys.onUpPressed: popup.move(-1)
                Keys.onDownPressed: popup.move(1)
                Keys.onReturnPressed: popup.choose(popup.highlighted)
                Keys.onEnterPressed: popup.choose(popup.highlighted)

                UiText {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    text: "Search chats"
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
            boundsBehavior: Flickable.StopAtBounds
            model: popup.results
            T.ScrollBar.vertical: ThinScrollBar { }

            delegate: Rectangle {
                id: result

                required property int index
                required property var modelData
                readonly property bool highlighted: index === popup.highlighted
                readonly property color contentColor: highlighted ? Theme.selectedText : Theme.textPrimary

                x: 6
                width: resultList.width - 12
                height: 36
                radius: 6
                color: highlighted ? Theme.itemSelected : "transparent"

                Accessible.role: Accessible.ListItem
                Accessible.name: modelData.title
                Accessible.onPressAction: popup.choose(index)

                Icon {
                    id: resultIcon
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    path: result.modelData.pinned ? Icons.pin : Icons.chat
                    color: result.contentColor
                }
                UiText {
                    anchors {
                        left: resultIcon.right
                        leftMargin: 12
                        right: parent.right
                        rightMargin: 12
                        verticalCenter: parent.verticalCenter
                    }
                    text: result.modelData.title
                    color: result.contentColor
                    elide: Text.ElideRight
                }

                HoverHandler {
                    onHoveredChanged: if (hovered) popup.highlighted = result.index
                }
                TapHandler {
                    onTapped: popup.choose(result.index)
                }
            }
        }

        UiText {
            Layout.fillWidth: true
            Layout.margins: 20
            visible: popup.results.length === 0
            horizontalAlignment: Text.AlignHCenter
            text: field.text.trim() === "" ? "No chats yet" : "No chats match"
            color: Theme.textSecondary
        }
    }
}
