import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import LEVAx

// Asks for a name, such as a chat's new name. Return confirms, Escape
// cancels.
UiDialog {
    id: dialog

    property string heading
    property string label         // what to type, shown in the empty box
    property string confirmText
    property var acceptAction: null  // function called with the text

    function ask(heading, label, text, confirmText, action) {
        dialog.heading = heading
        dialog.label = label
        dialog.confirmText = confirmText
        field.text = text
        acceptAction = action
        open()
    }

    function accept() {
        const text = field.text.trim()
        if (text === "")
            return
        const action = acceptAction
        close()
        if (action)
            action(text)
    }

    width: Math.min(420, parent.width - 48)
    closePolicy: T.Popup.CloseOnEscape

    onOpened: {
        field.forceActiveFocus()
        field.selectAll()
    }

    contentItem: ColumnLayout {
        spacing: 0

        UiText {
            Layout.fillWidth: true
            text: dialog.heading
            font.pixelSize: 18
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
        }
        UiTextField {
            id: field
            objectName: "dialogField"
            Layout.fillWidth: true
            Layout.topMargin: 16
            placeholderText: dialog.label
            onAccepted: dialog.accept()
        }
        RowLayout {
            Layout.alignment: Qt.AlignRight
            Layout.topMargin: 24
            spacing: 8

            UiButton {
                objectName: "dialogCancel"
                text: qsTrId("cancel")
                onClicked: dialog.close()
            }
            UiButton {
                objectName: "dialogConfirm"
                text: dialog.confirmText
                accent: true
                enabled: field.text.trim() !== ""
                onClicked: dialog.accept()
            }
        }
    }
}
