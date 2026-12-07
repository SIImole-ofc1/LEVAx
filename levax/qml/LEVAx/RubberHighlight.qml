import QtQuick
import LEVAx

// The background of the selected button in a row or column of buttons, which
// moves like rubber when the selection changes (after React Bits'
// RubberSegment). It stretches over the old button and the new one, lets go
// of the old one, and that edge lands a little past the new button's edge
// before it settles. The buttons don't draw their own selection.
//
// Put it over the buttons' container, under the buttons, and say where the
// button in `current` is along the row or column, in this item: targetStart
// and targetLength. Copies of the buttons' contents put inside it show only
// within the moving background, so their text can take its colours.
Item {
    id: rubber

    property Item selected: null      // the selected button; null for none
    property bool horizontal: false   // a row of buttons, not a column
    // Where `current` is along the row or column, in this item: bindings
    // that use `current`
    property real targetStart: 0
    property real targetLength: 0
    property color color: Theme.itemSelected
    property real radius: 6
    property bool marker: false       // the accent bar of a Fluent list's selected entry
    // In high contrast the buttons' text changes colour at once, so the
    // background moves at once too
    property bool animated: !Theme.highContrast
    property real stretch: 1          // how far it stretches over both buttons; 0: a plain slide
    property real squash: 3           // how far, in pixels, the far edge lands past the new button's edge
    property real speed: 1            // 0.25: slow motion
    default property alias copies: inside.data

    // The button the background is on (or was on, while it fades away)
    readonly property Item current: shown
    property Item shown: null
    // The background's edges along the row or column
    property real edgeStart: 0
    property real edgeEnd: 0
    property bool moving: false       // animated; otherwise the edges follow the button

    function ms(seconds) {
        return Math.round(seconds * 1000 / Math.max(0.05, speed))
    }

    function move() {
        travel.stop()
        const wasShown = thumb.opacity > 0.01 && shown !== null
        const fromStart = edgeStart
        const fromEnd = edgeEnd
        moving = true  // the edges stay where they are, until told otherwise
        if (selected === null)
            return     // it fades away where it is
        shown = selected
        const toStart = targetStart
        const toEnd = targetStart + targetLength
        if (!wasShown || !animated || !visible
                || (Math.abs(fromStart - toStart) < 0.5 && Math.abs(fromEnd - toEnd) < 0.5)) {
            edgeStart = toStart
            edgeEnd = toEnd
            moving = false
            return
        }
        // First it stretches over both buttons...
        startStretch.to = toStart + (Math.min(fromStart, toStart) - toStart) * stretch
        endStretch.to = toEnd + (Math.max(fromEnd, toEnd) - toEnd) * stretch
        // ...then the edge in front lands on the new button, and the one
        // behind a little past the new button's edge, before it settles
        const towardsEnd = toStart + toEnd > fromStart + fromEnd
        const give = Math.min(squash, targetLength / 4)
        startLand.to = towardsEnd ? toStart + give : toStart
        endLand.to = towardsEnd ? toEnd : toEnd - give
        startSettle.to = toStart
        endSettle.to = toEnd
        startStretch.duration = endStretch.duration = ms(0.15)
        startLand.duration = endLand.duration = ms(0.3)
        startSettle.duration = endSettle.duration = ms(0.16)
        travel.start()
    }

    onSelectedChanged: move()
    Component.onCompleted: move()

    // Not moving: the edges follow the button, as the list scrolls or grows
    Binding {
        target: rubber
        property: "edgeStart"
        value: rubber.targetStart
        when: !rubber.moving && rubber.shown !== null
        restoreMode: Binding.RestoreNone
    }
    Binding {
        target: rubber
        property: "edgeEnd"
        value: rubber.targetStart + rubber.targetLength
        when: !rubber.moving && rubber.shown !== null
        restoreMode: Binding.RestoreNone
    }

    ParallelAnimation {
        id: travel
        SequentialAnimation {
            NumberAnimation { id: startStretch; target: rubber; property: "edgeStart"; easing.type: Easing.OutQuint }
            NumberAnimation { id: startLand; target: rubber; property: "edgeStart"; easing.type: Easing.OutCubic }
            NumberAnimation { id: startSettle; target: rubber; property: "edgeStart"; easing.type: Easing.OutCubic }
        }
        SequentialAnimation {
            NumberAnimation { id: endStretch; target: rubber; property: "edgeEnd"; easing.type: Easing.OutQuint }
            NumberAnimation { id: endLand; target: rubber; property: "edgeEnd"; easing.type: Easing.OutCubic }
            NumberAnimation { id: endSettle; target: rubber; property: "edgeEnd"; easing.type: Easing.OutCubic }
        }
        onFinished: rubber.moving = false
    }

    Rectangle {
        id: thumb
        objectName: "rubberThumb"
        x: rubber.horizontal ? rubber.edgeStart : 0
        y: rubber.horizontal ? 0 : rubber.edgeStart
        width: rubber.horizontal ? Math.max(0, rubber.edgeEnd - rubber.edgeStart) : rubber.width
        height: rubber.horizontal ? rubber.height : Math.max(0, rubber.edgeEnd - rubber.edgeStart)
        radius: rubber.radius
        color: rubber.color
        opacity: rubber.selected !== null ? 1 : 0
        visible: opacity > 0
        clip: inside.children.length > 0

        Behavior on opacity { NumberAnimation { duration: Theme.quick } }

        // The copies, laid out like the buttons
        Item {
            id: inside
            x: -thumb.x
            y: -thumb.y
            width: rubber.width
            height: rubber.height
        }

        // Accent bar; it stretches with the background
        Rectangle {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter }
            width: 3
            height: Math.max(0, parent.height - 20)
            radius: 1.5
            color: Theme.accent
            visible: rubber.marker && !Theme.highContrast
        }
    }
}
