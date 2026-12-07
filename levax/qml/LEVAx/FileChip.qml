import QtQuick
import QtQuick.Templates as T
import LEVAx

// A file attached to a message: a small picture or a file icon, the name
// and the size. Clicking opens the file. While the message is being
// written, a × button takes the file off it.
T.AbstractButton {
    id: chip

    property string name
    property real size
    property url url
    property bool image: false
    property bool removable: false
    signal removeClicked()

    implicitWidth: Math.min(240, 58 + Math.max(nameText.implicitWidth, sizeText.implicitWidth)
                                 + (removable ? 30 : 12))
    implicitHeight: 48
    text: name
    Accessible.name: name

    onClicked: Qt.openUrlExternally(url)

    background: Rectangle {
        radius: 8
        color: chip.hovered ? Theme.itemHover : "transparent"
        border.width: chip.visualFocus ? 2 : 1
        border.color: chip.visualFocus ? Theme.focusRing : Theme.controlBorder
    }

    contentItem: Item {
        Rectangle {
            id: thumbnail
            anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
            width: 36
            height: 36
            radius: 6
            color: Theme.bubbleBackground

            Icon {
                anchors.centerIn: parent
                visible: !chip.image
                path: Icons.file
                size: 18
                color: Theme.textSecondary
            }
            RoundedImage {
                anchors.fill: parent
                visible: chip.image
                source: chip.image ? chip.url : ""
                radius: 6
            }
        }

        UiText {
            id: nameText
            anchors {
                left: thumbnail.right
                leftMargin: 10
                right: removeButton.visible ? removeButton.left : parent.right
                rightMargin: 8
                top: thumbnail.top
            }
            text: chip.name
            font.pixelSize: 13
            elide: Text.ElideMiddle
        }
        UiText {
            id: sizeText
            anchors {
                left: nameText.left
                right: nameText.right
                bottom: thumbnail.bottom
            }
            text: Qt.locale().formattedDataSize(chip.size, 1, Locale.DataSizeSIFormat)
            color: Theme.textSecondary
            font.pixelSize: 11
            elide: Text.ElideRight
        }

        IconButton {
            id: removeButton
            objectName: "removeAttachment"
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            width: 22
            height: 22
            visible: chip.removable
            iconPath: Icons.close
            iconSize: 14
            text: qsTrId("remove-attachment").arg(chip.name)
            onClicked: chip.removeClicked()
        }
    }
}
