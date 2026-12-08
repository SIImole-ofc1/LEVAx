import QtQuick
import LEVAx

// The lit edge of a Liquid glass panel, laid over it: a bright line along
// the edge, a soft glow inside it and a faint sheen at the top. Shows only
// in Liquid glass.
ShaderEffect {
    property real radius: 8
    property real bezel: 14  // how far in the glow reaches
    property real rim: 1     // how bright

    readonly property size size: Qt.size(width, height)
    readonly property real dark: Theme.dark ? 1 : 0

    visible: Theme.glass
    fragmentShader: Qt.resolvedUrl("shaders/glassrim.frag.qsb")
}
