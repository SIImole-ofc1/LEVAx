import QtQuick
import QtQuick.Templates as T
import LEVAx

// A short label that appears under a control after a moment, such as an
// icon button's name and keyboard shortcut.
T.ToolTip {
    id: tip

    x: parent ? Math.round((parent.width - width) / 2) : 0
    y: parent ? parent.height + 6 : 0
    implicitWidth: implicitContentWidth + leftPadding + rightPadding
    implicitHeight: implicitContentHeight + topPadding + bottomPadding
    delay: 600
    margins: 6
    topPadding: 5
    bottomPadding: 5
    leftPadding: 8
    rightPadding: 8
    closePolicy: T.Popup.CloseOnEscape | T.Popup.CloseOnPressOutsideParent
                 | T.Popup.CloseOnReleaseOutsideParent

    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.quick } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Theme.quick } }

    contentItem: UiText {
        text: tip.text
        font.pixelSize: 12
    }

    background: Rectangle {
        radius: 4
        color: Theme.popupBackground
        border.color: Theme.popupBorder
    }
}
