pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import LEVAx

// Settings, in a dialog with five tabs: My LEVAx (the voice LEVAx speaks
// with), General (the language), Appearance (theme, accent colour, font
// and interface size), Models (the AI models to download) and About (the version, Check
// for Updates and Delete LEVAx).
UiDialog {
    id: dialog

    required property var language  // i18n.Language
    required property url logoSource
    required property var appInfo   // {version}: LEVAx's version
    required property var updater      // updates.Updater
    required property var uninstaller  // uninstall.Uninstaller
    required property var models       // models.ModelManager
    required property var speech       // voice.Speech, for the voice
    required property var desktop      // desktop.Desktop, for the interface size

    // Main opens the dialogs for these, over this one
    signal checkForUpdatesRequested()
    signal deleteAppRequested()
    signal pluginsRequested()  // to turn on Text to Speech and download its voice
    signal deleteModelRequested(string modelId, string name, real size)  // asks first

    property string tab: "general"
    readonly property list<string> tabs: ["me", "general", "appearance", "models", "about"]
    readonly property list<string> fontChoices: ["custom", "system"]
    readonly property var shownLanguages: language.languages.filter(entry => matches(entry, languageFilter.text))

    function matches(entry, text) {
        const query = text.trim().toLowerCase()
        return query === "" || entry.name.toLowerCase().includes(query)
            || entry.englishName.toLowerCase().includes(query)
            || entry.code.toLowerCase().startsWith(query)
    }

    // The latest news of Check for Updates, under its button
    readonly property string updateStatus: {
        switch (updater.state) {
        case "checking": return qsTrId("checking-for-updates")
        case "upToDate": return qsTrId("up-to-date")
        case "available": return qsTrId("update-available-title")
        case "downloading": return qsTrId("downloading-update").arg(updater.latestVersion)
        case "installing": return qsTrId("installing-update").arg(updater.latestVersion)
        case "failed": return updater.failure === "check" ? qsTrId("update-check-failed")
                                                         : qsTrId("update-install-failed")
        case "updated": return qsTrId("updated-message").arg(updater.currentVersion)
        default: return qsTrId("updates-description")
        }
    }

    function chooseLanguage(index) {
        if (index >= 0 && index < shownLanguages.length)
            language.setLanguage(shownLanguages[index].code)
    }

    width: Math.min(820, parent.width - 64)
    height: Math.min(600, parent.height - 64)
    padding: 0

    onAboutToShow: {
        models.rescan()
        languageFilter.clear()
        languageList.currentIndex = -1
    }

    component PageTitle: UiText {
        font.pixelSize: 20
        font.weight: Font.DemiBold
    }

    // A setting: title and description, with its control on the right, or
    // below them when there isn't room. A wide control is always below, as
    // wide as the card.
    component SettingsCard: Rectangle {
        id: card

        property string title
        property string description
        property bool wide: false
        default property alias control: controlArea.data
        readonly property bool stacked: wide || width < controlArea.implicitWidth + 300

        Layout.fillWidth: true
        implicitHeight: Math.max(68, grid.implicitHeight + 28)
        radius: 8
        color: Theme.cardBackground
        border.color: Theme.cardBorder

        GridLayout {
            id: grid
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: 20
                rightMargin: 16
            }
            columns: card.stacked ? 1 : 2
            columnSpacing: 16
            rowSpacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                UiText {
                    Layout.fillWidth: true
                    text: card.title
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

            Item {
                id: controlArea
                Layout.fillWidth: card.wide
                Layout.bottomMargin: card.wide ? 4 : 0
                implicitWidth: card.wide ? 0 : childrenRect.width
                implicitHeight: childrenRect.height
            }
        }
    }

    // A title over a group of cards
    component SectionLabel: UiText {
        Layout.fillWidth: true
        Layout.topMargin: 14
        Layout.bottomMargin: 2
        color: Theme.textSecondary
        font.pixelSize: 12
        font.weight: Font.DemiBold
    }

    // A small label next to a model's name
    component ModelTag: Rectangle {
        id: tag
        property string text
        property string iconPath
        property bool strong: false

        implicitWidth: tagRow.implicitWidth + 14
        implicitHeight: 20
        radius: 10
        color: strong ? Theme.accent : "transparent"
        border.width: strong ? 0 : 1
        border.color: Theme.controlBorder

        Row {
            id: tagRow
            anchors.centerIn: parent
            spacing: 4

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: tag.iconPath !== ""
                path: tag.iconPath
                size: 12
                color: tag.strong ? Theme.accentText : Theme.textSecondary
            }
            UiText {
                anchors.verticalCenter: parent.verticalCenter
                text: tag.text
                color: tag.strong ? Theme.accentText : Theme.textSecondary
                font.pixelSize: 11
                font.weight: tag.strong ? Font.DemiBold : Font.Normal
            }
        }
    }

    // A model in Settings > Models: what it is for, its size, whether it
    // sees images and fits this Mac, and Download, Cancel or Delete. Its
    // info button shows what the model is good at, and who made it.
    component ModelCard: Rectangle {
        id: modelCard

        required property string modelId
        required property string name
        required property string purpose  // chat, code or search
        required property string family   // for its description (ModelInfo)
        required property string maker
        required property real size
        required property string fit
        required property bool recommended
        required property string status  // absent, downloading, installed, failed or noSpace
        required property real progress
        required property bool vision
        property string localeName: "en"
        signal downloadClicked()
        signal cancelClicked()
        signal deleteClicked()
        property bool expanded: false  // showing its description

        readonly property string details: {
            const parts = [purpose === "chat" ? qsTrId("model-chat")
                           : purpose === "code" ? qsTrId("model-code") : qsTrId("model-cant-chat"),
                           qsTrId("size-gb").arg((size / 1e9).toLocaleString(Qt.locale(localeName), "f", 1))]
            if (status === "downloading")
                parts.push(qsTrId("downloading-percent").arg(Math.floor(progress * 100)))
            else if (status === "failed")
                parts.push(qsTrId("model-download-failed"))
            else if (status === "noSpace")
                parts.push(qsTrId("model-no-space"))
            else if (status !== "installed" && fit === "tight")
                parts.push(qsTrId("model-tight"))
            else if (status !== "installed" && fit === "tooBig")
                parts.push(qsTrId("model-too-big"))
            return parts.join(" · ")
        }

        objectName: "model-" + modelId
        Layout.fillWidth: true
        implicitHeight: cardColumn.implicitHeight + 24
        radius: 8
        color: Theme.cardBackground
        border.color: Theme.cardBorder

        ColumnLayout {
            id: cardColumn
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                leftMargin: 20
                rightMargin: 16
                topMargin: 12
            }
            spacing: 0

        RowLayout {
            id: modelRow
            Layout.fillWidth: true
            Layout.minimumHeight: 40
            spacing: 16

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3

                Flow {
                    Layout.fillWidth: true
                    spacing: 8

                    UiText {
                        height: 20
                        verticalAlignment: Text.AlignVCenter
                        text: modelCard.name
                        font.weight: Font.DemiBold
                    }
                    ModelTag {
                        visible: modelCard.recommended
                        strong: true
                        text: qsTrId("recommended")
                    }
                    ModelTag {
                        visible: modelCard.purpose === "code"
                        iconPath: Icons.code
                        text: qsTrId("model-code")
                    }
                    ModelTag {
                        objectName: "seesImages"
                        visible: modelCard.vision
                        iconPath: Icons.eye
                        text: qsTrId("sees-images")
                    }
                }
                UiText {
                    objectName: "modelDetails"
                    Layout.fillWidth: true
                    text: modelCard.details
                    color: modelCard.status === "failed" || modelCard.status === "noSpace" ? Theme.danger
                                                                                           : Theme.textSecondary
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
                Rectangle {
                    visible: modelCard.status === "downloading"
                    Layout.fillWidth: true
                    Layout.topMargin: 6
                    implicitHeight: 4
                    radius: 2
                    color: Theme.fillDisabled

                    Rectangle {
                        width: parent.width * modelCard.progress
                        height: parent.height
                        radius: 2
                        color: Theme.accent
                        Behavior on width { NumberAnimation { duration: Theme.moderate } }
                    }
                }
            }

            IconButton {
                objectName: "modelInfo-" + modelCard.modelId
                Layout.alignment: Qt.AlignVCenter
                iconPath: Icons.info
                text: qsTrId("about-model")
                toolTip: text
                checked: modelCard.expanded
                onClicked: modelCard.expanded = !modelCard.expanded
            }
            UiButton {
                objectName: "modelButton-" + modelCard.modelId
                Layout.alignment: Qt.AlignVCenter
                text: modelCard.status === "installed" ? qsTrId("delete")
                    : modelCard.status === "downloading" ? qsTrId("cancel")
                    : modelCard.status === "failed" || modelCard.status === "noSpace" ? qsTrId("try-again")
                    : qsTrId("download")
                accent: modelCard.status === "absent" && modelCard.recommended
                enabled: ["installed", "downloading"].includes(modelCard.status) || modelCard.fit !== "tooBig"
                onClicked: {
                    if (modelCard.status === "installed")
                        modelCard.deleteClicked()
                    else if (modelCard.status === "downloading")
                        modelCard.cancelClicked()
                    else
                        modelCard.downloadClicked()
                }
            }
        }

        // What the model is good at, and who made it; opens under the row
        Item {
            objectName: "modelAbout-" + modelCard.modelId
            Layout.fillWidth: true
            Layout.preferredHeight: modelCard.expanded ? aboutColumn.implicitHeight + 10 : 0
            clip: true
            opacity: modelCard.expanded ? 1 : 0
            visible: Layout.preferredHeight > 0
            Behavior on Layout.preferredHeight { NumberAnimation { duration: Theme.moderate; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: Theme.moderate } }

            ColumnLayout {
                id: aboutColumn
                y: 10
                width: parent.width
                spacing: 4

                UiText {
                    Layout.fillWidth: true
                    text: ModelInfo.about(modelCard.family)
                    font.pixelSize: 12
                    lineHeight: 1.25
                    wrapMode: Text.Wrap
                }
                UiText {
                    Layout.fillWidth: true
                    visible: modelCard.maker !== ""
                    text: qsTrId("made-by").arg(modelCard.maker)
                    color: Theme.textSecondary
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
            }
        }
        }
    }

    contentItem: Item {
        // The tabs, down the side
        Rectangle {
            id: side
            readonly property bool mirrored: LayoutMirroring.enabled

            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            width: 210
            color: Theme.windowFill  // the dialog's glass shows through in the see-through themes
            topLeftRadius: mirrored ? 0 : 10
            bottomLeftRadius: mirrored ? 0 : 10
            topRightRadius: mirrored ? 10 : 0
            bottomRightRadius: mirrored ? 10 : 0
            border.width: Theme.highContrast ? 1 : 0
            border.color: Theme.popupBorder

            // The open tab's background: it moves like rubber to the tab
            // clicked
            RubberHighlight {
                objectName: "tabHighlight"
                x: tabsColumn.x
                y: tabsColumn.y
                width: tabsColumn.width
                height: tabsColumn.height
                marker: true
                selected: [tabMe, tabGeneral, tabAppearance, tabModels, tabAbout].find(tab => tab.selected) ?? null
                targetStart: current ? current.y : 0
                targetLength: current ? current.height : 0
            }

            ColumnLayout {
                id: tabsColumn
                anchors { fill: parent; margins: 12; topMargin: 20 }
                spacing: 2

                PageTitle {
                    Layout.leftMargin: 12
                    Layout.bottomMargin: 14
                    text: qsTrId("settings")
                }
                NavItem {
                    id: tabMe
                    objectName: "settingsTab-me"
                    drawSelection: false
                    Layout.fillWidth: true
                    text: qsTrId("my-levax")
                    iconPath: Icons.person
                    selected: dialog.tab === "me"
                    onClicked: dialog.tab = "me"
                }
                NavItem {
                    id: tabGeneral
                    objectName: "settingsTab-general"
                    drawSelection: false
                    Layout.fillWidth: true
                    text: qsTrId("general")
                    iconPath: Icons.globe
                    selected: dialog.tab === "general"
                    onClicked: dialog.tab = "general"
                }
                NavItem {
                    id: tabAppearance
                    objectName: "settingsTab-appearance"
                    drawSelection: false
                    Layout.fillWidth: true
                    text: qsTrId("appearance")
                    iconPath: Icons.palette
                    selected: dialog.tab === "appearance"
                    onClicked: dialog.tab = "appearance"
                }
                NavItem {
                    id: tabModels
                    objectName: "settingsTab-models"
                    drawSelection: false
                    Layout.fillWidth: true
                    text: qsTrId("models")
                    iconPath: Icons.model
                    selected: dialog.tab === "models"
                    onClicked: dialog.tab = "models"
                }
                NavItem {
                    id: tabAbout
                    objectName: "settingsTab-about"
                    drawSelection: false
                    Layout.fillWidth: true
                    text: qsTrId("about")
                    iconPath: Icons.info
                    selected: dialog.tab === "about"
                    onClicked: dialog.tab = "about"
                }
                Item { Layout.fillHeight: true }
            }
        }

        Rectangle {
            anchors { left: side.right; top: parent.top; bottom: parent.bottom }
            width: 1
            color: Theme.popupBorder
        }

        Item {
            anchors { left: side.right; right: parent.right; top: parent.top; bottom: parent.bottom; leftMargin: 1 }

            StackLayout {
                id: pages
                anchors.fill: parent
                currentIndex: dialog.tabs.indexOf(dialog.tab)
                transform: Translate { id: pageShift }
                onCurrentIndexChanged: tabIn.restart()

                ParallelAnimation {
                    id: tabIn
                    NumberAnimation { target: pages; property: "opacity"; from: 0; to: 1; duration: Theme.moderate }
                    NumberAnimation {
                        target: pageShift
                        property: "y"
                        from: 8
                        to: 0
                        duration: Theme.moderate
                        easing.type: Easing.OutCubic
                    }
                }

                // My LEVAx: the voice it speaks with
                ColumnLayout {
                    spacing: 0

                    PageTitle {
                        Layout.leftMargin: 28
                        Layout.topMargin: 24
                        text: qsTrId("my-levax")
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 28
                        Layout.rightMargin: 28
                        Layout.topMargin: 18
                        spacing: 12

                        Icon {
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: 2
                            path: Icons.speaker
                            size: 18
                            color: Theme.textPrimary
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            UiText {
                                Layout.fillWidth: true
                                text: qsTrId("voice")
                                wrapMode: Text.Wrap
                            }
                            UiText {
                                Layout.fillWidth: true
                                text: qsTrId("voice-description")
                                color: Theme.textSecondary
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                            }
                        }
                    }

                    // Without the voice plugin: where to get it
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.leftMargin: 28
                        Layout.rightMargin: 28
                        Layout.topMargin: 14
                        visible: !dialog.speech.canSpeak
                        implicitHeight: needsVoice.implicitHeight + 28
                        radius: 8
                        color: Theme.cardBackground
                        border.color: Theme.cardBorder

                        RowLayout {
                            id: needsVoice
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 16; rightMargin: 12 }
                            spacing: 12

                            UiText {
                                Layout.fillWidth: true
                                text: qsTrId("voice-needs-plugin")
                                color: Theme.textSecondary
                                wrapMode: Text.Wrap
                            }
                            UiButton {
                                objectName: "openPlugins"
                                text: qsTrId("open-plugins")
                                accent: true
                                onClicked: dialog.pluginsRequested()
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.leftMargin: 28
                        Layout.rightMargin: 28
                        Layout.topMargin: 8
                        Layout.bottomMargin: 24
                        Layout.minimumHeight: 128
                        radius: 8
                        color: Theme.cardBackground
                        border.color: Theme.cardBorder
                        opacity: dialog.speech.canSpeak ? 1 : 0.5

                        ListView {
                            id: voiceList
                            objectName: "voiceList"
                            anchors { fill: parent; margins: 4 }
                            clip: true
                            boundsBehavior: Flickable.OvershootBounds  // springs back at the ends, as on macOS
                            model: dialog.speech.voices
                            T.ScrollBar.vertical: ThinScrollBar { }
                            Accessible.role: Accessible.List
                            Accessible.name: qsTrId("voice")

                            // The chosen voice's row, which tells the
                            // highlight where to go
                            property Item chosenRow: null

                            // The chosen voice's background, under the rows
                            RubberHighlight {
                                objectName: "voiceHighlight"
                                width: voiceList.width
                                height: Math.max(voiceList.contentHeight, voiceList.height)
                                selected: voiceList.chosenRow
                                targetStart: current ? current.y : 0
                                targetLength: current ? current.height : 0
                            }

                            delegate: Rectangle {
                                id: voiceRow

                                required property var modelData
                                readonly property bool chosen: modelData.voiceId === dialog.speech.voice
                                readonly property string name: modelData.gender === "f"
                                    ? qsTrId("voice-female").arg(modelData.number)
                                    : qsTrId("voice-male").arg(modelData.number)

                                objectName: "voice-" + modelData.voiceId
                                width: voiceList.width
                                height: 40
                                radius: 6
                                color: chosen ? "transparent"  // the highlight is under it
                                     : voiceArea.containsMouse ? Theme.itemHover
                                     : "transparent"
                                onChosenChanged: {
                                    if (chosen)
                                        voiceList.chosenRow = voiceRow
                                    else if (voiceList.chosenRow === voiceRow)
                                        voiceList.chosenRow = null
                                }
                                Component.onCompleted: {
                                    if (chosen)
                                        voiceList.chosenRow = voiceRow
                                }
                                Component.onDestruction: {
                                    if (voiceList.chosenRow === voiceRow)
                                        voiceList.chosenRow = null
                                }

                                Accessible.role: Accessible.RadioButton
                                Accessible.name: name
                                Accessible.checkable: true
                                Accessible.checked: chosen

                                UiText {
                                    anchors {
                                        left: parent.left
                                        leftMargin: 12
                                        right: tickMark.left
                                        rightMargin: 10
                                        verticalCenter: parent.verticalCenter
                                    }
                                    text: voiceRow.name
                                    color: voiceRow.chosen ? Theme.selectedText : Theme.textPrimary
                                    font.weight: voiceRow.chosen ? Font.DemiBold : Font.Normal
                                    elide: Text.ElideRight
                                }
                                Icon {
                                    id: tickMark
                                    anchors { right: playButton.left; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                    visible: voiceRow.chosen
                                    path: Icons.check
                                    color: Theme.selectedText
                                }
                                MouseArea {
                                    id: voiceArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: dialog.speech.canSpeak
                                    onClicked: {
                                        dialog.speech.setVoice(voiceRow.modelData.voiceId)
                                        dialog.speech.preview(qsTrId("voice-sample"))
                                    }
                                }
                                IconButton {
                                    id: playButton
                                    anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                    implicitWidth: 28
                                    implicitHeight: 28
                                    enabled: dialog.speech.canSpeak
                                    iconPath: voiceRow.chosen && dialog.speech.speaking ? Icons.stop : Icons.play
                                    iconSize: 14
                                    text: qsTrId("listen-to-voice")
                                    toolTip: text
                                    onClicked: {
                                        if (voiceRow.chosen && dialog.speech.speaking) {
                                            dialog.speech.stopSpeaking()
                                            return
                                        }
                                        dialog.speech.setVoice(voiceRow.modelData.voiceId)
                                        dialog.speech.preview(qsTrId("voice-sample"))
                                    }
                                }
                            }
                        }
                    }
                }

                // General: the language
                ColumnLayout {
                    spacing: 0

                    PageTitle {
                        Layout.leftMargin: 28
                        Layout.topMargin: 24
                        text: qsTrId("general")
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.leftMargin: 28
                        Layout.rightMargin: 28
                        Layout.topMargin: 18
                        spacing: 12

                        Icon {
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: 2
                            path: Icons.globe
                            size: 18
                            color: Theme.textPrimary
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            UiText {
                                Layout.fillWidth: true
                                text: qsTrId("language")
                                wrapMode: Text.Wrap
                            }
                            UiText {
                                Layout.fillWidth: true
                                text: qsTrId("language-description")
                                color: Theme.textSecondary
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                            }
                        }
                    }

                    UiTextField {
                        id: languageFilter
                        objectName: "languageFilter"
                        Layout.fillWidth: true
                        Layout.leftMargin: 28
                        Layout.rightMargin: 28
                        Layout.topMargin: 14
                        placeholderText: qsTrId("search-languages")

                        onTextEdited: languageList.currentIndex = -1
                        onAccepted: dialog.chooseLanguage(0)
                        Keys.onDownPressed: {
                            languageList.currentIndex = 0
                            languageList.forceActiveFocus()
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.leftMargin: 28
                        Layout.rightMargin: 28
                        Layout.topMargin: 8
                        Layout.bottomMargin: 24
                        radius: 8
                        color: Theme.cardBackground
                        border.width: languageList.activeFocus ? 2 : 1
                        border.color: languageList.activeFocus ? Theme.focusRing : Theme.cardBorder

                        ListView {
                            id: languageList
                            objectName: "languageList"
                            anchors { fill: parent; margins: 4 }
                            clip: true
                            boundsBehavior: Flickable.OvershootBounds  // springs back at the ends, as on macOS
                            activeFocusOnTab: true
                            currentIndex: -1
                            model: dialog.shownLanguages
                            T.ScrollBar.vertical: ThinScrollBar { }
                            Accessible.role: Accessible.List
                            Accessible.name: qsTrId("language")

                            Keys.onReturnPressed: dialog.chooseLanguage(currentIndex)
                            Keys.onEnterPressed: dialog.chooseLanguage(currentIndex)
                            Keys.onSpacePressed: dialog.chooseLanguage(currentIndex)

                            delegate: Rectangle {
                                id: languageRow

                                required property int index
                                required property var modelData
                                readonly property bool chosen: modelData.code === dialog.language.code
                                readonly property bool highlighted: ListView.isCurrentItem && languageList.activeFocus
                                readonly property color contentColor: chosen ? Theme.selectedText : Theme.textPrimary

                                objectName: "language-" + modelData.code
                                width: languageList.width
                                height: 38
                                radius: 6
                                color: chosen ? Theme.itemSelected
                                     : rowArea.containsMouse || highlighted ? Theme.itemHover
                                     : "transparent"
                                border.width: highlighted ? 2 : 0
                                border.color: Theme.focusRing

                                Accessible.role: Accessible.RadioButton
                                Accessible.name: modelData.name
                                Accessible.description: modelData.englishName
                                Accessible.checkable: true
                                Accessible.checked: chosen
                                Accessible.onPressAction: dialog.chooseLanguage(index)

                                UiText {
                                    id: nativeName
                                    anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                                    text: languageRow.modelData.name
                                    color: languageRow.contentColor
                                }
                                UiText {
                                    anchors {
                                        left: nativeName.right
                                        leftMargin: 10
                                        right: tick.left
                                        rightMargin: 10
                                        verticalCenter: parent.verticalCenter
                                    }
                                    visible: languageRow.modelData.englishName !== languageRow.modelData.name
                                    text: languageRow.modelData.englishName
                                    color: languageRow.chosen ? Theme.selectedText : Theme.textSecondary
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                                Icon {
                                    id: tick
                                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                                    visible: languageRow.chosen
                                    path: Icons.check
                                    color: languageRow.contentColor
                                }

                                // Keeps the click, so nothing under the dialog gets it too
                                MouseArea {
                                    id: rowArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: dialog.chooseLanguage(languageRow.index)
                                }
                            }
                        }

                        UiText {
                            anchors.centerIn: parent
                            visible: languageList.count === 0
                            text: qsTrId("no-languages-match")
                            color: Theme.textSecondary
                        }
                    }
                }

                // Appearance: the theme, the accent colour, the font and the
                // interface size
                Flickable {
                    id: appearancePage
                    contentHeight: appearanceColumn.implicitHeight + 48
                    clip: true
                    boundsBehavior: Flickable.OvershootBounds  // springs back at the ends, as on macOS
                    T.ScrollBar.vertical: ThinScrollBar { }

                    ColumnLayout {
                        id: appearanceColumn
                        anchors { left: parent.left; right: parent.right; leftMargin: 28; rightMargin: 28 }
                        y: 24
                        spacing: 8

                        PageTitle {
                            Layout.bottomMargin: 10
                            text: qsTrId("appearance")
                        }
                        SettingsCard {
                            title: qsTrId("app-theme")
                            description: qsTrId("app-theme-description")
                            wide: true

                            ThemeChoice {
                                objectName: "themeChoice"
                                width: parent.width
                                Accessible.name: qsTrId("app-theme")
                            }
                        }
                        SettingsCard {
                            title: qsTrId("accent-color")
                            // High contrast keeps its cyan
                            description: Theme.highContrast ? qsTrId("accent-color-contrast")
                                                            : qsTrId("accent-color-description")

                            AccentChoice {
                                objectName: "accentChoice"
                                enabled: !Theme.highContrast
                                Accessible.name: qsTrId("accent-color")
                            }
                        }
                        SettingsCard {
                            title: qsTrId("font")
                            description: qsTrId("font-description")

                            ChoiceButtons {
                                objectName: "fontChoice"
                                Accessible.name: qsTrId("font")
                                options: ["LEVAx", qsTrId("theme-system")]
                                currentIndex: dialog.fontChoices.indexOf(Theme.fontChoice)
                                onActivated: index => Theme.setFontChoice(dialog.fontChoices[index])
                            }
                        }
                        SettingsCard {
                            title: qsTrId("interface-size")
                            description: qsTrId("interface-size-description")

                            // Applies at once: Main.qml zooms the window's content
                            ChoiceButtons {
                                objectName: "scaleChoice"
                                Accessible.name: qsTrId("interface-size")
                                options: dialog.desktop.scales.map(scale => scale + "%")
                                currentIndex: dialog.desktop.scales.indexOf(dialog.desktop.scale)
                                onActivated: index => dialog.desktop.setScale(dialog.desktop.scales[index])
                            }
                        }
                    }
                }

                // Models: what LEVAx can run on this Mac, to download and delete
                Flickable {
                    id: modelsPage
                    contentHeight: modelsColumn.implicitHeight + 48
                    clip: true
                    boundsBehavior: Flickable.OvershootBounds  // springs back at the ends, as on macOS
                    T.ScrollBar.vertical: ThinScrollBar { }

                    ColumnLayout {
                        id: modelsColumn
                        anchors { left: parent.left; right: parent.right; leftMargin: 28; rightMargin: 28 }
                        y: 24
                        spacing: 8

                        PageTitle {
                            text: qsTrId("models")
                        }
                        UiText {
                            Layout.fillWidth: true
                            Layout.bottomMargin: 10
                            text: qsTrId("models-description")
                            color: Theme.textSecondary
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                        }

                        SectionLabel {
                            visible: downloadedList.count > 0
                            text: qsTrId("models-downloaded")
                        }
                        Repeater {
                            id: downloadedList
                            model: dialog.models.downloadedModels

                            delegate: ModelCard {
                                localeName: dialog.language.code
                                onDeleteClicked: dialog.deleteModelRequested(modelId, name, size)
                            }
                        }
                        SectionLabel {
                            visible: availableList.count > 0
                            text: qsTrId("models-available")
                        }
                        Repeater {
                            id: availableList
                            model: dialog.models.availableModels

                            delegate: ModelCard {
                                localeName: dialog.language.code
                                onDownloadClicked: dialog.models.download(modelId)
                                onCancelClicked: dialog.models.cancel(modelId)
                            }
                        }
                    }
                }

                // About: the version, updates, and deleting LEVAx
                Flickable {
                    id: aboutPage
                    contentHeight: aboutColumn.implicitHeight + 48
                    clip: true
                    boundsBehavior: Flickable.OvershootBounds  // springs back at the ends, as on macOS
                    T.ScrollBar.vertical: ThinScrollBar { }

                    ColumnLayout {
                        id: aboutColumn
                        anchors { left: parent.left; right: parent.right; leftMargin: 28; rightMargin: 28 }
                        y: 24
                        spacing: 8

                        PageTitle {
                            Layout.bottomMargin: 10
                            text: qsTrId("about")
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 92
                            radius: 8
                            color: Theme.cardBackground
                            border.color: Theme.cardBorder

                            RowLayout {
                                anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
                                spacing: 16

                                LogoTile {
                                    source: dialog.logoSource
                                    size: 56
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    UiText {
                                        Layout.fillWidth: true
                                        text: "LEVAx"
                                        font.pixelSize: 17
                                        font.weight: Font.DemiBold
                                    }
                                    UiText {
                                        objectName: "aboutVersion"
                                        Layout.fillWidth: true
                                        text: qsTrId("version").arg(dialog.appInfo.version)
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }

                        SettingsCard {
                            objectName: "updatesCard"
                            title: qsTrId("updates")
                            description: dialog.updateStatus

                            UiButton {
                                objectName: "checkUpdatesButton"
                                text: qsTrId("check-for-updates")
                                enabled: !["checking", "downloading", "installing"].includes(dialog.updater.state)
                                onClicked: dialog.checkForUpdatesRequested()
                            }
                        }

                        SettingsCard {
                            objectName: "deleteAppCard"
                            title: qsTrId("delete-levax")
                            description: dialog.uninstaller.available ? qsTrId("delete-levax-description")
                                                                      : qsTrId("delete-levax-unavailable")

                            UiButton {
                                objectName: "deleteAppButton"
                                text: qsTrId("delete") + "…"
                                danger: true
                                enabled: dialog.uninstaller.available
                                onClicked: dialog.deleteAppRequested()
                            }
                        }
                    }
                }
            }

            IconButton {
                objectName: "settingsClose"
                anchors { right: parent.right; top: parent.top; margins: 12 }
                iconPath: Icons.close
                text: qsTrId("close")
                onClicked: dialog.close()
            }
        }
    }
}
