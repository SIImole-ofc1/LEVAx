pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import LEVAx

// The open chat: its title, its messages, and the box to write in.
Item {
    id: page

    required property var chatStore  // chats.ChatStore

    // Messages and the composer share one centred column, at most this wide
    readonly property real columnWidth: Math.min(width - 48, 720)

    function focusComposer() {
        composer.focusInput()
    }

    UiText {
        id: heading
        objectName: "chatTitle"
        anchors { left: parent.left; right: parent.right; top: parent.top; leftMargin: 24; rightMargin: 24 }
        height: 44
        verticalAlignment: Text.AlignVCenter
        text: page.chatStore.currentTitle
        font.pixelSize: 15
        font.weight: Font.DemiBold
        elide: Text.ElideRight
    }

    ListView {
        id: messageList
        objectName: "messageList"
        anchors { left: parent.left; right: parent.right; top: heading.bottom; bottom: composer.top; bottomMargin: 8 }
        clip: true
        spacing: 12
        topMargin: 12
        bottomMargin: 12
        boundsBehavior: Flickable.StopAtBounds
        model: page.chatStore.currentMessages
        T.ScrollBar.vertical: ThinScrollBar { }

        // Show the latest message, also after switching chats
        onCountChanged: Qt.callLater(positionViewAtEnd)
        onModelChanged: Qt.callLater(positionViewAtEnd)

        // Your messages, on the right
        delegate: Item {
            id: message

            required property var modelData

            width: messageList.width
            implicitHeight: bubble.height

            Rectangle {
                id: bubble
                x: (message.width + page.columnWidth) / 2 - width
                width: messageText.width + 28
                height: messageText.height + 20
                radius: 12
                color: Theme.bubbleBackground
                border.color: Theme.bubbleBorder

                TextEdit {
                    id: messageText
                    x: 14
                    y: 10
                    width: Math.min(implicitWidth, page.columnWidth * 0.8 - 28)
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    text: message.modelData.text
                    color: Theme.textPrimary
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.accentText
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                }
            }
        }
    }

    // Until the first message
    ColumnLayout {
        anchors.centerIn: messageList
        width: page.columnWidth
        visible: messageList.count === 0
        spacing: 8

        UiText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: "Start a new chat"
            font.pixelSize: 22
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
        }
        UiText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: "Your chats are saved on this computer."
            color: Theme.textSecondary
            wrapMode: Text.Wrap
        }
    }

    Composer {
        id: composer
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 24 }
        width: page.columnWidth
        onSend: text => page.chatStore.sendMessage(text)
    }
}
