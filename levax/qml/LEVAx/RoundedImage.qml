import QtQuick
import QtQuick.Effects

// A picture cropped to fill a rectangle with rounded corners. It loads in
// the background, at the size it is shown.
Item {
    id: root

    property url source
    property real radius: 8

    Image {
        id: picture
        anchors.fill: parent
        source: root.source
        sourceSize: Qt.size(root.width * Screen.devicePixelRatio, root.height * Screen.devicePixelRatio)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
    }

    Item {
        id: mask
        anchors.fill: parent
        layer.enabled: true
        visible: false

        Rectangle {
            anchors.fill: parent
            radius: root.radius
        }
    }

    MultiEffect {
        anchors.fill: parent
        source: picture
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }
}
