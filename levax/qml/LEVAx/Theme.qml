pragma Singleton
import QtQuick
import QtCore

// Colours and font for the LEVAx interface, and the saved appearance
// choices. Light and dark follow Fluent Design (Windows 11); high contrast
// is black and white, with cyan for the selection.
QtObject {
    id: theme

    // "system", "light", "dark" or "contrast"; saved between launches
    readonly property string mode: savedSettings.mode
    readonly property bool highContrast: mode === "contrast"
    readonly property bool dark: highContrast || mode === "dark"
        || (mode === "system" && Application.styleHints.colorScheme === Qt.ColorScheme.Dark)

    // "custom" (JetBrains Mono, which comes with LEVAx; Settings calls it
    // "LEVAx") or "system"; saved between launches
    readonly property string fontChoice: savedSettings.font
    readonly property string fontFamily: fontChoice === "system" ? Application.font.family
                                                                 : "JetBrains Mono"

    // Three values each: light, dark, high contrast
    function pick(light, darkValue, contrast) {
        return highContrast ? contrast : dark ? darkValue : light
    }

    readonly property color windowBackground: pick("#f3f3f3", "#202020", "#000000")
    readonly property color layerBackground: pick("#f9f9f9", "#272727", "#000000")
    readonly property color layerBorder: pick("#e5e5e5", "#1c1c1c", "#ffffff")
    readonly property color cardBackground: pick("#ffffff", "#2b2b2b", "#000000")
    readonly property color cardBorder: pick("#e5e5e5", "#1c1c1c", "#ffffff")
    readonly property color controlBackground: pick("#ffffff", "#2d2d2d", "#000000")
    readonly property color controlBorder: pick("#d1d1d1", "#3d3d3d", "#ffffff")
    readonly property color popupBackground: pick("#fcfcfc", "#2c2c2c", "#000000")
    readonly property color popupBorder: pick("#e0e0e0", "#3d3d3d", "#ffffff")
    readonly property color dimmer: pick("#4d000000", "#80000000", "#cc000000")
    readonly property color textPrimary: pick("#1b1b1b", "#ffffff", "#ffffff")
    readonly property color textSecondary: pick("#5f5f5f", "#c5c5c5", "#d0d0d0")
    readonly property color itemHover: pick("#08000000", "#0dffffff", "transparent")
    readonly property color itemPressed: pick("#05000000", "#08ffffff", "transparent")
    readonly property color itemSelected: pick("#0d000000", "#14ffffff", "#1aebff")
    readonly property color selectedText: pick(textPrimary, textPrimary, "#000000")
    readonly property color hoverBorder: pick("transparent", "transparent", "#ffffff")
    readonly property color focusRing: textPrimary
    readonly property color accent: highContrast ? "#1aebff" : systemPalette.accent
    // Text and icons on an accent background: black on light accents
    // (yellow, green, the high contrast cyan), white on the others
    readonly property color accentText: luminance(accent) > 0.4 ? "#000000" : "#ffffff"
    readonly property color danger: pick("#c42b1c", "#ff99a4", "#ff6b6b")
    readonly property color success: pick("#1e8a4c", "#5cc98a", "#66ff9e")  // something went well, such as a check
    readonly property color dangerText: pick("#ffffff", "#000000", "#000000")
    // A main button that can't be used yet, such as Send with nothing written
    readonly property color fillDisabled: pick("#14000000", "#1fffffff", "#000000")
    readonly property color bubbleBackground: pick("#ebebeb", "#383838", "#000000")
    readonly property color codeBackground: pick("#f0f0f0", "#1e1e1e", "#000000")
    readonly property color bubbleBorder: pick("transparent", "transparent", "#ffffff")
    readonly property color shadow: pick("#26000000", "#66000000", "transparent")

    // How long movements take, in milliseconds: small things such as a menu
    // fading in, and larger ones such as a dialog growing into place
    readonly property int quick: 120
    // A button pressed in: how small it gets, and how fast
    readonly property real pressedScale: 0.94
    readonly property int press: 140
    readonly property int moderate: 220

    // A project's colour ("blue", "green", ...), for its icon and marks
    function projectColor(name) {
        switch (name) {
        case "blue": return pick("#2f6fdf", "#6ea8ff", "#7ab4ff")
        case "green": return pick("#1e8a4c", "#5cc98a", "#66ff9e")
        case "orange": return pick("#c55f14", "#ffa15c", "#ffb366")
        case "pink": return pick("#c43d84", "#ff7ab8", "#ff8cc6")
        case "purple": return pick("#7b4cd6", "#b38cff", "#c9adff")
        case "teal": return pick("#11807a", "#4fd1c5", "#5ff5e6")
        case "yellow": return pick("#9a7400", "#f5c542", "#ffe066")
        case "gray": return pick("#6b6b6b", "#a8a8a8", "#ffffff")
        }
        return textSecondary
    }

    // Relative luminance (WCAG): 0 for black, 1 for white
    function luminance(c) {
        function linear(v) {
            return v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }

    function setMode(newMode) {
        savedSettings.mode = newMode
    }

    function setFontChoice(choice) {
        savedSettings.font = choice
    }

    // Pass the choice to Qt, so the native window frame matches.
    function applyMode() {
        if (mode === "light")
            Application.styleHints.colorScheme = Qt.ColorScheme.Light
        else if (mode === "dark" || mode === "contrast")
            Application.styleHints.colorScheme = Qt.ColorScheme.Dark
        else
            Application.styleHints.colorScheme = undefined  // follow the system
    }

    onModeChanged: applyMode()
    Component.onCompleted: applyMode()

    readonly property SystemPalette palette: SystemPalette { id: systemPalette }
    readonly property Settings settings: Settings {
        id: savedSettings
        category: "appearance"
        property string mode: "system"
        property string font: "custom"
    }
}
