pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Templates as T
import LEVAx

// The open chat: its name (click to rename), the project it is in, its
// messages, LEVAx's replies (as they are written), and the box to write in,
// or voice mode in its place. Before the first message it shows the LEVAx
// logo. Files dropped anywhere on the page are attached to the message
// being written.
Item {
    id: page

    required property var main       // Main.qml
    required property var chatStore  // chats.ChatStore
    required property var desktop    // desktop.Desktop
    required property var models     // models.ModelManager
    required property var assistant  // assistant.Assistant, which replies
    required property var speech     // voice.Speech, which reads replies aloud
    required property url logoSource

    // Messages and the composer share one centred column, at most this wide
    readonly property real columnWidth: Math.min(width - 48, 720)
    readonly property string chatId: chatStore.currentChatId
    readonly property bool codeMode: chatStore.mode === "code"  // in Code mode: chats about writing code
    // The model chosen for this chat; a reply by another says which
    readonly property string chosenModel: codeMode ? models.codeModel : models.currentModel
    // The time now, while LEVAx thinks, to count how long it does
    property real now: 0

    Timer {
        interval: 100  // the stopwatch shows tenths of a second
        repeat: true
        triggeredOnStart: true
        running: page.replying && page.assistant.thinking || page.waiting
        onTriggered: page.now = Date.now()
    }
    // LEVAx is replying in this chat
    readonly property bool replying: assistant.busy && assistant.chatId === chatId && chatId !== ""
    // This chat waits for its reply while LEVAx writes one in another
    readonly property bool waiting: chatId !== "" && assistant.waiting[chatId] !== undefined
    // Why the latest reply in this chat didn't come, if it didn't: {kind, model, seconds}
    readonly property var failure: replying || waiting ? undefined : assistant.errors[chatId]
    readonly property string problem: failure ? failure.kind : ""
    readonly property string problemText: {
        switch (problem) {
        case "": return ""
        case "noModel": return qsTrId("reply-needs-model")
        case "empty": return qsTrId("reply-empty")
        case "memory": return qsTrId("reply-no-memory")
        case "missing": return qsTrId("reply-model-missing").arg(models.nameOf(failure.model))
        case "engine": return qsTrId("reply-engine-stopped")
        case "timeout": return qsTrId("reply-timeout")
        case "tooLong": return qsTrId("reply-too-long")
        default: return qsTrId("reply-failed")
        }
    }
    property bool voiceActive: false
    // How much of the chat's bottom voice mode covers: the messages run on
    // behind it, blurred
    readonly property real voiceRoom: voiceActive ? voiceMode.height : 0
    onVoiceRoomChanged: {
        if (messageList.following)
            Qt.callLater(messageList.positionViewAtEnd)
    }
    property real readingTime: -1  // the reply being read aloud, by its time

    function send(text, files) {
        messageList.following = true  // to see the message just sent
        chatStore.sendMessage(text, files)
        assistant.reply(false)
    }

    function readAloud(time, text) {
        if (readingTime === time && speech.speaking) {
            speech.stopSpeaking()
            return
        }
        readingTime = time
        speech.speak(text)
    }

    Connections {
        target: page.speech
        function onChanged() {
            if (!page.speech.speaking && !page.voiceActive)
                page.readingTime = -1
        }
    }

    function focusComposer() {
        composer.focusInput()
    }

    // Glides down to the latest message. From far up, it first jumps to a
    // screen or so above it, so the glide stays short and smooth.
    function scrollToLatest() {
        toLatest.stop()
        const end = messageList.originY + messageList.contentHeight - messageList.height
        if (end - messageList.contentY > messageList.height * 2)
            messageList.contentY = end - messageList.height * 1.2
        toLatest.from = messageList.contentY
        toLatest.to = end
        toLatest.start()
    }

    onChatIdChanged: {
        chatIn.restart()
        messageList.following = true
        Qt.callLater(messageList.positionViewAtEnd)
    }

    RowLayout {
        id: header
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            leftMargin: Math.max(16, page.main.pageInset)  // room for the sidebar button while it's hidden
            rightMargin: 16
        }
        height: 44
        spacing: 0

        HeaderButton {
            id: projectButton
            objectName: "chatProject"
            Layout.maximumWidth: header.width * 0.4
            visible: page.chatStore.currentProjectId !== ""
            text: page.chatStore.currentProjectName
            iconPath: Icons.projects
            textColor: Theme.textSecondary
            strong: false
            onClicked: page.main.openProject(page.chatStore.currentProjectId)
        }
        UiText {
            visible: projectButton.visible
            text: "/"
            color: Theme.textSecondary
            font.pixelSize: 15
        }
        HeaderButton {
            objectName: "chatTitle"
            Layout.maximumWidth: header.width - (projectButton.visible ? projectButton.width + 12 : 0)
            text: page.chatStore.currentTitle !== "" ? page.chatStore.currentTitle : qsTrId("new-chat")
            enabled: page.chatId !== ""
            toolTip: enabled ? qsTrId("rename") : ""
            onClicked: page.main.renameChat(page.chatId, page.chatStore.currentTitle)
        }
        Item { Layout.fillWidth: true }
    }

    // The messages, or the logo until there are some; fades in when
    // another chat opens
    Item {
        id: chatBody
        anchors {
            left: parent.left
            right: parent.right
            top: header.bottom
            bottom: page.voiceActive ? parent.bottom : composer.top
            bottomMargin: page.voiceActive ? 0 : 8
        }
        transform: Translate { id: chatShift }

        ParallelAnimation {
            id: chatIn
            NumberAnimation { target: chatBody; property: "opacity"; from: 0; to: 1; duration: Theme.moderate }
            NumberAnimation {
                target: chatShift
                property: "y"
                from: 10
                to: 0
                duration: Theme.moderate
                easing.type: Easing.OutCubic
            }
        }

        ListView {
            id: messageList
            objectName: "messageList"
            anchors.fill: parent
            clip: true
            spacing: 12
            topMargin: 12
            bottomMargin: 12
            boundsBehavior: Flickable.OvershootBounds  // springs back at the ends, as on macOS
            model: page.chatStore.messages
            // Messages just out of sight are made ahead, so scrolling stays smooth
            cacheBuffer: 1200
            T.ScrollBar.vertical: ThinScrollBar { id: messageScroll }

            // How far below the view the latest message is, in pixels
            // (0 where positionViewAtEnd() leaves it)
            readonly property real belowView: originY + contentHeight - contentY - height

            // Whether the view keeps to the latest message. It does until the
            // user scrolls up, and again once they are back at the bottom.
            property bool following: true
            readonly property bool userScrolling: moving || messageScroll.pressed
            // Only the user's own scrolling counts: the list also moves by
            // itself while it lays messages out
            onContentYChanged: {
                if (userScrolling)
                    following = belowView < 2
            }

            // A new message, a reply being written, or one laid out again (it
            // grows a little once styled) can leave the latest text out of
            // sight: bring it back, unless the user is reading further up.
            // Messages made above the view as the user scrolls up grow the
            // content too, but not below the view: those are left alone.
            // A reply being written grows a line or two at a time: the view
            // glides after it rather than jumping.
            function keepLatestInView() {
                if (!following || userScrolling || belowView <= 1)
                    return
                if (page.replying && belowView < height / 2) {
                    followGlide.stop()
                    followGlide.from = contentY
                    followGlide.to = originY + contentHeight - height
                    followGlide.start()
                } else {
                    followGlide.stop()
                    positionViewAtEnd()
                }
            }
            onCountChanged: Qt.callLater(keepLatestInView)
            onContentHeightChanged: Qt.callLater(keepLatestInView)
            // The user's own scrolling wins
            onUserScrollingChanged: {
                if (userScrolling)
                    followGlide.stop()
            }

            NumberAnimation {
                id: followGlide
                target: messageList
                property: "contentY"
                duration: 200
                easing.type: Easing.OutCubic
            }

            NumberAnimation {
                id: toLatest
                target: messageList
                property: "contentY"
                duration: 380
                easing.type: Easing.OutCubic
                // The heights of messages not made yet are guesses: settle exactly
                onFinished: {
                    messageList.following = true
                    messageList.positionViewAtEnd()
                }
            }

            // The reply being written, or why there is none. In voice mode it
            // also makes room for the light, so the latest message ends where
            // the light starts (positionViewAtEnd() goes by the footer, not
            // bottomMargin).
            footer: Item {
                width: messageList.width
                height: (page.replying || page.waiting || page.problem !== ""
                         ? footerColumn.implicitHeight + 12 : 0) + Math.max(0, page.voiceRoom - 12)

                Column {
                    id: footerColumn
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 12 }
                    width: page.columnWidth
                    spacing: 8

                    // Thinking: a wave round a lattice of dots and a stopwatch,
                    // which turn into a check when the words come (or a cross).
                    // Waiting for its turn counts as thinking.
                    ThinkingLattice {
                        objectName: "thinkingLattice"
                        x: LayoutMirroring.enabled ? parent.width - width : 0  // where the reply starts
                        visible: page.replying || page.waiting || page.problem !== "" && page.problem !== "noModel"
                        status: page.replying ? (page.assistant.thinking ? "working" : "done")
                                : page.waiting ? "working" : "error"
                        seconds: page.waiting ? Math.max(0, (page.now - page.assistant.waiting[page.chatId]) / 1000)
                                 : page.replying && page.assistant.thinking
                                 ? Math.max(0, (page.now - page.assistant.startedAt) / 1000)
                                 : page.replying ? page.assistant.thought
                                 : page.failure ? page.failure.seconds : 0
                    }
                    ActionChips {
                        width: parent.width
                        actions: page.replying ? page.assistant.actions : []
                    }
                    ReplyText {
                        width: parent.width
                        visible: page.replying && page.assistant.text !== ""
                        markdown: page.assistant.text
                    }
                    UiText {
                        objectName: "replyingModel"
                        width: parent.width
                        visible: page.replying && page.assistant.model !== "" && page.assistant.model !== page.chosenModel
                        text: qsTrId("answered-by").arg(page.models.nameOf(page.assistant.model))
                        color: Theme.textSecondary
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                    RowLayout {
                        width: parent.width
                        visible: page.problem !== "" && !page.waiting
                        spacing: 12

                        UiText {
                            objectName: "replyProblem"
                            Layout.fillWidth: true
                            text: page.problemText
                            color: Theme.textSecondary
                            wrapMode: Text.Wrap
                        }
                        UiButton {
                            objectName: "replyProblemButton"
                            text: page.problem === "noModel" ? qsTrId("manage-models") : qsTrId("try-again")
                            onClicked: {
                                if (page.problem === "noModel")
                                    page.main.openModels()
                                else
                                    page.assistant.retry()
                            }
                        }
                    }
                }
            }

            // Your messages, on the right (on the left in right-to-left
            // languages): pictures and files, then the text. LEVAx's
            // replies, across the column, with Copy and Read Aloud.
            delegate: Item {
                id: message

                required property string role
                required property string text
                required property real time
                required property var attachments
                required property var actions
                required property string replyModel
                required property real thought
                readonly property bool fromLevax: role === "assistant"
                readonly property var files: attachments
                readonly property var pictures: files.filter(file => file.image)
                readonly property var otherFiles: files.filter(file => !file.image)

                width: messageList.width
                implicitHeight: fromLevax ? reply.implicitHeight : content.implicitHeight

                Column {
                    id: reply
                    objectName: "reply"
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: page.columnWidth
                    visible: message.fromLevax
                    spacing: 4

                    // How long it thought: the check the lattice turned into
                    ThinkingLattice {
                        objectName: "thoughtFor"
                        x: LayoutMirroring.enabled ? parent.width - width : 0
                        visible: message.fromLevax && message.thought > 0
                        bottomPadding: 4  // as far from the reply as while it was written
                        status: "done"
                        running: false
                        seconds: message.thought
                    }
                    ActionChips {
                        width: parent.width
                        bottomPadding: 4
                        actions: message.fromLevax ? message.actions : []
                    }
                    ReplyText {
                        width: parent.width
                        visible: text !== ""
                        markdown: message.fromLevax ? message.text : ""
                    }
                    Row {
                        // The first icon lines up with the text above
                        x: LayoutMirroring.enabled ? parent.width - width + 7 : -7
                        spacing: 2

                        IconButton {
                            objectName: "copyReply"
                            implicitWidth: 28
                            implicitHeight: 28
                            iconPath: copied.running ? Icons.check : Icons.copy
                            iconSize: 15
                            iconColor: Theme.textSecondary
                            text: qsTrId("copy")
                            toolTip: text
                            onClicked: {
                                page.desktop.copyText(message.text)
                                copied.restart()
                            }
                            Timer { id: copied; interval: 1500 }
                        }
                        IconButton {
                            objectName: "readAloud"
                            readonly property bool reading: page.readingTime === message.time && page.speech.speaking
                            implicitWidth: 28
                            implicitHeight: 28
                            visible: page.speech.canSpeak
                            iconPath: reading ? Icons.stop : Icons.speaker
                            iconSize: 15
                            iconColor: reading ? Theme.textPrimary : Theme.textSecondary
                            text: reading ? qsTrId("stop-reading") : qsTrId("read-aloud")
                            toolTip: text
                            onClicked: page.readAloud(message.time, message.text)
                        }
                        // Which model answered, if not the one chosen
                        UiText {
                            objectName: "replyInfo"
                            anchors.verticalCenter: parent.verticalCenter
                            leftPadding: 6
                            rightPadding: 6
                            visible: text !== ""
                            text: message.fromLevax && message.replyModel !== "" && message.replyModel !== page.chosenModel
                                  ? qsTrId("answered-by").arg(page.models.nameOf(message.replyModel)) : ""
                            color: Theme.textSecondary
                            font.pixelSize: 12
                        }
                    }
                }

                Column {
                    id: content
                    visible: !message.fromLevax
                    anchors {
                        right: parent.right
                        rightMargin: Math.max(0, (message.width - page.columnWidth) / 2)
                    }
                    width: page.columnWidth * 0.8
                    spacing: 6

                    Flow {
                        width: parent.width
                        layoutDirection: Qt.RightToLeft
                        spacing: 6
                        visible: message.files.length > 0

                        Repeater {
                            model: message.pictures

                            delegate: ImageTile {
                                required property var modelData
                                url: modelData.url
                                text: modelData.name
                            }
                        }
                        Repeater {
                            model: message.otherFiles

                            delegate: FileChip {
                                required property var modelData
                                name: modelData.name
                                size: modelData.size
                                url: modelData.url
                            }
                        }
                    }

                    Rectangle {
                        anchors.right: parent.right
                        visible: message.text !== ""
                        width: messageText.width + 28
                        height: messageText.height + 20
                        radius: 12
                        color: Theme.bubbleBackground
                        border.color: Theme.bubbleBorder

                        TextEdit {
                            id: messageText
                            anchors { left: parent.left; leftMargin: 14; top: parent.top; topMargin: 10 }
                            width: Math.min(implicitWidth, content.width - 28)
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.Wrap
                            textFormat: TextEdit.PlainText
                            text: message.text
                            color: Theme.textPrimary
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.accentText
                            font.family: Theme.fontFamily
                            font.pixelSize: 14
                        }
                    }
                }
            }
        }

        // Back to the latest message, once the user has scrolled up a way
        T.AbstractButton {
            id: latestButton
            objectName: "jumpToLatest"
            readonly property bool wanted: messageList.count > 0 && messageList.belowView > 160

            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 10 + page.voiceRoom }
            implicitWidth: 36
            implicitHeight: 36
            opacity: wanted ? 1 : 0
            scale: wanted ? 1 : 0.8
            visible: opacity > 0
            enabled: wanted
            text: qsTrId("jump-to-latest")
            Accessible.name: text
            onClicked: page.scrollToLatest()

            Behavior on opacity { NumberAnimation { duration: Theme.quick } }
            Behavior on scale { NumberAnimation { duration: Theme.moderate; easing.type: Easing.OutCubic } }

            background: Rectangle {
                radius: width / 2
                color: Theme.popupBackground
                border.width: latestButton.visualFocus ? 2 : 1
                border.color: latestButton.visualFocus ? Theme.focusRing : Theme.popupBorder

                // Darkens or lightens it under the pointer
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: latestButton.down ? Theme.itemPressed : latestButton.hovered ? Theme.itemHover : "transparent"
                }
            }
            contentItem: Item {
                Icon {
                    anchors.centerIn: parent
                    path: Icons.arrowDown
                    size: 18
                    color: Theme.textPrimary
                }
            }

            Loader {
                active: latestButton.hovered
                sourceComponent: UiToolTip {
                    parent: latestButton
                    y: -height - 6  // above it: the box to write in is below
                    text: latestButton.text
                    visible: true
                }
            }
        }

        // Until the first message
        ColumnLayout {
            objectName: "emptyState"
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -page.voiceRoom / 2
            width: page.columnWidth
            visible: messageList.count === 0
            spacing: 0

            LogoTile {
                objectName: "emptyLogo"
                Layout.alignment: Qt.AlignHCenter
                source: page.logoSource
                size: 88
            }
            UiText {
                Layout.fillWidth: true
                Layout.topMargin: 20
                horizontalAlignment: Text.AlignHCenter
                text: page.codeMode ? qsTrId("code-empty-title") : qsTrId("start-new-chat")
                font.pixelSize: 22
                font.weight: Font.DemiBold
                wrapMode: Text.Wrap
            }
            UiText {
                Layout.fillWidth: true
                Layout.topMargin: 6
                horizontalAlignment: Text.AlignHCenter
                text: page.codeMode ? qsTrId("code-empty-text") : qsTrId("chats-saved-locally")
                color: Theme.textSecondary
                wrapMode: Text.Wrap
            }
        }
    }

    Composer {
        id: composer
        objectName: "composer"
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 20 }
        width: page.columnWidth
        chatStore: page.chatStore
        desktop: page.desktop
        models: page.models
        speech: page.speech
        codeMode: page.codeMode
        busy: page.replying || page.waiting  // Stop stops the reply, or its wait
        visible: !page.voiceActive
        onSend: (text, files) => page.send(text, files)
        onStopRequested: page.assistant.stop()
        onModelsRequested: page.main.openModels()
        onVoiceModeRequested: {
            page.voiceActive = true
            voiceMode.start()
        }
    }

    // In voice mode the chat runs on behind the light, as if through frosted
    // glass: the text fades out at its top edge and shows through blurred
    Item {
        id: voiceBackdrop
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: voiceMode.height
        visible: page.voiceActive

        readonly property real fade: 44  // how tall the soft top edge is
        readonly property real above: 24 // blurred from a little higher, for a soft edge

        // Hides the sharp text...
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(Theme.layerSolid, 0) }
                GradientStop { position: voiceBackdrop.fade / voiceBackdrop.height; color: Theme.layerSolid }
            }
        }
        // ...and shows it again, blurred
        ShaderEffectSource {
            id: textBehind
            sourceItem: page.voiceActive ? chatBody : null
            sourceRect: Qt.rect(0, chatBody.height - voiceBackdrop.height - voiceBackdrop.above,
                                chatBody.width, voiceBackdrop.height + voiceBackdrop.above)
            visible: false
        }
        Rectangle {
            id: blurMask
            width: textBehind.width
            height: textBehind.height
            visible: false
            layer.enabled: true
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop {
                    position: (voiceBackdrop.above + voiceBackdrop.fade) / blurMask.height
                    color: "black"
                }
            }
        }
        MultiEffect {
            objectName: "voiceBlur"
            y: -voiceBackdrop.above
            width: parent.width
            height: parent.height + voiceBackdrop.above
            source: textBehind
            autoPaddingEnabled: false
            blurEnabled: true
            blur: 1
            blurMax: 40
            opacity: Theme.dark ? 0.75 : 0.6
            maskEnabled: true
            maskSource: blurMask
            maskSpreadAtMin: 1
        }
    }

    // Voice mode, in place of the box to write in
    VoiceMode {
        id: voiceMode
        objectName: "voiceMode"
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        visible: page.voiceActive
        chatStore: page.chatStore
        assistant: page.assistant
        speech: page.speech
        models: page.models
        onEnded: {
            page.voiceActive = false
            Qt.callLater(page.focusComposer)
        }
        onPluginsRequested: page.main.openPlugins()
        onModelsRequested: page.main.openModels()
    }

    DropArea {
        id: dropArea
        anchors.fill: parent
        onEntered: drag => drag.accepted = drag.hasUrls
        onDropped: drop => {
            if (!drop.hasUrls)
                return
            composer.addFiles(drop.urls)
            drop.accept(Qt.CopyAction)
        }
    }

    Rectangle {
        anchors { fill: parent; margins: 12 }
        visible: dropArea.containsDrag
        radius: 12
        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.08)
        border.width: 2
        border.color: Theme.accent

        UiText {
            anchors.centerIn: parent
            text: qsTrId("drop-files")
            font.pixelSize: 16
            font.weight: Font.DemiBold
        }
    }
}
