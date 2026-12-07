pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import LEVAx

// Check for Updates: what the check found, and the new version being
// downloaded and installed. Follows updater.state; opens by itself when a
// new version turns up, when one has been installed, and when installing
// one failed.
UiDialog {
    id: dialog

    required property var updater  // updates.Updater
    required property url logoSource

    readonly property string phase: updater.state
    readonly property bool installFailed: phase === "failed" && updater.failure !== "check"

    readonly property string heading: {
        switch (phase) {
        case "upToDate": return qsTrId("up-to-date")
        case "available": return qsTrId("update-available-title")
        case "downloading": return qsTrId("downloading-update").arg(updater.latestVersion)
        case "installing": return qsTrId("installing-update").arg(updater.latestVersion)
        case "failed": return installFailed ? qsTrId("update-install-failed") : qsTrId("update-check-failed")
        case "updated": return qsTrId("updated-title")
        default: return qsTrId("checking-for-updates")
        }
    }
    readonly property string message: {
        switch (phase) {
        case "upToDate": return qsTrId("up-to-date-message").arg(updater.currentVersion)
        case "available": return qsTrId("update-available-message").arg(updater.latestVersion).arg(updater.currentVersion)
        case "installing": return qsTrId("installing-update-message")
        case "failed": return installFailed ? qsTrId("update-failed-message").arg(updater.latestVersion)
                                            : qsTrId("update-check-failed-message")
        case "updated": return qsTrId("updated-message").arg(updater.currentVersion)
        default: return ""
        }
    }
    // A second paragraph, for a new version: install it, or how to
    readonly property string note: phase !== "available" ? ""
                                 : updater.canInstall ? qsTrId("install-now-question")
                                 : qsTrId("update-manual-message")

    // The main button, on the right, and the one before it
    readonly property string mainText: {
        switch (phase) {
        case "upToDate":
        case "updated": return qsTrId("ok")
        case "available": return updater.canInstall ? qsTrId("install-update") : qsTrId("download")
        case "failed": return qsTrId("try-again")
        default: return ""
        }
    }
    readonly property string otherText: {
        switch (phase) {
        case "available": return qsTrId("later")
        case "downloading": return qsTrId("cancel")
        case "installing":
        case "upToDate":
        case "updated": return ""
        default: return qsTrId("close")
        }
    }

    function mainAction() {
        if (phase === "available" && updater.canInstall) {
            updater.install()
        } else if (phase === "available") {
            updater.openReleasePage()
            close()
        } else if (phase === "failed") {
            updater.retry()
        } else {
            close()
        }
    }

    function otherAction() {
        if (phase === "downloading")
            updater.cancel()
        else
            close()
    }

    // Return or Space takes the main button, or else the other one
    function focusButton() {
        if (mainText !== "")
            mainButton.forceActiveFocus()
        else if (otherText !== "")
            otherButton.forceActiveFocus()
    }

    width: Math.min(460, parent.width - 48)
    closePolicy: phase === "installing" ? T.Popup.NoAutoClose : T.Popup.CloseOnEscape

    onOpened: focusButton()
    onClosed: updater.acknowledge()
    onPhaseChanged: {
        if (!visible && (phase === "available" || installFailed))
            open()
        else if (opened)
            Qt.callLater(focusButton)
    }

    // After an update, says how it went, once the window is up
    Timer {
        id: afterRestart
        interval: 600
        onTriggered: dialog.open()
    }
    Component.onCompleted: {
        if (phase === "updated" || installFailed)
            afterRestart.start()
    }

    // A thin bar that fills up as value goes from 0 to 1, or, when the time
    // it takes isn't known, a stripe that keeps going across
    component ProgressLine: Rectangle {
        id: track

        property real value: 0
        property bool indeterminate: false
        readonly property real fill: Math.max(0, Math.min(1, value))
        readonly property bool rightToLeft: Application.layoutDirection === Qt.RightToLeft

        implicitHeight: 4
        radius: 2
        color: Theme.fillDisabled
        border.width: Theme.highContrast ? 1 : 0
        border.color: Theme.textPrimary
        clip: true

        // How far it has got, from the start of the line (the right in
        // right-to-left languages)
        Rectangle {
            visible: !track.indeterminate
            height: parent.height
            width: track.width * track.fill
            x: track.rightToLeft ? track.width - width : 0
            radius: 2
            color: Theme.accent
            Behavior on width { NumberAnimation { duration: Theme.quick } }
        }

        Rectangle {
            id: stripe
            visible: track.indeterminate
            height: parent.height
            width: track.width * 0.3
            radius: 2
            color: Theme.accent

            NumberAnimation on x {
                running: stripe.visible && track.visible
                from: track.rightToLeft ? track.width : -stripe.width
                to: track.rightToLeft ? -stripe.width : track.width
                duration: 1200
                loops: Animation.Infinite
                easing.type: Easing.InOutQuad
            }
        }
    }

    contentItem: ColumnLayout {
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            spacing: 16

            LogoTile {
                Layout.alignment: Qt.AlignTop
                source: dialog.logoSource
                size: 48
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                UiText {
                    objectName: "updateHeading"
                    Layout.fillWidth: true
                    text: dialog.heading
                    font.pixelSize: 17
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                }
                UiText {
                    objectName: "updateMessage"
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: dialog.message
                    color: Theme.textSecondary
                    wrapMode: Text.Wrap
                    lineHeight: 1.2
                }
                UiText {
                    objectName: "updateNote"
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: dialog.note
                    color: Theme.textSecondary
                    wrapMode: Text.Wrap
                    lineHeight: 1.2
                }

                ProgressLine {
                    objectName: "updateProgress"
                    Layout.fillWidth: true
                    Layout.topMargin: 10
                    visible: ["idle", "checking", "downloading", "installing"].includes(dialog.phase)
                    indeterminate: dialog.phase !== "downloading" || dialog.updater.totalBytes <= 0
                    value: dialog.updater.totalBytes > 0 ? dialog.updater.receivedBytes / dialog.updater.totalBytes : 0
                }
                UiText {
                    objectName: "updateProgressText"
                    Layout.fillWidth: true
                    visible: dialog.phase === "downloading"
                    // In kB and MB, counted in thousands, as the Finder does
                    text: qsTrId("download-progress")
                        .arg(Qt.locale().formattedDataSize(dialog.updater.receivedBytes, 1, Locale.DataSizeSIFormat))
                        .arg(Qt.locale().formattedDataSize(dialog.updater.totalBytes, 1, Locale.DataSizeSIFormat))
                    color: Theme.textSecondary
                    font.pixelSize: 12
                }
            }
        }

        // What's new in the new version, as its release describes it
        UiText {
            Layout.fillWidth: true
            Layout.topMargin: 18
            visible: notesBox.visible
            text: qsTrId("whats-new")
            font.weight: Font.DemiBold
        }
        Rectangle {
            id: notesBox
            Layout.fillWidth: true
            Layout.topMargin: 8
            Layout.preferredHeight: Math.min(200, notes.implicitHeight + 24)
            visible: dialog.phase === "available" && dialog.updater.releaseNotes.trim() !== ""
            radius: 8
            color: Theme.cardBackground
            border.color: Theme.cardBorder

            Flickable {
                id: notesView
                anchors { fill: parent; margins: 12 }
                contentHeight: notes.implicitHeight
                clip: true
                boundsBehavior: Flickable.OvershootBounds  // springs back at the ends, as on macOS
                T.ScrollBar.vertical: ThinScrollBar { }

                UiText {
                    id: notes
                    objectName: "releaseNotes"
                    width: notesView.width
                    text: dialog.updater.releaseNotes
                    textFormat: Text.MarkdownText
                    wrapMode: Text.Wrap
                    font.pixelSize: 13
                    lineHeight: 1.15
                    onLinkActivated: link => Qt.openUrlExternally(link)
                }
            }
        }

        RowLayout {
            Layout.alignment: Qt.AlignRight
            Layout.topMargin: 24
            spacing: 8
            // From the texts: a hidden row hides its buttons too, so it
            // couldn't depend on whether they show
            visible: dialog.otherText !== "" || dialog.mainText !== ""

            UiButton {
                objectName: "updateDownloadButton"
                visible: dialog.installFailed
                text: qsTrId("download")
                onClicked: {
                    dialog.updater.openReleasePage()
                    dialog.close()
                }
            }
            UiButton {
                id: otherButton
                objectName: "updateOtherButton"
                visible: text !== ""
                text: dialog.otherText
                onClicked: dialog.otherAction()
            }
            UiButton {
                id: mainButton
                objectName: "updateMainButton"
                visible: text !== ""
                text: dialog.mainText
                accent: true
                onClicked: dialog.mainAction()
            }
        }
    }
}
