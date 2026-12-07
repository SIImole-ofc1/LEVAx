pragma ComponentBehavior: Bound
import QtQuick
import LEVAx

// A row of options with one chosen, like a segmented control. The chosen
// one's background moves like rubber to the option clicked; inside it the
// labels are copies in the colour for the accent, so a label changes colour
// just where the background covers it. A pressed option sinks in a little.
// The left and right arrow keys move the choice.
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
            id: buttons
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
                color: chosen ? Qt.alpha(Theme.itemHover, 0)  // the highlight is under it
                     : area.pressed ? Theme.itemPressed
                     : area.containsMouse ? Theme.itemHover
                     : Qt.alpha(Theme.itemHover, 0)  // fades in from clear, not from black
                scale: area.pressed && !chosen ? 0.96 : 1

                Behavior on color { ColorAnimation { duration: Theme.quick } }
                Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Easing.OutCubic } }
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
                    color: Theme.textPrimary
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

    // Over the buttons, which it doesn't take clicks from: the copies of
    // the labels in it hide the labels under it
    RubberHighlight {
        objectName: control.objectName + "-highlight"
        x: row.x
        y: row.y
        width: row.width
        height: row.height
        horizontal: true
        color: Theme.accent
        radius: 4
        // In high contrast too: the labels in it are its own
        animated: true
        selected: buttons.count > 0 && control.currentIndex >= 0 ? buttons.itemAt(control.currentIndex) : null
        targetStart: current ? current.x : 0
        targetLength: current ? current.width : 0

        Row {
            spacing: row.spacing
            height: parent.height

            Repeater {
                model: control.options

                delegate: Item {
                    required property int index
                    required property string modelData
                    readonly property Item original: buttons.count > index ? buttons.itemAt(index) : null

                    width: original ? original.width : 0
                    height: parent.height

                    UiText {
                        anchors.centerIn: parent
                        text: parent.modelData
                        color: Theme.accentText
                        font.pixelSize: 13
                    }
                }
            }
        }
    }
}
