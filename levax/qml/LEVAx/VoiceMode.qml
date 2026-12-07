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
    property string waiting: ""  // said while a reply was still stopping
    // Why voice mode can't start: "listen" (no Speech to Text), "model"
    // (no chat model), or ""
    readonly property string missing: !speech.canListen ? "listen" : models.currentModel === "" ? "model" : ""
    readonly property bool thinking: assistant.busy && !speech.speaking
    readonly property string status: {
        if (missing === "listen") return qsTrId("voice-needs-listen")
        if (missing === "model") return qsTrId("reply-needs-model")
        if (speech.problem === "microphone") return qsTrId("voice-microphone-problem")
        if (muted) return qsTrId("voice-muted")
        if (speech.speaking) return qsTrId("voice-speaking")
        if (thinking || speech.transcribing) return qsTrId("voice-thinking")
        return qsTrId("voice-listening")
    }

    function start() {
        muted = false
        aurora.restart()
        if (missing !== "")
            return
        speech.prepare()
        speech.startListening("conversation")
    }

    function end() {
        waiting = ""
        speech.stopListening()
        speech.stopSpeaking()
        muted = false
        ended()
    }

    // Back to listening, unless muted or still busy
    function listenAgain() {
        if (visible && !muted && !assistant.busy && !speech.speaking)
            speech.pauseListening(false)
    }

    function interrupt() {
        speech.stopSpeaking()
        assistant.stop()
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
            if (voice.assistant.busy) {
                // Once the reply stops, so the chat stays in order
                voice.waiting = text
                voice.assistant.stop()
                return
            }
            voice.chatStore.sendMessage(text, [])
            voice.assistant.reply(true)
        }
        function onFinishedSpeaking() {
            voice.listenAgain()
        }
        // The user talked over LEVAx: it stopped speaking, and is listening
        function onInterrupted() {
            voice.assistant.stop()
        }
    }
    Connections {
        target: voice.assistant
        enabled: voice.visible
        function onPiece(text) {
            voice.speech.feed(text)
        }
        function onFinished(complete) {
            voice.speech.finish()
            if (voice.waiting !== "") {
                const text = voice.waiting
                voice.waiting = ""
                voice.chatStore.sendMessage(text, [])
                voice.assistant.reply(true)
                return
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
