import QtQuick
import LEVAx

// The LEVAx logo on a rounded black tile. The logo's own background is
// black, so it blends into the tile. Only the middle of the logo is shown,
// so the star stays readable at small sizes, and the visible square is inset
// so its corners stay inside the tile's rounded ones.
Rectangle {
    id: tile

    property url source
    property real size: 32

    width: size
    height: size
    radius: size * 0.225
    color: "#000000"
    border.width: Theme.dark ? 1 : 0  // keeps the edge visible on a dark background
    border.color: "#26ffffff"

    Item {
        anchors.centerIn: parent
        width: tile.size * 0.86
        height: width
        clip: true

        Image {
            anchors.centerIn: parent
            width: parent.width / 0.75  // show the middle 75% of the logo
            height: width
            source: tile.source
            sourceSize: Qt.size(width * Screen.devicePixelRatio, height * Screen.devicePixelRatio)
            fillMode: Image.PreserveAspectFit
            smooth: true
        }
    }
}
