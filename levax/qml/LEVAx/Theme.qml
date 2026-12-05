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
    readonly property color dangerText: pick("#ffffff", "#000000", "#000000")
    // A main button that can't be used yet, such as Send with nothing written
    readonly property color fillDisabled: pick("#14000000", "#1fffffff", "#000000")
    readonly property color bubbleBackground: pick("#ebebeb", "#383838", "#000000")
    readonly property color bubbleBorder: pick("transparent", "transparent", "#ffffff")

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
