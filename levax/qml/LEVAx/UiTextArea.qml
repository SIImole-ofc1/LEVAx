pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import LEVAx

// A box to write several lines in, such as notes. It scrolls when the text
// is longer than the box. With maximumLength, the text is kept that short
// and a count shows how much is left.
Rectangle {
    id: box

    property alias text: area.text
    property alias placeholderText: area.placeholderText
    property int maximumLength: 0  // characters; 0 for no limit
    readonly property alias activeFocusInside: area.activeFocus
    signal edited()  // the text changed

    function focusText() {
        area.forceActiveFocus()
    }

    implicitWidth: 320
    implicitHeight: 110
    radius: 8
    color: Theme.controlBackground
    border.width: area.activeFocus ? 2 : 1
    border.color: area.activeFocus ? Theme.accent : Theme.controlBorder

    Flickable {
        id: flick
        anchors { fill: parent; margins: 10; bottomMargin: box.maximumLength > 0 ? 24 : 10 }
        contentHeight: area.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        T.ScrollBar.vertical: ThinScrollBar { }

        T.TextArea.flickable: T.TextArea {
            id: area
            padding: 0
            // The template has no size of its own: without these the text
            // counts as one line high and can't scroll
            implicitWidth: contentWidth + leftPadding + rightPadding
            implicitHeight: contentHeight + topPadding + bottomPadding
            wrapMode: TextEdit.Wrap
            textFormat: TextEdit.PlainText
            color: Theme.textPrimary
            selectionColor: Theme.accent
            selectedTextColor: Theme.accentText
            font.family: Theme.fontFamily
            font.pixelSize: 13
            Accessible.name: placeholderText

            onTextChanged: {
                if (box.maximumLength > 0 && length > box.maximumLength) {
                    const cursor = cursorPosition
                    text = text.slice(0, box.maximumLength)
                    cursorPosition = Math.min(cursor, length)
                    return  // the change above comes back here
                }
                box.edited()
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

        // The template TextArea doesn't draw its placeholder, so draw it here
        UiText {
            width: flick.width
            text: area.placeholderText
            color: Theme.textSecondary
            font: area.font
            wrapMode: Text.Wrap
            visible: area.length === 0 && area.preeditText.length === 0
        }
    }

    // How many characters there are, of how many there can be
    UiText {
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 10; bottomMargin: 6 }
        visible: box.maximumLength > 0
        text: area.length + " / " + box.maximumLength
        color: area.length >= box.maximumLength ? Theme.danger : Theme.textSecondary
        font.pixelSize: 11
    }

    // A click anywhere in the box starts writing
    TapHandler {
        onTapped: area.forceActiveFocus()
    }
}
