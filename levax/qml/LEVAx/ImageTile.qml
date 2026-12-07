import QtQuick
import QtQuick.Templates as T
import LEVAx

// A picture sent in a chat, shown small. Clicking opens it in the
// computer's picture viewer.
T.AbstractButton {
    id: tile

    property url url

    implicitWidth: 200
    implicitHeight: 150
    Accessible.name: text

    onClicked: Qt.openUrlExternally(url)

    background: Rectangle {
        radius: 10
        color: Theme.bubbleBackground  // until the picture has loaded
    }

    contentItem: Item {
        RoundedImage {
            anchors.fill: parent
            source: tile.url
            radius: 10
            opacity: tile.down ? 0.85 : 1
        }

        // Outline over the picture
        Rectangle {
            anchors.fill: parent
            radius: 10
            color: "transparent"
            border.width: tile.visualFocus ? 2 : 1
            border.color: tile.visualFocus ? Theme.focusRing
                        : tile.hovered ? Theme.textSecondary
                        : Theme.controlBorder
        }
    }
}
