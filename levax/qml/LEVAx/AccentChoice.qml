pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import LEVAx

// The accent colour: Automatic (a ring of colours) or one of Theme's
// accents, each shown as it looks in the theme now. The left and right
// arrow keys move the choice.
Rectangle {
    id: control

    readonly property list<string> choices: ["auto", ...Theme.accentNames]
    readonly property int currentIndex: Math.max(0, choices.indexOf(Theme.accentChoice))

    function label(choice) {
        return choice === "auto" ? qsTrId("accent-automatic") : qsTrId("color-" + choice)
    }

    function choose(index) {
        if (enabled && index >= 0 && index < choices.length && index !== currentIndex)
            Theme.setAccentChoice(choices[index])
    }

    implicitWidth: row.implicitWidth + 2 * row.anchors.margins
    implicitHeight: row.implicitHeight + 2 * row.anchors.margins
    radius: height / 2
    color: "transparent"
    border.width: activeFocus ? 2 : 0  // keyboard focus ring
    border.color: Theme.focusRing
    activeFocusOnTab: enabled
    opacity: enabled ? 1 : 0.4

    Accessible.role: Accessible.Grouping
    Keys.onLeftPressed: choose(currentIndex + (row.effectiveLayoutDirection === Qt.RightToLeft ? 1 : -1))
    Keys.onRightPressed: choose(currentIndex + (row.effectiveLayoutDirection === Qt.RightToLeft ? -1 : 1))

    Row {
        id: row
        anchors { fill: parent; margins: 3 }
        spacing: 4

        Repeater {
            model: control.choices

            delegate: Item {
                id: swatch

                required property int index
                required property string modelData
                readonly property bool chosen: index === control.currentIndex
                readonly property bool automatic: modelData === "auto"

                objectName: "accentChoice-" + modelData
                width: 32
                height: 32

                Accessible.role: Accessible.RadioButton
                Accessible.name: control.label(modelData)
                Accessible.checkable: true
                Accessible.checked: chosen
                Accessible.onPressAction: control.choose(index)

                // Round the chosen one
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "transparent"
                    border.width: swatch.chosen ? 2 : area.containsMouse ? 1 : 0
                    border.color: swatch.chosen ? Theme.textPrimary : Theme.controlBorder
                }

                Item {
                    id: dot
                    anchors.centerIn: parent
                    width: 24
                    height: 24
                    scale: area.pressed ? 0.88 : area.containsMouse ? 1.08 : 1

                    Behavior on scale { NumberAnimation { duration: Theme.press; easing.type: Easing.OutCubic } }

                    Rectangle {
                        visible: !swatch.automatic
                        anchors.fill: parent
                        radius: width / 2
                        color: Theme.accentColor(swatch.modelData, Theme.dark)
                    }

                    // Automatic: a ring of colours round the accent the theme
                    // would choose
                    Shape {
                        visible: swatch.automatic
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer

                        ShapePath {
                            strokeColor: "transparent"
                            fillGradient: ConicalGradient {
                                centerX: 12
                                centerY: 12
                                angle: 90
                                GradientStop { position: 0; color: "#ff5c5c" }
                                GradientStop { position: 0.17; color: "#ffd34d" }
                                GradientStop { position: 0.33; color: "#6ccb5f" }
                                GradientStop { position: 0.5; color: "#4fd1c5" }
                                GradientStop { position: 0.67; color: "#60a5ff" }
                                GradientStop { position: 0.83; color: "#c9adff" }
                                GradientStop { position: 1; color: "#ff5c5c" }
                            }
                            PathAngleArc { centerX: 12; centerY: 12; radiusX: 12; radiusY: 12; sweepAngle: 360 }
                        }
                    }
                    Rectangle {
                        visible: swatch.automatic
                        anchors.centerIn: parent
                        width: 14
                        height: 14
                        radius: 7
                        color: Theme.automaticAccent(Theme.scheme)
                        border.width: 2
                        border.color: Theme.cardBackground
                    }

                    Icon {
                        anchors.centerIn: parent
                        visible: swatch.chosen && !swatch.automatic
                        path: Icons.check
                        size: 14
                        color: Theme.luminance(Theme.accentColor(swatch.modelData, Theme.dark)) > 0.4
                               ? "#000000" : "#ffffff"
                    }
                }

                // A MouseArea keeps the click, so in a dialog nothing under
                // it gets the click too
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: control.choose(swatch.index)
                }

                Loader {
                    active: area.containsMouse
                    sourceComponent: UiToolTip {
                        parent: swatch
                        text: control.label(swatch.modelData)
                        visible: true
                    }
                }
            }
        }
    }
}
