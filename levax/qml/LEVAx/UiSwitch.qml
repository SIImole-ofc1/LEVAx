import QtQuick
import QtQuick.Templates as T
import LEVAx

// An on/off switch, without a label (the card it sits on says what it is).
// Space toggles it.
T.Switch {
    id: control

    implicitWidth: 40
    implicitHeight: 22
    padding: 0
    Accessible.role: Accessible.CheckBox

    indicator: Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: control.checked ? Theme.accent : "transparent"
        border.width: control.visualFocus ? 2 : 1
        border.color: control.visualFocus ? Theme.focusRing
                    : control.checked ? Theme.accent
                    : Theme.textSecondary
        Behavior on color { ColorAnimation { duration: Theme.quick } }

        Rectangle {
            readonly property real travel: parent.width - width - 8
            x: 4 + (control.checked !== control.mirrored ? travel : 0)
            anchors.verticalCenter: parent.verticalCenter
            width: control.down ? 16 : 14
            height: 14
            radius: 7
            color: control.checked ? Theme.accentText : Theme.textSecondary
            Behavior on x { NumberAnimation { duration: Theme.moderate; easing.type: Easing.OutCubic } }
            Behavior on width { NumberAnimation { duration: Theme.quick } }
        }
    }
    contentItem: Item { }
}
