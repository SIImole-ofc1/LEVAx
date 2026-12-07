import QtQuick
import QtQuick.Templates as T
import LEVAx

// A check box with its label after it. Space toggles it.
T.CheckBox {
    id: control

    implicitWidth: Math.max(implicitBackgroundWidth + leftInset + rightInset,
                            implicitContentWidth + leftPadding + rightPadding)
    implicitHeight: Math.max(implicitContentHeight + topPadding + bottomPadding,
                             implicitIndicatorHeight + topPadding + bottomPadding)
    padding: 2
    spacing: 10
    font.family: Theme.fontFamily
    font.pixelSize: 13

    indicator: Rectangle {
        x: control.mirrored ? control.width - width - control.rightPadding : control.leftPadding
        y: control.topPadding + Math.round((control.availableHeight - height) / 2)
        implicitWidth: 18
        implicitHeight: 18
        radius: 4
        color: control.checked ? Theme.accent : Theme.controlBackground
        border.width: control.visualFocus ? 2 : 1
        border.color: control.visualFocus ? Theme.focusRing
                    : control.checked ? Theme.accent
                    : control.hovered ? Theme.textSecondary
                    : Theme.controlBorder

        Icon {
            anchors.centerIn: parent
            visible: control.checked
            path: Icons.check
            size: 14
            color: Theme.accentText
        }
    }

    contentItem: UiText {
        leftPadding: control.mirrored ? 0 : control.indicator.width + control.spacing
        rightPadding: control.mirrored ? control.indicator.width + control.spacing : 0
        verticalAlignment: Text.AlignVCenter
        text: control.text
        font: control.font
        wrapMode: Text.Wrap
    }
}
