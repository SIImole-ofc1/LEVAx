import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import LEVAx

// A question to answer before going on, such as "Delete chat?". Cancel
// starts with keyboard focus; Escape also cancels.
T.Popup {
    id: dialog

    property string heading
    property string message
    property string confirmText: "OK"
    property bool destructive: false
    signal confirmed()

    parent: T.Overlay.overlay
    anchors.centerIn: parent
    width: 400
    implicitHeight: content.implicitHeight + topPadding + bottomPadding
    padding: 24
    modal: true
    dim: true
    focus: true
    closePolicy: T.Popup.CloseOnEscape

    onOpened: cancelButton.forceActiveFocus()

    T.Overlay.modal: Rectangle { color: Theme.dimmer }

    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120 } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 80 } }

    background: Rectangle {
        radius: 8
        color: Theme.popupBackground
        border.color: Theme.popupBorder
    }

    contentItem: ColumnLayout {
        id: content
        spacing: 0

        UiText {
            Layout.fillWidth: true
            text: dialog.heading
            font.pixelSize: 18
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
        }
        UiText {
            Layout.fillWidth: true
            Layout.topMargin: 8
            text: dialog.message
            color: Theme.textSecondary
            wrapMode: Text.Wrap
            lineHeight: 1.2
        }
        RowLayout {
            Layout.alignment: Qt.AlignRight
            Layout.topMargin: 24
            spacing: 8

            UiButton {
                id: cancelButton
                objectName: "cancelButton"
                text: "Cancel"
                onClicked: dialog.close()
            }
            UiButton {
                objectName: "confirmButton"
                text: dialog.confirmText
                danger: dialog.destructive
                onClicked: {
                    dialog.close()
                    dialog.confirmed()
                }
            }
        }
    }
}
