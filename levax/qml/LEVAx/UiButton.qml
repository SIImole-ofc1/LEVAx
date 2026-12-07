import QtQuick
import QtQuick.Templates as T
import LEVAx

// A push button with a text label and, optionally, an icon before it. An
// accent button is the main action of a page or dialog, such as Create; a
// danger button is red, for actions such as Delete that can't be undone.
T.Button {
    id: control

    property bool accent: false
    property bool danger: false
    property string iconPath
    readonly property color contentColor: !enabled ? Theme.textSecondary
                                        : danger ? Theme.dangerText
                                        : accent ? Theme.accentText
                                        : Theme.textPrimary

    implicitWidth: Math.max(80, implicitContentWidth + leftPadding + rightPadding)
    implicitHeight: 32
    leftPadding: 14
    rightPadding: 14
    font.family: Theme.fontFamily
    font.pixelSize: 13

    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()

    contentItem: Item {
        scale: control.down ? 0.97 : 1
        implicitWidth: row.implicitWidth

        Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Easing.OutCubic } }

        implicitHeight: row.implicitHeight

        Row {
            id: row
            anchors.centerIn: parent
            spacing: 6

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: control.iconPath !== ""
                path: control.iconPath
                color: control.contentColor
            }
            UiText {
                anchors.verticalCenter: parent.verticalCenter
                text: control.text
                font: control.font
                color: control.contentColor
            }
        }
    }

    background: Rectangle {
        radius: 6
        color: !control.enabled && (control.accent || control.danger) ? Theme.fillDisabled
             : control.danger ? Theme.danger
             : control.accent ? Theme.accent
             : Theme.controlBackground
        border.width: control.visualFocus ? 2 : 1
        border.color: control.visualFocus ? Theme.focusRing
                    : Theme.highContrast && control.hovered ? Theme.accent
                    : control.danger && control.enabled ? Theme.danger
                    : control.accent && control.enabled ? Theme.accent
                    : Theme.controlBorder
        scale: control.down ? 0.97 : 1

        Behavior on color { ColorAnimation { duration: Theme.quick } }
        Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Easing.OutCubic } }

        // Darkens or lightens the button under the pointer
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            visible: !Theme.highContrast && control.enabled
            color: control.accent || control.danger
                   ? (control.down ? "#26000000" : control.hovered ? "#1affffff" : "transparent")
                   : control.down ? (Theme.dark ? "#0dffffff" : "#14000000")
                   : control.hovered ? (Theme.dark ? "#14ffffff" : "#0a000000")
                   : Theme.dark ? "#00ffffff" : "#00000000"

            Behavior on color { ColorAnimation { duration: Theme.quick } }
        }
    }
}
