import QtQuick
import QtQuick.Templates as T
import LEVAx

// The box to write a message in. It grows with the text up to a limit,
// then scrolls. Return sends; Shift+Return starts a new line.
Rectangle {
    id: composer

    signal send(string text)

    readonly property bool canSend: input.text.trim().length > 0
    readonly property real maxTextHeight: 200

    function focusInput() {
        input.forceActiveFocus()
    }

    function submit() {
        if (!canSend)
            return
        send(input.text)
        input.clear()
    }

    implicitHeight: Math.min(input.implicitHeight, maxTextHeight) + 24
    radius: 12
    color: Theme.controlBackground
    border.width: input.activeFocus && Theme.highContrast ? 2 : 1
    border.color: input.activeFocus ? Theme.accent : Theme.controlBorder

    Flickable {
        id: flick
        anchors {
            left: parent.left
            right: sendButton.left
            top: parent.top
            bottom: parent.bottom
            leftMargin: 16
            rightMargin: 8
            topMargin: 12
            bottomMargin: 12
        }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        T.ScrollBar.vertical: ThinScrollBar { }

        T.TextArea.flickable: T.TextArea {
            id: input
            objectName: "messageInput"
            padding: 0
            wrapMode: TextEdit.Wrap
            textFormat: TextEdit.PlainText
            color: Theme.textPrimary
            selectionColor: Theme.accent
            selectedTextColor: Theme.accentText
            font.family: Theme.fontFamily
            font.pixelSize: 14
            placeholderText: "Write a message…"
            Accessible.name: "Message"

            Keys.onPressed: event => {
                if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                        && !(event.modifiers & Qt.ShiftModifier)) {
                    composer.submit()
                    event.accepted = true
                }
            }

            // Keep the cursor in view while the text scrolls
            onCursorRectangleChanged: {
                const top = cursorRectangle.y
                const bottom = top + cursorRectangle.height
                if (top < flick.contentY)
                    flick.contentY = top
                else if (bottom > flick.contentY + flick.height)
                    flick.contentY = bottom - flick.height
            }
        }
    }

    // The template TextArea doesn't draw its placeholder, so draw it here
    UiText {
        anchors { left: flick.left; right: flick.right; top: flick.top }
        text: input.placeholderText
        color: Theme.textSecondary
        elide: Text.ElideRight
        visible: input.length === 0 && input.preeditText.length === 0
    }

    IconButton {
        id: sendButton
        objectName: "sendButton"
        anchors { right: parent.right; rightMargin: 8; bottom: parent.bottom; bottomMargin: 8 }
        width: 28
        height: 28
        filled: true
        enabled: composer.canSend
        iconPath: Icons.send
        text: "Send"
        onClicked: composer.submit()
    }
}
