pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import LEVAx

// Voice mode: a spoken conversation, at the bottom of the chat in place of
// the box to write in. LEVAx listens; when the user pauses, what they said
// goes into the chat as a message, and LEVAx replies, aloud as it writes.
// Then it listens again. Light rises from the bottom and follows the voice
// being heard: the user's while LEVAx listens, its own while it speaks.
// The chat runs on behind it, blurred (ChatPage draws that), and shows
// faintly through the light. Talking over LEVAx, or clicking while it
// thinks or speaks, interrupts it.
Item {
    id: voice

    required property var chatStore  // chats.ChatStore
    required property var assistant  // assistant.Assistant
    required property var speech     // voice.Speech
    required property var models     // models.ModelManager
    signal ended()
    signal pluginsRequested()  // to get Speech to Text
    signal modelsRequested()   // to get a chat model

    property bool muted: false
    property string waiting: ""      // said while a reply in the same chat was still stopping
    property string replyChat: ""    // the chat voice mode's latest words went to
    property string failure: ""      // why the reply to them didn't come (assistant.error), if it didn't
    // Why voice mode can't start: "listen" (no Speech to Text), "model"
    // (no chat model), or ""
    readonly property string missing: !speech.canListen ? "listen" : models.currentModel === "" ? "model" : ""
    // The reply to what the user said is being written, or waits its turn
    readonly property bool replyPending: replyChat !== ""
                                         && (assistant.busy && assistant.chatId === replyChat
                                             || assistant.waiting[replyChat] !== undefined)
    readonly property bool thinking: (replyPending || waiting !== "") && !speech.speaking
    readonly property string failureText: {
        switch (failure) {
        case "": return ""
        case "empty": return qsTrId("reply-empty")
        case "memory": return qsTrId("reply-no-memory")
        case "missing": return qsTrId("reply-model-missing").arg(models.nameOf(assistant.model))
        case "engine": return qsTrId("reply-engine-stopped")
        case "timeout": return qsTrId("reply-timeout")
        case "tooLong": return qsTrId("reply-too-long")
        case "noModel": return qsTrId("reply-needs-model")
        default: return qsTrId("reply-failed")
        }
    }
    readonly property string status: {
        if (missing === "listen") return qsTrId("voice-needs-listen")
        if (missing === "model") return qsTrId("reply-needs-model")
        if (speech.problem === "noMicrophone") return qsTrId("voice-no-microphone")
        if (speech.problem === "microphone") return qsTrId("voice-microphone-problem")
        if (muted) return qsTrId("voice-muted")
        if (failureText !== "" && !speech.hearingVoice && !thinking) return failureText
        if (speech.speaking) return qsTrId("voice-speaking")
        if (thinking || speech.transcribing) return qsTrId("voice-thinking")
        return qsTrId("voice-listening")
    }

    function start() {
        muted = false
        failure = ""
        aurora.restart()
        if (missing !== "")
            return
        speech.prepare()
        speech.startListening("conversation")
    }

    function end() {
        waiting = ""
        failure = ""
        replyChat = ""
        speech.stopListening()
        speech.stopSpeaking()
        muted = false
        ended()
    }

    // What the user said goes into the chat, and LEVAx replies, aloud
    function send(text) {
        chatStore.sendMessage(text, [])
        replyChat = chatStore.currentChatId
        assistant.reply(true)
    }

    // Back to listening, unless muted or still busy with the reply
    function listenAgain() {
        if (visible && !muted && !replyPending && waiting === "" && !speech.speaking)
            speech.pauseListening(false)
    }

    function interrupt() {
        speech.stopSpeaking()
        assistant.stopChat(replyChat)
        listenAgain()
    }

    function setMuted(value) {
        muted = value
        if (value)
            speech.pauseListening(true)
        else
            listenAgain()
    }

    implicitHeight: 220

    Connections {
        target: voice.speech
        enabled: voice.visible
        function onHeard(text) {
            voice.speech.pauseListening(true)
            voice.failure = ""
            if (voice.assistant.busy && voice.assistant.chatId === voice.chatStore.currentChatId) {
                // Once the reply stops, so the chat stays in order
                voice.waiting = text
                voice.assistant.stop()
                return
            }
            voice.send(text)
        }
        function onFinishedSpeaking() {
            voice.listenAgain()
        }
        // The user talked over LEVAx: it stopped speaking, and is listening
        function onInterrupted() {
            voice.assistant.stopChat(voice.replyChat)
        }
    }
    Connections {
        target: voice.assistant
        enabled: voice.visible
        // Only the reply to what was said here is read aloud, not one
        // written meanwhile in another chat
        function onPiece(text) {
            if (voice.assistant.chatId === voice.replyChat)
                voice.speech.feed(text)
        }
        function onFinished(complete) {
            if (voice.waiting !== "") {
                const text = voice.waiting
                voice.waiting = ""
                voice.speech.stopSpeaking()  // nothing more of the reply stopped
                voice.send(text)
                return
            }
            if (voice.assistant.chatId === voice.replyChat) {
                voice.speech.finish()
                if (!complete && voice.assistant.error !== "") {
                    // Say why there is no reply, rather than nothing
                    voice.failure = voice.assistant.error
                    if (voice.speech.canSpeak && !voice.muted)
                        voice.speech.speak(voice.failureText)
                }
            }
            voice.listenAgain()
        }
    }
    // Something it needed came: start
    onMissingChanged: {
        if (visible && missing === "" && speech.listenMode === "")
            start()
    }

    Aurora {
        id: aurora
        objectName: "voiceAurora"
        anchors.fill: parent
        fromBottom: true
        colorStops: Theme.dark ? ["#464646", "#ffffff", "#464646"] : ["#9a9a9a", "#141418", "#9a9a9a"]
        anchors.topMargin: 72
        opacity: 0.85  // the blurred chat shows through
        reach: voice.muted || voice.missing !== "" ? 0.12 : voice.thinking ? 0.24 : 0.3
        levelReach: 0.34
        speed: voice.thinking ? 1.6 : 1
        brightness: voice.muted ? 0.5 : 1
        level: voice.speech.speaking || voice.speech.listening ? voice.speech.level : 0
        Behavior on reach { NumberAnimation { duration: 600; easing.type: Easing.InOutSine } }
        Behavior on brightness { NumberAnimation { duration: 400 } }
    }

    // Clicking interrupts LEVAx while it thinks or speaks
    MouseArea {
        anchors.fill: parent
        enabled: voice.speech.speaking || voice.thinking
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: voice.interrupt()
    }

    // What is happening, above the light
    ColumnLayout {
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 38 }
        width: Math.min(parent.width - 48, 520)
        spacing: 4

        UiText {
            objectName: "voiceStatus"
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: voice.status
            font.pixelSize: voice.missing === "" ? 16 : 14
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
        }
        UiText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            opacity: voice.speech.speaking || voice.thinking ? 1 : 0
            text: qsTrId("voice-interrupt-hint")
            color: Theme.textSecondary
            font.pixelSize: 12
            Behavior on opacity { NumberAnimation { duration: Theme.moderate } }
        }
    }

    RowLayout {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 22 }
        spacing: 14

        UiButton {
            objectName: "voiceGetMissing"
            visible: voice.missing !== ""
            accent: true
            text: voice.missing === "listen" ? qsTrId("open-plugins") : qsTrId("manage-models")
            onClicked: voice.missing === "listen" ? voice.pluginsRequested() : voice.modelsRequested()
        }
        RoundButton {
            objectName: "voiceMute"
            visible: voice.missing === ""
            iconPath: voice.muted ? Icons.micOff : Icons.mic
            text: voice.muted ? qsTrId("unmute") : qsTrId("mute")
            lit: voice.muted
            onClicked: voice.setMuted(!voice.muted)
        }
        RoundButton {
            objectName: "voiceEnd"
            iconPath: Icons.close
            text: qsTrId("end-voice-mode")
            onClicked: voice.end()
        }
    }

    // A round button for voice mode, its name in a tooltip
    component RoundButton: IconButton {
        id: round
        property bool lit: false
        implicitWidth: 48
        implicitHeight: 48
        iconSize: 20
        iconColor: lit ? Theme.windowBackground : Theme.textPrimary
        toolTip: text
        background: Rectangle {
            radius: width / 2
            color: round.lit ? Theme.textPrimary
                 : round.down ? Theme.itemSelected
                 : Theme.controlBackground
            border.width: round.visualFocus ? 2 : 1
            border.color: round.visualFocus ? Theme.focusRing : Theme.controlBorder
            opacity: round.hovered || round.lit ? 1 : 0.9
        }
    }
}
