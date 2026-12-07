pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import LEVAx

// A text button in a page header, such as a chat's name (click to rename
// it) or the project the chat is in. Disabled, it looks like plain text.
T.AbstractButton {
    id: control

    property string iconPath
    property color iconColor: Theme.textSecondary
    property color textColor: Theme.textPrimary
    property int pixelSize: 15
    property bool strong: true  // semibold text
    property string toolTip

    implicitWidth: implicitContentWidth + leftPadding + rightPadding
    implicitHeight: 30
    leftPadding: 8
    rightPadding: 8
    Accessible.name: text

    contentItem: Item {
        implicitWidth: (icon.visible ? icon.width + 6 : 0) + label.implicitWidth
        implicitHeight: label.implicitHeight

        Icon {
            id: icon
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            visible: control.iconPath !== ""
            path: control.iconPath
            color: control.iconColor
        }
        UiText {
            id: label
            anchors {
                left: icon.visible ? icon.right : parent.left
                leftMargin: icon.visible ? 6 : 0
                right: parent.right
                verticalCenter: parent.verticalCenter
            }
            text: control.text
            color: control.textColor
            font.pixelSize: control.pixelSize
            font.weight: control.strong ? Font.DemiBold : Font.Normal
            elide: Text.ElideRight
        }
    }

    background: Rectangle {
        radius: 6
        color: control.enabled && control.down ? Theme.itemPressed
             : control.enabled && control.hovered ? Theme.itemHover
             : Qt.alpha(Theme.itemHover, 0)  // fades in from clear, not from black
        scale: control.down ? 0.97 : 1

        Behavior on color { ColorAnimation { duration: Theme.quick } }
        Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Easing.OutCubic } }
        border.width: control.visualFocus ? 2 : Theme.highContrast && control.enabled && control.hovered ? 1 : 0
        border.color: control.visualFocus ? Theme.focusRing : Theme.hoverBorder
    }

    Loader {
        active: control.toolTip !== "" && control.hovered
        sourceComponent: UiToolTip {
            parent: control
            text: control.toolTip
            visible: true
        }
    }
}
