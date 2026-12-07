import QtQuick

// Curtains of soft, flowing light: the voice mode animation (after Aurora,
// from React Bits). It hangs from the top, or rises from the bottom with
// fromBottom. level (0 to 1, such as how loud the voice is) makes it reach
// higher, wave more and flow faster; it eases towards each new level.
ShaderEffect {
    id: aurora

    property list<color> colorStops: ["#464646", "#ffffff", "#464646"]
    property real amplitude: 1
    property real blend: 0.5
    property real reach: 0.45       // how far the light reaches in, 0 to 1
    property real speed: 1
    property real waveScale: 1
    property real glow: 0.6
    property real brightness: 1
    property real layers: 1         // 1 to 3
    property bool fromBottom: false
    property bool soft: false       // pastel light, for light backgrounds
    property bool running: visible
    property real level: 0
    property real levelReach: 0.3   // how much higher it reaches at level 1
    property real levelAmplitude: 1.5
    property real levelSpeed: 2.5

    // For the shader
    readonly property vector2d resolution: Qt.vector2d(width, height)
    property real time: 0
    property real shownLevel: 0
    property real unfurled: 0
    readonly property real reveal: 1 - Math.pow(1 - unfurled, 3)
    readonly property real flip: fromBottom ? 1 : 0
    readonly property real lightMode: soft ? 1 : 0
    readonly property vector3d stop0: oklch(colorStops[0])
    readonly property vector3d stop1: oklch(colorStops[Math.min(1, colorStops.length - 1)])
    readonly property vector3d stop2: oklch(colorStops[colorStops.length - 1])
    // What the shader gets, with the level added
    readonly property real shaderReach: Math.min(1, reach + shownLevel * levelReach)
    readonly property real shaderAmplitude: amplitude + shownLevel * levelAmplitude

    // A colour as OKLCH: lightness, chroma and hue (radians)
    function oklch(value) {
        const c = Qt.color(value)
        const linear = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
        const r = linear(c.r), g = linear(c.g), b = linear(c.b)
        const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        const L = 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s
        const A = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s
        const B = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s
        return Qt.vector3d(L, Math.hypot(A, B), Math.atan2(B, A))
    }

    function restart() {
        unfurled = 0
    }

    fragmentShader: Qt.resolvedUrl("shaders/aurora.frag.qsb")
    blending: true

    FrameAnimation {
        running: aurora.running
        onTriggered: {
            const dt = Math.min(frameTime, 0.05)
            // Ease towards the level: quickly up, slowly down
            const target = Math.max(0, Math.min(1, aurora.level))
            const rate = target > aurora.shownLevel ? 0.08 : 0.35
            aurora.shownLevel += (target - aurora.shownLevel) * (1 - Math.exp(-dt / rate))
            aurora.time += dt * (aurora.speed + aurora.shownLevel * aurora.levelSpeed)
            if (aurora.unfurled < 1)
                aurora.unfurled = Math.min(1, aurora.unfurled + dt / 2.4)
        }
    }
}
