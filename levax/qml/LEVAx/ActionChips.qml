import QtQuick
import LEVAx

// What a reply did on the Mac with the Mac control plugin, as small labels
// above it, such as "Opened Safari"
Flow {
    id: chips

    property var actions: []  // of {kind, detail}

    spacing: 6
    visible: actions.length > 0

    function textOf(kind, detail) {
        switch (kind) {
        case "opened": return qsTrId("action-opened").arg(detail)
        case "quit": return qsTrId("action-quit").arg(detail)
        case "apps": return qsTrId("action-apps")
        case "searched": return qsTrId("action-searched").arg(detail)
        case "found": return qsTrId("action-found").arg(detail)
        case "volume": return qsTrId("action-volume").arg(detail)
        case "muted": return qsTrId("action-muted")
        case "unmuted": return qsTrId("action-unmuted")
        case "play": return qsTrId("action-play")
        case "pause": return qsTrId("action-pause")
        case "next": return qsTrId("action-next")
        case "previous": return qsTrId("action-previous")
        case "status": return qsTrId("action-status")
        case "screenshot": return qsTrId("action-screenshot")
        case "dark-on": return qsTrId("action-dark-on")
        case "dark-off": return qsTrId("action-dark-off")
        case "timer": return qsTrId("action-timer").arg(detail)
        case "screen-off": return qsTrId("action-screen-off")
        }
        return detail
    }

    Repeater {
        model: chips.actions

        delegate: Rectangle {
            id: chip
            required property var modelData

            objectName: "action-" + modelData.kind
            implicitWidth: chipRow.implicitWidth + 22
            implicitHeight: 28
            radius: 14
            color: Theme.bubbleBackground
            border.color: Theme.bubbleBorder

            Row {
                id: chipRow
                anchors.centerIn: parent
                spacing: 6

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    path: Icons.check
                    size: 14
                    color: Theme.textSecondary
                }
                UiText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, chips.width - 50)
                    text: chips.textOf(chip.modelData.kind, chip.modelData.detail)
                    color: Theme.textSecondary
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
            }
        }
    }
}
