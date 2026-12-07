import QtQuick
import LEVAx

// One entry in the sidebar, styled like a Fluent NavigationView item. An
// action, such as New chat, can show its icon on an accent-coloured circle.
// Pressed, it sinks in a little. Where a RubberHighlight draws the
// selection, drawSelection is false.
Item {
    id: item

    property string text
    property string iconPath
    property string hint  // a keyboard shortcut, shown under the pointer
    property bool selected: false
    property bool accentIcon: false
    property bool drawSelection: true  // false: a RubberHighlight draws it
    signal clicked()

    readonly property color contentColor: selected ? Theme.selectedText : Theme.textPrimary

    implicitHeight: 36
    activeFocusOnTab: true
    // Pressed, it sinks in a little (a transform: lists animate scale)
    property real pressScale: area.pressed && !selected ? 0.97 : 1
    transform: Scale {
        origin.x: item.width / 2
        origin.y: item.height / 2
        xScale: item.pressScale
        yScale: item.pressScale
    }

    Behavior on pressScale { NumberAnimation { duration: Theme.press; easing.type: Easing.OutCubic } }

    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.description: hint
    Accessible.onPressAction: item.clicked()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            item.clicked()
            event.accepted = true
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 6
        color: area.pressed ? Theme.itemPressed
             : item.selected ? (item.drawSelection ? Theme.itemSelected : Qt.alpha(Theme.itemHover, 0))
             : hover.hovered ? Theme.itemHover
             : Qt.alpha(Theme.itemHover, 0)  // fades in from clear, not from black
        Behavior on color { ColorAnimation { duration: Theme.quick } }
        // Keyboard focus ring; in high contrast, also an outline under the pointer
        border.width: item.activeFocus ? 2 : hover.hovered && !item.selected ? 1 : 0
        border.color: item.activeFocus ? Theme.focusRing : Theme.hoverBorder
    }

    // Accent marker on the selected entry (high contrast fills it instead)
    Rectangle {
        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
        width: 3
        height: 16
        radius: 1.5
        color: Theme.accent
        visible: item.selected && item.drawSelection && !Theme.highContrast
    }

    Rectangle {
        id: iconCircle
        anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
        width: 20
        height: 20
        radius: 10
        color: item.accentIcon ? Theme.accent : "transparent"
        scale: area.pressed ? 0.9 : 1

        Behavior on scale { NumberAnimation { duration: Theme.quick } }

        Icon {
            anchors.centerIn: parent
            path: item.iconPath
            size: item.accentIcon ? 14 : 16
            color: item.accentIcon ? Theme.accentText : item.contentColor
        }
    }

    UiText {
        anchors {
            left: iconCircle.right
            leftMargin: 10
            right: hintText.visible ? hintText.left : parent.right
            rightMargin: hintText.visible ? 8 : 12
            verticalCenter: parent.verticalCenter
        }
        text: item.text
        color: item.contentColor
        font.weight: item.accentIcon ? Font.DemiBold : Font.Normal
        elide: Text.ElideRight
    }

    UiText {
        id: hintText
        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
        text: item.hint
        color: item.selected ? Theme.selectedText : Theme.textSecondary
        font.pixelSize: 12
        visible: item.hint !== "" && hover.hovered
    }

    HoverHandler { id: hover }
    // A MouseArea, not a TapHandler: it keeps the click, so in a dialog the
    // item under it doesn't get the click too, and under a popup it gets
    // no click meant for the popup
    MouseArea {
        id: area
        anchors.fill: parent
        onClicked: item.clicked()
    }
}
