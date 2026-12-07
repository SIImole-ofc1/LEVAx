pragma ComponentBehavior: Bound
import QtQuick
import LEVAx

// A row of options with one chosen, like a segmented control. The left and
// right arrow keys move the choice.
Rectangle {
    id: control

    property list<string> options
    property int currentIndex: -1
    signal activated(int index)  // the user chose the option at index

    function choose(index) {
        if (index >= 0 && index < options.length && index !== currentIndex)
            activated(index)
    }

    implicitWidth: row.implicitWidth + 2 * row.anchors.margins
    implicitHeight: 32
    radius: 6
    color: Theme.controlBackground
    border.width: activeFocus ? 2 : 1  // keyboard focus ring
    border.color: activeFocus ? Theme.focusRing : Theme.controlBorder
    activeFocusOnTab: true

    Accessible.role: Accessible.Grouping
    Keys.onLeftPressed: choose(currentIndex - 1)
    Keys.onRightPressed: choose(currentIndex + 1)

    Row {
        id: row
        anchors { fill: parent; margins: 3 }
        spacing: 2

        Repeater {
            model: control.options

            delegate: Rectangle {
                id: option

                required property int index
                required property string modelData
                readonly property bool chosen: index === control.currentIndex

                objectName: control.objectName + "-" + index
                width: label.implicitWidth + 24
                height: row.height
                radius: 4
                color: chosen ? Theme.accent
                     : area.pressed ? Theme.itemPressed
                     : area.containsMouse ? Theme.itemHover
                     : Qt.alpha(Theme.itemHover, 0)  // fades in from clear, not from black

                Behavior on color { ColorAnimation { duration: Theme.quick } }
                border.width: !chosen && area.containsMouse ? 1 : 0
                border.color: Theme.hoverBorder

                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData
                Accessible.checkable: true
                Accessible.checked: chosen
                Accessible.onPressAction: control.choose(index)

                UiText {
                    id: label
                    anchors.centerIn: parent
                    text: option.modelData
                    color: option.chosen ? Theme.accentText : Theme.textPrimary
                    font.pixelSize: 13
                }

                // A MouseArea keeps the click, so in a dialog nothing
                // under it gets the click too
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: control.choose(option.index)
                }
            }
        }
    }
}
