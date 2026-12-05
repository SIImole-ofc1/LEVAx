import QtQuick
import LEVAx

// The LEVAx logo on a rounded black tile. The logo's own background is
// black, so it blends into the tile. The logo is drawn larger than the tile,
// so its star stays readable at small sizes, and is clipped to a centred
// square whose corners stay clear of the tile's rounded corners and outline
// (checked at the sizes used, 28 px and up).
Rectangle {
    id: tile

    property url source
    property real size: 32

    width: size
    height: size
    radius: size * 0.225
    color: "#000000"
    border.width: Theme.dark ? 1 : 0  // keeps the edge visible on a dark background
    border.color: Theme.highContrast ? "#ffffff" : "#26ffffff"

    Item {
        anchors.centerIn: parent
        width: tile.size * 0.76
        height: width
        clip: true

        Image {
            anchors.centerIn: parent
            width: tile.size * 1.15  // the star (middle 60% of the logo) spans about 70% of the tile
            height: width
            source: tile.source
            sourceSize: Qt.size(width * Screen.devicePixelRatio, height * Screen.devicePixelRatio)
            fillMode: Image.PreserveAspectFit
            smooth: true
        }
    }
}
