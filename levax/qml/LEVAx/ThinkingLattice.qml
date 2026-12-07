pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import LEVAx

// How a reply is going, after React Bits' LatticeLoader. While LEVAx thinks,
// a wave runs round a lattice of 3 × 3 dots, beside "Thinking" and a
// stopwatch. When the first words come, the lattice turns into a check and
// the words into "Thought for 2.4 s"; if the reply fails first, into a cross
// and "Failed after 2.4 s". A saved reply shows its check without running.
// Only that change animates: a new reply shows "Thinking" at once.
Row {
    id: lattice

    property string status: "working"  // "working", "done" or "error"
    property real seconds: 0            // thinking so far, or in all
    property bool running: true         // false: only shows how it went
    property color color: Theme.textSecondary
    property color doneColor: Theme.success
    property color errorColor: Theme.danger
    property int cellSize: 5
    property int gap: 2
    property int fontSize: 13
    property int step: 90               // milliseconds between neighbouring dots lighting
    property real idleOpacity: 0.15

    readonly property bool working: status === "working"
    // The orbit: when each dot lights, in steps (-1: the hole in the middle)
    readonly property var lightAt: [0, 1, 2, 7, -1, 3, 6, 5, 4]
    readonly property real stepTime: step * 1.2
    readonly property real cycle: Math.round(8 * stepTime)
    readonly property var checkDots: [2, 3, 5, 7]
    readonly property var crossDots: [0, 2, 4, 6, 8]
    // Its parts are centred in the row without its padding
    readonly property real centreOffset: (topPadding - bottomPadding) / 2
    property real clock: 0  // milliseconds since the wave started
    property bool made: false  // from then on, the change to how it went animates
    Component.onCompleted: made = true
    // The easings of the original: CSS's ease, and its ease-out
    readonly property var ease: [0.25, 0.1, 0.25, 1, 1, 1]
    readonly property var easeOut: [0.23, 1, 0.32, 1, 1, 1]

    // A time in seconds, to a tenth: "2.4 s", or "1 min 5.0 s"
    function timeText(value) {
        const tenths = Math.max(0, Math.round(value * 10))  // as a saved reply keeps it
        if (tenths < 600)
            return qsTrId("duration-seconds").arg(Number(tenths / 10).toLocaleString(Qt.locale(), "f", 1))
        return qsTrId("duration-minutes").arg(Math.floor(tenths / 600))
            .arg(Number((tenths % 600) / 10).toLocaleString(Qt.locale(), "f", 1))
    }

    // How bright a dot of the wave is, t milliseconds into its own turn: it
    // brightens in the first 18% of the cycle, stays to 42%, dims by 62%
    function brightness(t) {
        if (t < 0)
            return idleOpacity
        const p = (t % cycle) / cycle
        const ease = x => x < 0.5 ? 8 * x * x * x * x : 1 - Math.pow(-2 * x + 2, 4) / 2
        if (p < 0.18)
            return idleOpacity + (1 - idleOpacity) * ease(p / 0.18)
        if (p < 0.42)
            return 1
        if (p < 0.62)
            return 1 - (1 - idleOpacity) * ease((p - 0.42) / 0.2)
        return idleOpacity
    }

    spacing: Math.round(fontSize * 0.6)

    states: State {
        name: "ended"
        when: !lattice.working
        PropertyChanges { target: wave; opacity: 0 }
        PropertyChanges { target: mark; opacity: 1; scale: 1 }
        PropertyChanges { target: thinkingWord; opacity: 0; blur: 1 }
        PropertyChanges { target: words; opacity: 1; blur: 0 }
    }
    // From thinking to how it went: the wave and the words fade, the words
    // through a slight blur, and the mark comes in growing a little. Back to
    // thinking, for a new reply, has no animation: it happens out of sight.
    transitions: Transition {
        from: ""
        to: "ended"
        enabled: lattice.made
        NumberAnimation {
            targets: [wave, thinkingWord, words]
            properties: "opacity,blur"
            duration: 200
            easing.type: Easing.Bezier
            easing.bezierCurve: lattice.ease
        }
        NumberAnimation {
            target: mark
            property: "opacity"
            duration: 200
            easing.type: Easing.Bezier
            easing.bezierCurve: lattice.ease
        }
        NumberAnimation {
            target: mark
            property: "scale"
            duration: 200
            easing.type: Easing.Bezier
            easing.bezierCurve: lattice.easeOut
        }
    }

    Accessible.role: Accessible.StaticText
    Accessible.name: working ? qsTrId("thinking") : words.text

    NumberAnimation on clock {
        from: 0
        to: 3600000
        duration: 3600000
        loops: Animation.Infinite
        running: lattice.running && lattice.working && lattice.visible
    }

    Item {
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: lattice.centreOffset
        width: 3 * lattice.cellSize + 2 * lattice.gap
        height: width

        // The wave
        Grid {
            id: wave
            objectName: "latticeWave"
            columns: 3
            spacing: lattice.gap
            visible: opacity > 0

            Repeater {
                model: 9
                delegate: Rectangle {
                    required property int index
                    readonly property int turn: lattice.lightAt[index]

                    width: lattice.cellSize
                    height: lattice.cellSize
                    radius: lattice.cellSize / 2
                    color: lattice.color
                    opacity: turn < 0 ? lattice.idleOpacity * 0.47
                           : lattice.running ? lattice.brightness(lattice.clock - turn * lattice.stepTime)
                           : lattice.idleOpacity
                }
            }
        }

        // The check, or the cross
        Grid {
            id: mark
            objectName: "latticeMark"
            columns: 3
            spacing: lattice.gap
            opacity: 0
            scale: 0.9
            visible: opacity > 0

            Repeater {
                model: 9
                delegate: Rectangle {
                    required property int index
                    readonly property bool lit: (lattice.status === "error" ? lattice.crossDots
                                                                           : lattice.checkDots).includes(index)

                    width: lattice.cellSize
                    height: lattice.cellSize
                    radius: lattice.cellSize / 2
                    color: !lit ? lattice.color
                         : lattice.status === "error" ? lattice.errorColor : lattice.doneColor
                    opacity: lit ? 1 : lattice.idleOpacity

                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    Behavior on color { ColorAnimation { duration: 200 } }
                }
            }
        }
    }

    // "Thinking", which gives way to how it went
    Item {
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: lattice.centreOffset
        width: lattice.working ? thinkingWord.implicitWidth : words.implicitWidth
        height: Math.max(thinkingWord.implicitHeight, words.implicitHeight)

        UiText {
            id: thinkingWord
            property real blur: 0  // 1: blurred 2 pixels, on its way out
            anchors.verticalCenter: parent.verticalCenter
            text: qsTrId("thinking")
            color: lattice.color
            font.pixelSize: lattice.fontSize
            font.weight: Font.Medium
            visible: opacity > 0
            layer.enabled: blur > 0 && visible
            layer.effect: MultiEffect { blurEnabled: true; blurMax: 2; blur: thinkingWord.blur }
        }
        UiText {
            id: words
            objectName: "latticeWords"
            property real blur: 1
            anchors.verticalCenter: parent.verticalCenter
            text: lattice.status === "error" ? qsTrId("failed-after").arg(lattice.timeText(lattice.seconds))
                                             : qsTrId("thought-for").arg(lattice.timeText(lattice.seconds))
            color: lattice.color
            font.pixelSize: lattice.fontSize
            font.weight: Font.Medium
            opacity: 0
            visible: opacity > 0
            layer.enabled: blur > 0 && visible
            layer.effect: MultiEffect { blurEnabled: true; blurMax: 2; blur: words.blur }
        }
    }

    // The stopwatch
    UiText {
        objectName: "latticeTimer"
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: lattice.centreOffset
        visible: lattice.working
        text: lattice.timeText(lattice.seconds)
        color: lattice.color
        opacity: 0.6
        font.pixelSize: lattice.fontSize - 1
        font.features: { "tnum": 1 }  // digits of one width, so it doesn't jitter
    }
}
