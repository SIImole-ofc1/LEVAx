import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import LEVAx

// A question to answer before going on, such as "Delete chat?". Cancel
// starts with keyboard focus; Escape also cancels.
UiDialog {
    id: dialog

    property string heading
    property string message
    property string confirmText
    property bool destructive: true
    property var confirmAction: null  // function called on confirming

    function ask(heading, message, confirmText, action) {
        dialog.heading = heading
        dialog.message = message
        dialog.confirmText = confirmText
        confirmAction = action
        open()
    }

    function confirm() {
        const action = confirmAction
        close()
        if (action)
            action()
    }

    width: Math.min(400, parent.width - 48)
    closePolicy: T.Popup.CloseOnEscape

    onOpened: cancelButton.forceActiveFocus()

    contentItem: ColumnLayout {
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
                text: qsTrId("cancel")
                onClicked: dialog.close()
            }
            UiButton {
                objectName: "confirmButton"
                text: dialog.confirmText
                danger: dialog.destructive
                accent: !dialog.destructive
                onClicked: dialog.confirm()
            }
        }
    }
}
