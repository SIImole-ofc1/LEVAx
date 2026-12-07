pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import LEVAx

// A small button that shows only an icon; text names it for screen readers,
// and toolTip, if set, appears under the pointer. A filled button is a round
// accent-coloured one, for the main action.
T.AbstractButton {
    id: control

    property string iconPath
    property int iconSize: 16
    property bool filled: false
    property string toolTip
    property color iconColor: !filled ? Theme.textPrimary
                            : enabled ? Theme.accentText
                            : Theme.textSecondary

    implicitWidth: 28
    implicitHeight: 28
    Accessible.name: text

    background: Rectangle {
        radius: control.filled ? width / 2 : 6
        color: control.filled ? (control.enabled ? Theme.accent : Theme.fillDisabled)
             : control.down ? Theme.itemPressed
             : control.hovered || control.checked ? Theme.itemHover
             : Qt.alpha(Theme.itemHover, 0)  // fades in from clear, not from black
        border.width: control.visualFocus ? 2
                    : Theme.highContrast && (control.hovered || control.filled) ? 1
                    : 0
        border.color: control.visualFocus ? Theme.focusRing
                    : control.filled && !control.enabled ? Theme.textSecondary
                    : Theme.hoverBorder
        scale: control.down ? Theme.pressedScale : 1

        Behavior on color { ColorAnimation { duration: Theme.quick } }
        Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Easing.OutCubic } }

        // Darkens or lightens a filled button under the pointer
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            visible: control.filled && control.enabled && !Theme.highContrast
            color: control.down ? "#26000000" : control.hovered ? "#1affffff" : "#00ffffff"

            Behavior on color { ColorAnimation { duration: Theme.quick } }
        }
    }

    contentItem: Item {
        scale: control.down ? Theme.pressedScale : 1

        Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Easing.OutCubic } }

        Icon {
            anchors.centerIn: parent
            size: control.iconSize
            path: control.iconPath
            color: control.iconColor
        }
    }

    // Made only while the pointer is over the button
    Loader {
        active: control.toolTip !== "" && control.hovered
        sourceComponent: UiToolTip {
            parent: control
            text: control.toolTip
            visible: true
        }
    }
}
