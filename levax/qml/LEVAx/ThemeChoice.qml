pragma ComponentBehavior: Bound
import QtQuick
import LEVAx

// The app theme, as a grid of small pictures of LEVAx in each theme. System
// shows light and dark side by side; Blur and Liquid glass show a desktop
// through the window. The arrow keys move the choice.
Item {
    id: choice

    // "system", then the themes in Theme's order
    readonly property list<string> modes: ["system", ...Theme.modeNames]
    readonly property int currentIndex: modes.indexOf(Theme.mode)
    readonly property int spacing: 10
    // As many as fit, up to five a row, but fewer if that evens the rows
    readonly property int columns: {
        const fit = Math.max(2, Math.min(5, Math.floor((width + spacing) / (92 + spacing))))
        for (let count = fit; count > 2; --count) {
            const last = modes.length % count
            if (last === 0 || last >= count - 1)
                return count
        }
        return 2
    }
    readonly property real tileWidth: Math.floor((width - (columns - 1) * spacing) / columns)

    function label(mode) {
        switch (mode) {
        case "system": return qsTrId("theme-system")
        case "light": return qsTrId("theme-light")
        case "paper": return qsTrId("theme-paper")
        case "mist": return qsTrId("theme-mist")
        case "dark": return qsTrId("theme-dark")
        case "midnight": return qsTrId("theme-midnight")
        case "black": return qsTrId("theme-black")
        case "forest": return qsTrId("theme-forest")
        case "plum": return qsTrId("theme-plum")
        case "blur": return qsTrId("theme-blur")
        case "glass": return qsTrId("theme-glass")
        case "contrast": return qsTrId("theme-high-contrast")
        }
        return mode
    }

    function choose(index) {
        if (index >= 0 && index < modes.length && index !== currentIndex)
            Theme.setMode(modes[index])
    }

    // In right-to-left languages the grid runs from the right, so left and
    // right swap
    function step(by) {
        choose(Math.max(0, currentIndex) + (grid.effectiveLayoutDirection === Qt.RightToLeft ? -by : by))
    }

    implicitHeight: grid.implicitHeight
    activeFocusOnTab: true

    Accessible.role: Accessible.Grouping
    Keys.onLeftPressed: step(-1)
    Keys.onRightPressed: step(1)
    Keys.onUpPressed: choose(currentIndex - columns)
    Keys.onDownPressed: choose(currentIndex + columns)

    // A small picture of the app: the sidebar with the open item, a message,
    // the reply's lines and the message box with its send button. In the
    // see-through themes, over a made-up desktop.
    component Preview: Rectangle {
        id: preview

        required property string scheme  // one of Theme.schemes' names
        readonly property var colours: Theme.schemes[scheme]
        readonly property color accentColour: Theme.accentFor(scheme)
        readonly property bool contrast: scheme === "contrast"
        readonly property string see: colours.see ?? ""  // "blur", "glass" or ""
        readonly property real sidebarWidth: Math.round(width * 0.3)
        readonly property real mainX: sidebarWidth + 7
        readonly property real mainWidth: width - mainX - 7

        radius: 6
        color: see !== "" ? "transparent" : colours.window
        border.width: 1
        border.color: colours.layerBorder

        // The desktop: a soft wallpaper, with a window behind for glass to
        // bend
        Rectangle {
            visible: preview.see !== ""
            anchors.fill: parent
            radius: preview.radius
            gradient: Gradient {
                GradientStop { position: 0; color: preview.colours.dark ? "#1f3f78" : "#7fb2ff" }
                GradientStop { position: 0.55; color: preview.colours.dark ? "#3c2a66" : "#b99cf2" }
                GradientStop { position: 1; color: preview.colours.dark ? "#6b2f4f" : "#ffb38a" }
            }

            Rectangle {
                x: parent.width * 0.55
                y: parent.height * 0.3
                width: parent.width * 0.32
                height: width
                radius: width / 2
                color: preview.colours.dark ? "#d9733a" : "#ffd36b"
                opacity: preview.see === "blur" ? 0.45 : 0.8
            }
            Rectangle {
                x: parent.width * 0.12
                y: parent.height * 0.5
                width: parent.width * 0.3
                height: parent.height * 0.3
                radius: 3
                color: preview.colours.dark ? "#2c8f8a" : "#5ed6c8"
                opacity: preview.see === "blur" ? 0.4 : 0.75
            }
        }
        // The page, tinted glass over the desktop
        Rectangle {
            visible: preview.see !== ""
            x: preview.see === "glass" ? preview.sidebarWidth + 1 : preview.sidebarWidth
            y: preview.see === "glass" ? 3 : 0
            width: parent.width - x - (preview.see === "glass" ? 3 : 0)
            height: parent.height - 2 * y
            radius: preview.see === "glass" ? 5 : 0
            topRightRadius: preview.radius
            bottomRightRadius: preview.radius
            color: preview.colours.layer
            border.width: 1
            border.color: preview.colours.layerBorder
        }

        // The sidebar, with square corners where it meets the page
        Rectangle {
            visible: preview.see === ""
            width: preview.sidebarWidth
            height: parent.height
            radius: preview.radius
            color: preview.colours.layer
            border.width: 1
            border.color: preview.colours.layerBorder
        }
        Rectangle {
            visible: preview.see === ""
            x: preview.sidebarWidth / 2
            y: 1
            width: preview.sidebarWidth / 2
            height: parent.height - 2
            color: preview.colours.layer
        }
        Rectangle {
            visible: preview.see === ""
            x: preview.sidebarWidth - 1
            width: 1
            height: parent.height
            color: preview.colours.layerBorder
        }
        // The open item, and the others
        Rectangle {
            x: 4
            y: 7
            width: preview.sidebarWidth - 8
            height: 9
            radius: 3
            color: preview.contrast ? preview.accentColour
                 : Qt.alpha(preview.colours.text, preview.colours.dark ? 0.1 : 0.07)
        }
        Repeater {
            model: 3

            Rectangle {
                required property int index
                x: 7
                y: 10 + index * 10
                width: (preview.sidebarWidth - 14) * (index === 0 ? 0.8 : index === 1 ? 0.6 : 0.7)
                height: 3
                radius: 1.5
                color: index === 0 && preview.contrast ? "#000000"
                     : preview.colours.secondary
                opacity: index === 0 ? 0.9 : 0.5
            }
        }

        // The message, on the right
        Rectangle {
            x: preview.mainX + preview.mainWidth * 0.45
            y: 7
            width: preview.mainWidth * 0.55
            height: 10
            radius: 5
            color: preview.colours.bubble
            border.width: preview.contrast ? 1 : 0
            border.color: preview.colours.text
        }
        // The reply
        Repeater {
            model: 2

            Rectangle {
                required property int index
                x: preview.mainX
                y: 23 + index * 7
                width: preview.mainWidth * (index === 0 ? 0.9 : 0.6)
                height: 3
                radius: 1.5
                color: preview.colours.text
                opacity: 0.55
            }
        }
        // The message box
        Rectangle {
            x: preview.mainX
            y: preview.height - height - 6
            width: preview.mainWidth
            height: 12
            radius: 6
            color: preview.colours.control
            border.width: 1
            border.color: preview.colours.controlBorder

            Rectangle {
                anchors { right: parent.right; rightMargin: 2; verticalCenter: parent.verticalCenter }
                width: 8
                height: 8
                radius: 4
                color: preview.accentColour
            }
        }
    }

    Grid {
        id: grid
        columns: choice.columns
        spacing: choice.spacing

        Repeater {
            id: tiles
            model: choice.modes

            delegate: Item {
                id: tile

                required property int index
                required property string modelData
                readonly property bool chosen: index === choice.currentIndex
                readonly property string shown: modelData === "system" ? "light" : Theme.schemeFor(modelData)

                objectName: "themeChoice-" + modelData
                width: choice.tileWidth
                height: frame.height + 6 + name.implicitHeight

                Accessible.role: Accessible.RadioButton
                Accessible.name: choice.label(modelData)
                Accessible.checkable: true
                Accessible.checked: chosen
                Accessible.onPressAction: choice.choose(index)

                // Round the picture: the accent when chosen, the focus ring
                // when chosen with the keyboard
                Rectangle {
                    id: frame
                    width: parent.width
                    height: Math.round(width * 0.64)
                    radius: 9
                    color: "transparent"
                    border.width: tile.chosen || area.containsMouse ? 2 : 0
                    border.color: tile.chosen ? (choice.activeFocus ? Theme.focusRing : Theme.accent)
                                : Theme.controlBorder
                    scale: area.pressed ? 0.96 : 1

                    Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Easing.OutCubic } }

                    Preview {
                        id: picture
                        anchors { fill: parent; margins: 4 }
                        scheme: tile.shown
                    }
                    // System: dark on the right half
                    Item {
                        visible: tile.modelData === "system"
                        x: picture.x + picture.width / 2
                        y: picture.y
                        width: picture.width / 2
                        height: picture.height
                        clip: true

                        Preview {
                            x: -parent.x + picture.x
                            width: picture.width
                            height: picture.height
                            scheme: "dark"
                        }
                    }

                    // The check, at the top corner
                    Rectangle {
                        visible: tile.chosen
                        anchors { top: parent.top; right: parent.right; margins: -4 }
                        width: 18
                        height: 18
                        radius: 9
                        color: Theme.accent
                        border.width: 2
                        border.color: Theme.cardBackground

                        Icon {
                            anchors.centerIn: parent
                            path: Icons.check
                            size: 12
                            color: Theme.accentText
                        }
                    }
                }

                UiText {
                    id: name
                    anchors.top: frame.bottom
                    anchors.topMargin: 6
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: choice.label(tile.modelData)
                    color: tile.chosen ? Theme.textPrimary : Theme.textSecondary
                    font.pixelSize: 12
                    font.weight: tile.chosen ? Font.DemiBold : Font.Normal
                    elide: Text.ElideRight
                }

                // A MouseArea keeps the click, so in a dialog nothing under
                // it gets the click too
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: choice.choose(tile.index)
                }
            }
        }
    }
}
