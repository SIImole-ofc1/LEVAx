import QtQuick
import QtQuick.Templates as T
import LEVAx

// A thin scroll bar that shows while scrolling or under the pointer, and
// stays hidden when everything fits.
T.ScrollBar {
    id: control

    implicitWidth: 10
    implicitHeight: 10
    padding: 3
    minimumSize: 0.1
    visible: policy !== T.ScrollBar.AlwaysOff && size < 1

    contentItem: Rectangle {
        radius: 2
        color: Theme.highContrast ? Theme.textPrimary : Theme.textSecondary
        opacity: control.active || control.hovered ? (Theme.highContrast ? 1 : 0.6) : 0

        Behavior on opacity { NumberAnimation { duration: 150 } }
    }
}
