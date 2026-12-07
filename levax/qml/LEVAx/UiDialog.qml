import QtQuick
import QtQuick.Templates as T
import LEVAx

// A box over the window, such as Settings, with the window dimmed behind
// it. It grows into place as it opens and shrinks a little as it fades
// away. Escape closes it.
T.Popup {
    id: dialog

    parent: T.Overlay.overlay
    x: Math.round((parent.width - width) / 2)
    y: Math.round((parent.height - height) / 2)
    implicitWidth: Math.max(implicitBackgroundWidth + leftInset + rightInset,
                            implicitContentWidth + leftPadding + rightPadding)
    implicitHeight: Math.max(implicitBackgroundHeight + topInset + bottomInset,
                             implicitContentHeight + topPadding + bottomPadding)
    padding: 24
    modal: true
    dim: true
    focus: true

    // Qt sets the dimmer's opacity to 1 on opening and 0 on closing; the
    // Behavior turns that into a fade
    T.Overlay.modal: Rectangle {
        color: Theme.dimmer
        Behavior on opacity { NumberAnimation { duration: Theme.moderate } }
    }

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.quick }
        NumberAnimation {
            property: "scale"
            from: 0.92
            to: 1
            duration: Theme.moderate
            easing.type: Easing.OutBack
            easing.overshoot: 1.2
        }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Theme.quick }
        NumberAnimation { property: "scale"; from: 1; to: 0.96; duration: Theme.quick }
    }

    background: PopupBackground { radius: 10 }
}
