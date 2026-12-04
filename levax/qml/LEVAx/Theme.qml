pragma Singleton
import QtQuick
import QtCore

// Colors for the LEVAx interface, and the saved light/dark choice.
// The neutrals follow Fluent Design (Windows 11).
QtObject {
    id: theme

    // "system", "light" or "dark"; saved between launches
    readonly property string mode: savedSettings.mode
    readonly property bool dark: mode === "dark"
        || (mode === "system" && Application.styleHints.colorScheme === Qt.ColorScheme.Dark)

    readonly property color windowBackground: dark ? "#202020" : "#f3f3f3"
    readonly property color layerBackground: dark ? "#272727" : "#f9f9f9"
    readonly property color layerBorder: dark ? "#1c1c1c" : "#e5e5e5"
    readonly property color cardBackground: dark ? "#2b2b2b" : "#ffffff"
    readonly property color cardBorder: dark ? "#1c1c1c" : "#e5e5e5"
    readonly property color textPrimary: dark ? "#ffffff" : "#1b1b1b"
    readonly property color textSecondary: dark ? "#c5c5c5" : "#5f5f5f"
    readonly property color itemHover: dark ? "#0dffffff" : "#08000000"
    readonly property color itemPressed: dark ? "#08ffffff" : "#05000000"
    readonly property color itemSelected: dark ? "#14ffffff" : "#0d000000"
    readonly property color accent: systemPalette.accent

    function setMode(newMode) {
        savedSettings.mode = newMode
    }

    // Pass the choice to Qt, so the controls and the native window frame match.
    function applyMode() {
        if (mode === "light")
            Application.styleHints.colorScheme = Qt.ColorScheme.Light
        else if (mode === "dark")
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
    }
}
