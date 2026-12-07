import QtQuick
import QtQuick.Templates as T
import LEVAx

// A one-line box to type in, such as a name.
T.TextField {
    id: control

    implicitWidth: 240
    implicitHeight: 34
    leftPadding: 10
    rightPadding: 10
    verticalAlignment: TextInput.AlignVCenter
    color: Theme.textPrimary
    selectionColor: Theme.accent
    selectedTextColor: Theme.accentText
    placeholderTextColor: Theme.textSecondary
    font.family: Theme.fontFamily
    font.pixelSize: 14
    Accessible.name: placeholderText

    // The template doesn't draw its placeholder, so draw it here
    UiText {
        anchors {
            fill: parent
            leftMargin: control.leftPadding
            rightMargin: control.rightPadding
        }
        verticalAlignment: Text.AlignVCenter
        text: control.placeholderText
        color: control.placeholderTextColor
        font: control.font
        elide: Text.ElideRight
        visible: control.length === 0 && control.preeditText.length === 0
    }

    background: Rectangle {
        radius: 6
        color: Theme.controlBackground
        border.width: control.activeFocus ? 2 : 1
        border.color: control.activeFocus ? Theme.accent : Theme.controlBorder
    }
}
