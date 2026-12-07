import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import LEVAx

// Delete LEVAx?: moves the app to the Trash and quits; with the box ticked,
// the user's chats and settings go too. Cancel starts with keyboard focus.
UiDialog {
    id: dialog

    required property var uninstaller  // uninstall.Uninstaller

    width: Math.min(440, parent.width - 48)
    closePolicy: T.Popup.CloseOnEscape

    onAboutToShow: {
        deleteData.checked = false
        uninstaller.reset()
    }
    onOpened: cancelButton.forceActiveFocus()

    contentItem: ColumnLayout {
        spacing: 0

        UiText {
            Layout.fillWidth: true
            text: qsTrId("delete-levax-question")
            font.pixelSize: 18
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
        }
        UiText {
            Layout.fillWidth: true
            Layout.topMargin: 8
            text: qsTrId("delete-levax-message")
            color: Theme.textSecondary
            wrapMode: Text.Wrap
            lineHeight: 1.2
        }
        UiCheckBox {
            id: deleteData
            objectName: "deleteDataCheck"
            Layout.fillWidth: true
            Layout.topMargin: 16
            text: qsTrId("delete-data-too")
        }
        UiText {
            objectName: "deleteAppError"
            Layout.fillWidth: true
            Layout.topMargin: 12
            visible: dialog.uninstaller.failed !== ""
            text: qsTrId("delete-levax-failed").arg(dialog.uninstaller.failed)
            color: Theme.danger
            wrapMode: Text.Wrap
        }
        RowLayout {
            Layout.alignment: Qt.AlignRight
            Layout.topMargin: 24
            spacing: 8

            UiButton {
                id: cancelButton
                objectName: "deleteAppCancel"
                text: qsTrId("cancel")
                onClicked: dialog.close()
            }
            UiButton {
                objectName: "deleteAppConfirm"
                text: qsTrId("delete-levax")
                danger: true
                onClicked: dialog.uninstaller.deleteApp(deleteData.checked)
            }
        }
    }
}
