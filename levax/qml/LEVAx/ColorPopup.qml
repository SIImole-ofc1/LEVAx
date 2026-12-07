pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import LEVAx

// Colours to choose from for a project. The arrow keys move between them,
// Return chooses, Escape closes.
T.Popup {
    id: popup

    property string projectId
    property string current       // the project's colour now
    property int highlighted: 0   // the swatch under the pointer or the arrow keys
    signal chosen(string projectId, string colorName)

    readonly property list<string> colorNames:
        ["blue", "green", "orange", "pink", "purple", "teal", "yellow", "gray"]

    // From the app, not from mirrored: a popup only takes on the window's
    // mirroring once it is open, which is too late for openFor
    readonly property bool rightToLeft: Application.layoutDirection === Qt.RightToLeft

    // Opens for a project with the colour current, with its top-left corner
    // at (x, y) in the window (its top-right corner in right-to-left
    // languages)
    function openFor(x, y, projectId, current) {
        popup.x = Math.round(rightToLeft ? x - width : x)
        popup.y = Math.round(y)
        popup.projectId = projectId
        popup.current = current
        highlighted = Math.max(0, colorNames.indexOf(current))
        open()
    }

    function choose(index) {
        if (index < 0 || index >= colorNames.length)
            return
        close()
        chosen(projectId, colorNames[index])
    }

    function move(step) {
        const count = colorNames.length
        highlighted = (highlighted + (rightToLeft ? -step : step) + count) % count
    }

    parent: T.Overlay.overlay
    padding: 10
    margins: 8
    focus: true
    implicitWidth: row.implicitWidth + leftPadding + rightPadding
    implicitHeight: row.implicitHeight + topPadding + bottomPadding
    transformOrigin: rightToLeft ? Item.TopRight : Item.TopLeft

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.quick }
        NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: Theme.quick; easing.type: Easing.OutCubic }
    }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 80 } }

    background: PopupBackground { }

    contentItem: Row {
        id: row
        spacing: 6
        focus: true

        Keys.onLeftPressed: popup.move(-1)
        Keys.onRightPressed: popup.move(1)
        Keys.onReturnPressed: popup.choose(popup.highlighted)
        Keys.onEnterPressed: popup.choose(popup.highlighted)
        Keys.onSpacePressed: popup.choose(popup.highlighted)

        Repeater {
            model: popup.colorNames

            delegate: Rectangle {
                id: swatch

                required property int index
                required property string modelData
                readonly property bool isCurrent: popup.current === modelData

                objectName: "color-" + modelData
                width: 28
                height: 28
                radius: 14
                color: Theme.projectColor(modelData)
                border.width: popup.highlighted === index ? 2 : 0
                border.color: Theme.textPrimary
                scale: area.containsMouse ? 1.12 : 1

                Behavior on scale { NumberAnimation { duration: Theme.quick } }

                Accessible.role: Accessible.RadioButton
                Accessible.name: qsTrId("color-" + modelData)
                Accessible.checkable: true
                Accessible.checked: isCurrent
                Accessible.onPressAction: popup.choose(index)

                Icon {
                    anchors.centerIn: parent
                    visible: swatch.isCurrent
                    path: Icons.check
                    size: 16
                    color: Theme.luminance(swatch.color) > 0.4 ? "#000000" : "#ffffff"
                }

                // Keeps the click, so nothing under the popup gets it too
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: popup.highlighted = swatch.index
                    onClicked: popup.choose(swatch.index)
                }
            }
        }
    }
}
