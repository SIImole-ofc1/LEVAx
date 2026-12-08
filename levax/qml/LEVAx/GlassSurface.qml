import QtQuick
import QtQuick.Effects
import LEVAx

// The see-through themes' frosted glass: the window's content behind the
// panel (Theme.backdrop), blurred, under the panel's tint. In Liquid glass
// the edge also bends what is behind it, like the rim of a lens, and
// catches the light. It is solid, so nothing sharp shows through it. Used
// by PopupBackground, for menus and dialogs.
Item {
    id: glass

    property real radius: 8
    property color tint: Theme.popupBackground
    // What is behind; must not hold the panel itself
    property Item backdrop: Theme.backdrop
    // Where the panel is, in backdrop's coordinates
    property rect area: Qt.rect(0, 0, 1, 1)

    // Follows the panel as it moves or grows, such as while a dialog opens
    function place() {
        if (!backdrop || !visible || width <= 0 || height <= 0)
            return
        const there = glass.mapToItem(backdrop, 0, 0, width, height)
        if (there.x !== area.x || there.y !== area.y || there.width !== area.width || there.height !== area.height)
            area = there
    }

    onWidthChanged: place()
    onHeightChanged: place()
    onVisibleChanged: place()
    Component.onCompleted: place()

    Connections {
        target: glass.Window.window
        enabled: glass.visible
        function onAfterAnimating() { glass.place() }
    }

    // What is behind, as drawn...
    ShaderEffectSource {
        id: sharpBehind
        sourceItem: glass.backdrop
        sourceRect: glass.area
        visible: false
    }
    // ...and blurred
    MultiEffect {
        id: blurEffect
        width: glass.width
        height: glass.height
        source: sharpBehind
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 1
        blurMax: 48
    }
    ShaderEffectSource {
        id: blurredBehind
        sourceItem: blurEffect
        hideSource: true
        visible: false
    }

    ShaderEffect {
        anchors.fill: parent

        property var blurred: blurredBehind
        readonly property size size: Qt.size(width, height)
        readonly property real radius: glass.radius
        readonly property real refraction: Theme.glass ? 18 : 0
        readonly property real bezel: Math.min(22, Math.min(width, height) / 4)
        readonly property real rim: Theme.glass ? 1 : 0
        readonly property real dark: Theme.dark ? 1 : 0
        // Premultiplied, as the shader blends it
        readonly property vector4d tint: Qt.vector4d(glass.tint.r * glass.tint.a, glass.tint.g * glass.tint.a,
                                                     glass.tint.b * glass.tint.a, glass.tint.a)
        readonly property vector4d base: Qt.vector4d(Theme.windowBackground.r, Theme.windowBackground.g,
                                                     Theme.windowBackground.b, 1)

        fragmentShader: Qt.resolvedUrl("shaders/glass.frag.qsb")
    }
}
