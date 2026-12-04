import QtQuick
import QtQuick.Shapes

// A line icon drawn from SVG path data on a 24 × 24 grid.
Item {
    id: icon

    property string path
    property color color: "black"
    property real size: 16

    implicitWidth: size
    implicitHeight: size

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            scale: Qt.size(icon.size / 24, icon.size / 24)
            fillColor: "transparent"
            strokeColor: icon.color
            strokeWidth: 1.5
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin

            PathSvg { path: icon.path }
        }
    }
}
