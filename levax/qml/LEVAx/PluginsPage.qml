pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import LEVAx

// Plugins: tools that add to LEVAx. Each can be turned on and off; the voice
// plugins also need their models, which download here.
Item {
    id: page

    required property var main      // Main.qml
    required property var models    // models.ModelManager, whose voiceModels download here
    required property var speech    // voice.Speech
    required property var computer  // computer.Computer: the Mac control plugin
    required property var language  // i18n.Language, for sizes in the reader's numbers

    // A downloadable model of a plugin: its name, size and progress, with
    // Download, Cancel, Try Again or Delete
    component ModelRow: ColumnLayout {
        id: row

        required property string modelId
        required property string family  // for its description (ModelInfo)
        required property string maker
        property bool expanded: false   // showing its description
        required property string name
        required property real size
        required property string status  // absent, downloading, installed, failed or noSpace
        required property real progress
        required property bool recommended

        readonly property string details: {
            const locale = Qt.locale(page.language.code)
            const parts = [qsTrId("size-gb").arg((size / 1e9).toLocaleString(locale, "f", 1))]
            if (status === "downloading")
                parts.push(qsTrId("downloading-percent").arg(Math.floor(progress * 100)))
            else if (status === "failed")
                parts.push(qsTrId("model-download-failed"))
            else if (status === "noSpace")
                parts.push(qsTrId("model-no-space"))
            return parts.join(" · ")
        }

        Layout.fillWidth: true
        spacing: 0

        RowLayout {
        Layout.fillWidth: true
        spacing: 16

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            RowLayout {
                spacing: 8

                UiText {
                    text: row.name
                    font.weight: Font.DemiBold
                }
                Rectangle {
                    visible: row.recommended
                    implicitWidth: badge.implicitWidth + 14
                    implicitHeight: 20
                    radius: 10
                    color: Theme.accent

                    UiText {
                        id: badge
                        anchors.centerIn: parent
                        text: qsTrId("recommended")
                        color: Theme.accentText
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                    }
                }
            }
            UiText {
                Layout.fillWidth: true
                text: row.details
                color: row.status === "failed" || row.status === "noSpace" ? Theme.danger : Theme.textSecondary
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
            Rectangle {
                visible: row.status === "downloading"
                Layout.fillWidth: true
                Layout.topMargin: 6
                implicitHeight: 4
                radius: 2
                color: Theme.fillDisabled

                Rectangle {
                    width: parent.width * row.progress
                    height: parent.height
                    radius: 2
                    color: Theme.accent
                    Behavior on width { NumberAnimation { duration: Theme.moderate } }
                }
            }
        }

        IconButton {
            objectName: "pluginModelInfo-" + row.modelId
            iconPath: Icons.info
            text: qsTrId("about-model")
            toolTip: text
            checked: row.expanded
            onClicked: row.expanded = !row.expanded
        }
        UiButton {
            objectName: "pluginModelButton-" + row.modelId
            text: row.status === "installed" ? qsTrId("delete")
                : row.status === "downloading" ? qsTrId("cancel")
                : row.status === "failed" || row.status === "noSpace" ? qsTrId("try-again")
                : qsTrId("download")
            accent: row.status === "absent" && row.recommended
            onClicked: {
                if (row.status === "installed")
                    page.models.remove(row.modelId)
                else if (row.status === "downloading")
                    page.models.cancel(row.modelId)
                else
                    page.models.download(row.modelId)
            }
        }
        }

        // What the model does, and who made it; opens under the row
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: row.expanded ? voiceAbout.implicitHeight + 8 : 0
            clip: true
            opacity: row.expanded ? 1 : 0
            visible: Layout.preferredHeight > 0
            Behavior on Layout.preferredHeight { NumberAnimation { duration: Theme.moderate; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: Theme.moderate } }

            ColumnLayout {
                id: voiceAbout
                y: 8
                width: parent.width
                spacing: 4

                UiText {
                    Layout.fillWidth: true
                    text: ModelInfo.about(row.family)
                    font.pixelSize: 12
                    lineHeight: 1.25
                    wrapMode: Text.Wrap
                }
                UiText {
                    Layout.fillWidth: true
                    visible: row.maker !== ""
                    text: qsTrId("made-by").arg(row.maker)
                    color: Theme.textSecondary
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
            }
        }
    }

    // A plugin: what it does, its switch, and its models
    component PluginCard: Rectangle {
        id: card

        property string title
        property string description
        property string iconPath
        property bool isOn
        property string purpose  // of its models: "speak" or "listen"; "" for none
        property string note     // below, for a plugin without models
        signal switched(bool value)

        Layout.fillWidth: true
        implicitHeight: cardColumn.implicitHeight + 40
        radius: 12
        color: Theme.cardBackground
        border.color: Theme.cardBorder

        ColumnLayout {
            id: cardColumn
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 20 }
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                spacing: 14

                Rectangle {
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: 40
                    implicitHeight: 40
                    radius: 10
                    color: Theme.itemSelected

                    Icon {
                        anchors.centerIn: parent
                        path: card.iconPath
                        size: 22
                        color: Theme.textPrimary
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    UiText {
                        Layout.fillWidth: true
                        text: card.title
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        wrapMode: Text.Wrap
                    }
                    UiText {
                        Layout.fillWidth: true
                        text: card.description
                        color: Theme.textSecondary
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }
                }
                UiSwitch {
                    objectName: "pluginSwitch-" + (card.purpose || card.objectName)
                    Layout.alignment: Qt.AlignTop
                    checked: card.isOn
                    Accessible.name: card.title
                    onToggled: card.switched(checked)
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                visible: card.purpose !== "" || card.note !== ""
                color: Theme.cardBorder
            }
            UiText {
                Layout.fillWidth: true
                visible: card.note !== ""
                text: card.note
                color: Theme.textSecondary
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }

            Repeater {
                model: card.purpose !== "" ? page.models.voiceModels : []

                delegate: Loader {
                    id: modelLoader

                    required property string modelId
                    required property string name
                    required property string purpose
                    required property real size
                    required property string status
                    required property real progress
                    required property bool recommended
                    required property string family
                    required property string maker

                    Layout.fillWidth: true
                    active: purpose === card.purpose
                    visible: active
                    sourceComponent: ModelRow {
                        modelId: modelLoader.modelId
                        name: modelLoader.name
                        size: modelLoader.size
                        status: modelLoader.status
                        progress: modelLoader.progress
                        recommended: modelLoader.recommended
                        family: modelLoader.family
                        maker: modelLoader.maker
                    }
                }
            }
        }
    }

    // The title, the description and the cards share one centred column.
    // While the sidebar is hidden, its button takes a strip at the top.
    Flickable {
        id: flick
        anchors.fill: parent
        anchors.topMargin: Math.min(page.main.pageInset, 44)
        contentHeight: column.implicitHeight + 78
        clip: true
        boundsBehavior: Flickable.OvershootBounds  // springs back at the ends, as on macOS
        T.ScrollBar.vertical: ThinScrollBar { }

        ColumnLayout {
            id: column
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width - 72, 720)
            y: Math.max(0, 30 - flick.anchors.topMargin)
            spacing: 14

            UiText {
                id: title
                Layout.fillWidth: true
                Layout.bottomMargin: -6
                text: qsTrId("plugins")
                font.pixelSize: 28
                font.weight: Font.DemiBold
            }
            UiText {
                Layout.fillWidth: true
                Layout.bottomMargin: 4
                text: qsTrId("plugins-description")
                color: Theme.textSecondary
                wrapMode: Text.Wrap
            }

            PluginCard {
                objectName: "plugin-speak"
                title: qsTrId("text-to-speech")
                description: qsTrId("text-to-speech-description")
                iconPath: Icons.speaker
                purpose: "speak"
                isOn: page.speech.speakOn
                onSwitched: value => page.speech.setSpeakOn(value)
            }
            PluginCard {
                objectName: "plugin-listen"
                title: qsTrId("speech-to-text")
                description: qsTrId("speech-to-text-description")
                iconPath: Icons.mic
                purpose: "listen"
                isOn: page.speech.listenOn
                onSwitched: value => page.speech.setListenOn(value)
            }
            PluginCard {
                objectName: "plugin-computer"
                title: qsTrId("mac-control")
                description: qsTrId("mac-control-description")
                note: qsTrId("mac-control-note")
                iconPath: Icons.computer
                isOn: page.computer.on
                onSwitched: value => page.computer.setOn(value)
            }
        }
    }
}
