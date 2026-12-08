pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import QtQuick.Templates as T
import LEVAx

// The box to write a message in, with any files to send along above the
// text. It grows with the text up to a limit, then scrolls. Return sends;
// Shift+Return starts a new line. Under the text: attaching files on one
// side; on the other, the model to chat with, dictation and Send. With
// nothing written, Send turns into the voice mode button; while LEVAx
// replies, into Stop. Dictation uses the Speech to Text plugin, or else the
// computer's own dictation.
Rectangle {
    id: composer

    required property var chatStore  // chats.ChatStore, which checks files
    required property var desktop    // desktop.Desktop, for dictation
    required property var models     // models.ModelManager, the models to chat with
    required property var speech     // voice.Speech, for dictation
    property bool codeMode: false    // in Code mode: the model for code, and its models first
    property bool busy: false        // LEVAx is replying: Send turns into Stop
    signal send(string text, var files)
    signal stopRequested()
    signal voiceModeRequested()
    signal modelsRequested()  // to download models, in Settings

    // The model replies come from, in this mode
    readonly property string modelId: codeMode ? models.codeModel : models.currentModel
    readonly property string modelName: codeMode ? models.codeModelName : models.currentModelName
    readonly property bool modelSeesImages: codeMode ? models.codeModelSeesImages : models.currentModelSeesImages

    property var attachments: []  // chatStore.fileInfo() of each file to send
    property string problem       // why a file wasn't attached, if one wasn't
    readonly property bool hasContent: input.text.trim().length > 0 || attachments.length > 0
    // A picture is attached, but the model chosen can't see it
    readonly property bool pictureUnseen: attachments.some(file => file.image)
                                          && modelId !== "" && !modelSeesImages
    readonly property bool showSend: hasContent
    readonly property bool dictating: speech.listenMode === "dictation"
    property bool awaitingDictation: false
    // Why dictation hears nothing, if it doesn't
    readonly property string microphoneProblem: !dictating ? ""
        : speech.problem === "noMicrophone" ? qsTrId("voice-no-microphone")
        : speech.problem === "microphone" ? qsTrId("voice-microphone-problem") : ""
    readonly property real maxTextHeight: 200

    function focusInput() {
        input.forceActiveFocus()
    }

    // Attach files picked or dropped (URLs); files too big are left out
    function addFiles(urls) {
        const files = attachments.slice()
        let problem = ""
        for (const url of urls) {
            const info = chatStore.fileInfo(url)
            if (info.problem === "too-big")
                problem = qsTrId("file-too-big").arg(info.name)
            else if (info.problem === "" && !files.some(file => file.url === info.url))
                files.push(info)
        }
        attachments = files
        composer.problem = problem
        focusInput()
    }

    function removeFile(index) {
        const files = attachments.slice()
        files.splice(index, 1)
        attachments = files
        focusInput()
    }

    function submit() {
        if (!hasContent || busy)
            return
        send(input.text, attachments.map(file => file.url))
        input.clear()
        attachments = []
        problem = ""
    }

    function toggleDictation() {
        focusInput()
        if (!speech.canListen) {
            desktop.startDictation()
        } else if (dictating) {
            speech.stopListening()
        } else {
            awaitingDictation = true
            speech.startListening("dictation")
        }
    }

    // What was dictated goes in where the cursor is
    Connections {
        target: composer.speech
        function onDictated(text) {
            if (!composer.awaitingDictation)
                return
            composer.awaitingDictation = false
            const before = input.text.slice(0, input.cursorPosition)
            input.insert(input.cursorPosition, (before !== "" && !/\s$/.test(before) ? " " : "") + text)
            composer.focusInput()
        }
    }

    implicitHeight: column.implicitHeight + 20
    radius: 16
    color: Theme.controlBackground
    border.width: input.activeFocus && Theme.highContrast ? 2 : 1
    border.color: input.activeFocus ? Theme.accent : Theme.controlBorder

    // Lit edges in Liquid glass, under the box's contents
    GlassRim {
        anchors.fill: parent
        radius: parent.radius
    }

    ColumnLayout {
        id: column
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 10 }
        spacing: 6

        UiText {
            objectName: "attachProblem"
            Layout.fillWidth: true
            Layout.leftMargin: 6
            Layout.rightMargin: 6
            visible: text !== ""
            text: composer.problem !== "" ? composer.problem : composer.microphoneProblem
            color: Theme.danger
            font.pixelSize: 12
            wrapMode: Text.Wrap
        }

        RowLayout {
            objectName: "pictureUnseen"
            Layout.fillWidth: true
            Layout.leftMargin: 6
            Layout.rightMargin: 6
            visible: composer.pictureUnseen
            spacing: 6

            Icon {
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 1
                path: Icons.eye
                size: 14
                color: Theme.textSecondary
            }
            UiText {
                Layout.fillWidth: true
                text: qsTrId("model-cant-see-images").arg(composer.modelName)
                color: Theme.textSecondary
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
        }

        Flow {
            Layout.fillWidth: true
            visible: composer.attachments.length > 0
            spacing: 6

            Repeater {
                model: composer.attachments

                delegate: FileChip {
                    required property int index
                    required property var modelData

                    objectName: "attachmentChip"
                    name: modelData.name
                    size: modelData.size
                    url: modelData.url
                    image: modelData.image
                    removable: true
                    onRemoveClicked: composer.removeFile(index)
                }
            }
        }

        Flickable {
            id: flick
            Layout.fillWidth: true
            Layout.leftMargin: 6
            Layout.rightMargin: 6
            Layout.topMargin: 2
            Layout.preferredHeight: Math.min(input.implicitHeight, composer.maxTextHeight)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            T.ScrollBar.vertical: ThinScrollBar { }

            T.TextArea.flickable: T.TextArea {
                id: input
                objectName: "messageInput"
                padding: 0
                // The template has no size of its own: without these the box
                // stays one line high however many lines the text wraps to
                implicitWidth: contentWidth + leftPadding + rightPadding
                implicitHeight: contentHeight + topPadding + bottomPadding
                wrapMode: TextEdit.Wrap
                textFormat: TextEdit.PlainText
                color: Theme.textPrimary
                selectionColor: Theme.accent
                selectedTextColor: Theme.accentText
                font.family: Theme.fontFamily
                font.pixelSize: 14
                placeholderText: composer.codeMode ? qsTrId("code-placeholder") : qsTrId("write-message")
                Accessible.name: qsTrId("message")

                Keys.onPressed: event => {
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                            && !(event.modifiers & Qt.ShiftModifier)) {
                        composer.submit()
                        event.accepted = true
                    }
                }

                // Keep the cursor in view while the text scrolls
                onCursorRectangleChanged: {
                    const top = cursorRectangle.y
                    const bottom = top + cursorRectangle.height
                    if (top < flick.contentY)
                        flick.contentY = top
                    else if (bottom > flick.contentY + flick.height)
                        flick.contentY = bottom - flick.height
                }
            }

            // The template TextArea doesn't draw its placeholder, so draw it here
            UiText {
                width: flick.width
                text: input.placeholderText
                color: Theme.textSecondary
                elide: Text.ElideRight
                visible: input.length === 0 && input.preeditText.length === 0
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            IconButton {
                objectName: "attachButton"
                implicitWidth: 32
                implicitHeight: 32
                iconPath: Icons.attach
                iconSize: 18
                text: qsTrId("attach-files")
                toolTip: text
                onClicked: fileDialog.open()
            }

            Item { Layout.fillWidth: true }

            // The model to chat with: the models downloaded (those that
            // can't chat show, dimmed), and a way to get more. With none
            // downloaded, it opens the list in Settings.
            T.AbstractButton {
                id: modelButton
                objectName: "modelPicker"
                readonly property bool hasModel: composer.modelId !== ""

                Layout.maximumWidth: 240
                implicitWidth: implicitContentWidth + leftPadding + rightPadding
                implicitHeight: 32
                leftPadding: 10
                rightPadding: 8
                text: hasModel ? composer.modelName : qsTrId("choose-model")
                Accessible.name: text

                background: Rectangle {
                    radius: 8
                    color: modelButton.down ? Theme.itemPressed
                         : modelButton.hovered || modelMenu.opened ? Theme.itemHover
                         : "transparent"
                    border.width: modelButton.visualFocus || (Theme.highContrast && modelButton.hovered) ? 2 : 0
                    border.color: modelButton.visualFocus ? Theme.focusRing : Theme.hoverBorder
                }
                contentItem: RowLayout {
                    spacing: 6

                    Icon {
                        visible: modelButton.hasModel && composer.modelSeesImages
                        path: Icons.eye
                        size: 14
                        color: Theme.textSecondary
                    }
                    UiText {
                        Layout.fillWidth: true
                        text: modelButton.text
                        color: modelButton.hasModel ? Theme.textPrimary : Theme.textSecondary
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                    Icon {
                        path: Icons.chevronDown
                        size: 14
                        color: Theme.textSecondary
                        rotation: modelMenu.opened ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: Theme.quick; easing.type: Easing.OutCubic } }
                    }
                }

                onClicked: {
                    composer.models.rescan()
                    const downloaded = composer.models.chatModels
                    if (downloaded.length === 0) {
                        composer.modelsRequested()
                        return
                    }
                    // This mode's models first, then the others that chat, then
                    // those that can't
                    const own = composer.codeMode ? "code" : "chat"
                    const order = model => model.purpose === own ? 0 : model.canChat ? 1 : 2
                    const sorted = downloaded.slice().sort((a, b) => order(a) - order(b))
                    let group = order(sorted[0])
                    modelMenu.entries = sorted.map(model => {
                        const divider = order(model) !== group
                        group = order(model)
                        return {
                            id: model.modelId,
                            text: model.name,
                            iconPath: model.modelId === composer.modelId ? Icons.check : "",
                            detail: !model.canChat ? qsTrId("model-cant-chat")
                                  : model.code && !composer.codeMode ? qsTrId("model-code")
                                  : model.vision ? qsTrId("sees-images") : "",
                            detailIconPath: !model.canChat ? ""
                                          : model.code && !composer.codeMode ? Icons.code
                                          : model.vision ? Icons.eye : "",
                            disabled: !model.canChat,
                            dividerAbove: divider
                        }
                    }).concat([{
                        id: "",
                        text: composer.codeMode && !downloaded.some(model => model.code) ? qsTrId("get-code-model")
                            : downloaded.some(model => model.canChat) ? qsTrId("manage-models")
                            : qsTrId("get-chat-model"),
                        iconPath: Icons.model,
                        dividerAbove: true
                    }])
                    modelMenu.openAbove(modelButton, 0, -6, visualFocus)
                }

                UiMenu {
                    id: modelMenu
                    objectName: "modelMenu"
                    onChosen: id => {
                        if (id === "")
                            composer.modelsRequested()
                        else if (composer.codeMode)
                            composer.models.chooseCode(id)
                        else
                            composer.models.choose(id)
                    }
                }
            }

            IconButton {
                objectName: "micButton"
                implicitWidth: 32
                implicitHeight: 32
                visible: composer.speech.canListen || composer.desktop.canDictate
                iconPath: composer.dictating ? Icons.stop : Icons.mic
                iconSize: 18
                iconColor: composer.dictating ? Theme.accent : Theme.textPrimary
                text: composer.dictating ? qsTrId("stop-dictation") : qsTrId("dictate")
                toolTip: text
                onClicked: composer.toggleDictation()

                // While dictating, a ring that swells with the voice
                Rectangle {
                    anchors.centerIn: parent
                    visible: composer.dictating
                    width: 30 + 10 * composer.speech.level
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: 2
                    border.color: Theme.accent
                    opacity: 0.35 + 0.5 * composer.speech.level
                    Behavior on width { NumberAnimation { duration: 80 } }
                }
            }

            // Send, or voice mode while there is nothing to send; one
            // shrinks away as the other grows in
            Item {
                implicitWidth: 32
                implicitHeight: 32

                IconButton {
                    objectName: "stopButton"
                    anchors.fill: parent
                    filled: true
                    iconPath: Icons.stop
                    text: qsTrId("stop")
                    toolTip: text
                    opacity: composer.busy ? 1 : 0
                    scale: composer.busy ? 1 : 0.5
                    visible: opacity > 0
                    onClicked: composer.stopRequested()

                    Behavior on opacity { NumberAnimation { duration: Theme.quick } }
                    Behavior on scale { NumberAnimation { duration: Theme.moderate; easing.type: Easing.OutBack } }
                }
                IconButton {
                    objectName: "sendButton"
                    anchors.fill: parent
                    filled: true
                    enabled: composer.hasContent
                    iconPath: Icons.send
                    text: qsTrId("send")
                    opacity: composer.showSend && !composer.busy ? 1 : 0
                    scale: composer.showSend && !composer.busy ? 1 : 0.5
                    visible: opacity > 0
                    onClicked: composer.submit()

                    Behavior on opacity { NumberAnimation { duration: Theme.quick } }
                    Behavior on scale { NumberAnimation { duration: Theme.moderate; easing.type: Easing.OutBack } }
                }
                IconButton {
                    objectName: "voiceButton"
                    anchors.fill: parent
                    filled: true
                    iconPath: Icons.voice
                    text: qsTrId("voice-mode")
                    toolTip: text
                    opacity: composer.showSend || composer.busy ? 0 : 1
                    scale: composer.showSend || composer.busy ? 0.5 : 1
                    visible: opacity > 0
                    onClicked: composer.voiceModeRequested()

                    Behavior on opacity { NumberAnimation { duration: Theme.quick } }
                    Behavior on scale { NumberAnimation { duration: Theme.moderate; easing.type: Easing.OutBack } }
                }
            }
        }
    }

    FileDialog {
        id: fileDialog
        title: qsTrId("attach-files")
        fileMode: FileDialog.OpenFiles
        onAccepted: composer.addFiles(selectedFiles)
    }
}
