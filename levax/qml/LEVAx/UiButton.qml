import QtQuick
import QtQuick.Templates as T
import LEVAx

// A push button with a text label. A danger button is red, for actions
// such as Delete that can't be undone.
T.Button {
    id: control

    property bool danger: false

    implicitWidth: Math.max(80, implicitContentWidth + leftPadding + rightPadding)
    implicitHeight: 32
    leftPadding: 16
    rightPadding: 16
    font.family: Theme.fontFamily
    font.pixelSize: 13

    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()

    contentItem: UiText {
        text: control.text
        font: control.font
        color: control.danger ? Theme.dangerText : Theme.textPrimary
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
    }

    background: Rectangle {
        radius: 6
        color: control.danger ? Theme.danger : Theme.controlBackground
        border.width: control.visualFocus ? 2 : 1
        border.color: control.visualFocus ? Theme.focusRing
                    : Theme.highContrast && control.hovered ? Theme.accent
                    : control.danger ? Theme.danger
                    : Theme.controlBorder

        // Darkens or lightens the button under the pointer
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            visible: !Theme.highContrast
            color: control.down ? (Theme.dark ? "#0dffffff" : "#14000000")
                 : control.hovered ? (Theme.dark ? "#14ffffff" : "#0a000000")
                 : "transparent"
        }
    }
}
