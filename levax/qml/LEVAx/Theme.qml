pragma Singleton
import QtQuick
import QtCore

// Colours and font for the LEVAx interface, and the saved appearance
// choices. Light and dark follow Fluent Design (Windows 11); high contrast
// is black and white, with cyan for the selection. The other themes are
// light or dark ones in other colours. Blur and Liquid glass are see-
// through: the window shows the desktop behind it, frosted or through
// glass, and follow the computer's light or dark setting.
QtObject {
    id: theme

    // "system", or one of modeNames; saved between launches
    readonly property string mode: savedSettings.mode
    // The colours in use: one of schemes' names
    readonly property string scheme: schemeFor(mode)
    readonly property var colors: schemes[scheme]
    readonly property bool highContrast: scheme === "contrast"
    readonly property bool dark: colors.dark
    readonly property bool systemDark: Application.styleHints.colorScheme === Qt.ColorScheme.Dark

    // Only macOS can show the desktop behind the window
    readonly property bool canSeeThrough: Qt.platform.os === "osx"
    // What the window shows behind its transparent parts: "none", "blur"
    // or "glass". app.py gives the window the matching native background.
    readonly property string material: canSeeThrough && (mode === "blur" || mode === "glass") ? mode : "none"
    readonly property bool seeThrough: material !== "none"
    readonly property bool glass: material === "glass"
    // The window's content, for frosted menus and dialogs to blur; Main
    // sets it
    property Item backdrop: null

    // The themes, in the order Settings shows them after System
    readonly property list<string> modeNames: canSeeThrough
        ? ["light", "paper", "mist", "dark", "midnight", "black", "forest", "plum", "blur", "glass", "contrast"]
        : ["light", "paper", "mist", "dark", "midnight", "black", "forest", "plum", "contrast"]

    // The colours for a mode
    function schemeFor(chosen) {
        if (chosen === "blur" || chosen === "glass")
            return canSeeThrough ? chosen + (systemDark ? "Dark" : "Light") : (systemDark ? "dark" : "light")
        if (chosen !== "system" && schemes[chosen] !== undefined)
            return chosen
        return systemDark ? "dark" : "light"
    }

    // Each theme's surfaces and text, and the accent it uses when the
    // accent is Automatic: "" for the Mac's accent colour, or one of
    // accentNames. The see-through ones paint the window ("window") in
    // part or not at all, with "base" as the solid colour behind them, and
    // surfaces with an alpha channel (#AARRGGBB).
    readonly property var schemes: ({
        light: { dark: false, accent: "",
            window: "#f3f3f3", layer: "#f9f9f9", layerBorder: "#e5e5e5",
            card: "#ffffff", cardBorder: "#e5e5e5", control: "#ffffff", controlBorder: "#d1d1d1",
            popup: "#fcfcfc", popupBorder: "#e0e0e0", text: "#1b1b1b", secondary: "#5f5f5f",
            bubble: "#ebebeb", code: "#f0f0f0" },
        // Warm, like paper, for reading
        paper: { dark: false, accent: "orange",
            window: "#f3ecdf", layer: "#f8f2e7", layerBorder: "#e4d9c6",
            card: "#fffaf2", cardBorder: "#e4d9c6", control: "#fffaf2", controlBorder: "#d3c4ab",
            popup: "#fdf8ee", popupBorder: "#ddd0bb", text: "#33291f", secondary: "#6e5e4b",
            bubble: "#eadfcc", code: "#efe6d6" },
        // Cool blue-grey
        mist: { dark: false, accent: "teal",
            window: "#edf1f6", layer: "#f4f7fa", layerBorder: "#dbe2eb",
            card: "#ffffff", cardBorder: "#dbe2eb", control: "#ffffff", controlBorder: "#c7d1de",
            popup: "#fafcfe", popupBorder: "#d4dce7", text: "#16202b", secondary: "#536173",
            bubble: "#dfe6ef", code: "#e7ecf2" },
        dark: { dark: true, accent: "",
            window: "#202020", layer: "#272727", layerBorder: "#1c1c1c",
            card: "#2b2b2b", cardBorder: "#1c1c1c", control: "#2d2d2d", controlBorder: "#3d3d3d",
            popup: "#2c2c2c", popupBorder: "#3d3d3d", text: "#ffffff", secondary: "#c5c5c5",
            bubble: "#383838", code: "#1e1e1e" },
        // Deep navy
        midnight: { dark: true, accent: "blue",
            window: "#0f1420", layer: "#151b2a", layerBorder: "#0a0e17",
            card: "#1a2132", cardBorder: "#0a0e17", control: "#1c2436", controlBorder: "#2e3a52",
            popup: "#1a2234", popupBorder: "#2e3a52", text: "#eaeef6", secondary: "#a3aec4",
            bubble: "#253048", code: "#0b0f19" },
        // True black, for OLED screens, softer than high contrast
        black: { dark: true, accent: "",
            window: "#000000", layer: "#0b0b0b", layerBorder: "#1a1a1a",
            card: "#111111", cardBorder: "#1f1f1f", control: "#141414", controlBorder: "#303030",
            popup: "#121212", popupBorder: "#303030", text: "#f2f2f2", secondary: "#a8a8a8",
            bubble: "#1f1f1f", code: "#0a0a0a" },
        // Dark green
        forest: { dark: true, accent: "green",
            window: "#121a16", layer: "#17211c", layerBorder: "#0c130f",
            card: "#1b2620", cardBorder: "#0c130f", control: "#1e2a23", controlBorder: "#30413a",
            popup: "#1c2822", popupBorder: "#30413a", text: "#e7f0ea", secondary: "#a2b5a8",
            bubble: "#26342c", code: "#0e1511" },
        // Dark purple
        plum: { dark: true, accent: "purple",
            window: "#1a1420", layer: "#211a29", layerBorder: "#120d17",
            card: "#261e2f", cardBorder: "#120d17", control: "#2a2133", controlBorder: "#3e334b",
            popup: "#271f30", popupBorder: "#3e334b", text: "#f1ebf6", secondary: "#b7aac4",
            bubble: "#342a40", code: "#140f19" },
        // Frosted: the desktop shows through, blurred
        blurLight: { dark: false, accent: "", see: "blur",
            base: "#f3f3f3", window: "#00000000", layer: "#73ffffff", layerSolid: "#f9f9f9", layerBorder: "#14000000",
            card: "#99ffffff", cardBorder: "#14000000", control: "#b3ffffff", controlBorder: "#24000000",
            popup: "#c7f6f6f6", popupBorder: "#1f000000", text: "#141414", secondary: "#454545",
            bubble: "#17000000", code: "#0f000000" },
        blurDark: { dark: true, accent: "", see: "blur",
            base: "#202020", window: "#00000000", layer: "#66181818", layerSolid: "#272727", layerBorder: "#14ffffff",
            card: "#80262626", cardBorder: "#14ffffff", control: "#8c2a2a2a", controlBorder: "#24ffffff",
            popup: "#c2262626", popupBorder: "#24ffffff", text: "#ffffff", secondary: "#d6d6d6",
            bubble: "#1fffffff", code: "#40000000" },
        // Liquid glass: clearer, with bright edges
        glassLight: { dark: false, accent: "", see: "glass",
            base: "#f3f3f3", window: "#00000000", layer: "#4dffffff", layerSolid: "#f9f9f9", layerBorder: "#66ffffff",
            card: "#73ffffff", cardBorder: "#59ffffff", control: "#8cffffff", controlBorder: "#66ffffff",
            popup: "#a6ffffff", popupBorder: "#80ffffff", text: "#111111", secondary: "#3d3d3d",
            bubble: "#1a000000", code: "#12000000" },
        glassDark: { dark: true, accent: "", see: "glass",
            base: "#202020", window: "#00000000", layer: "#40141414", layerSolid: "#272727", layerBorder: "#29ffffff",
            card: "#66202020", cardBorder: "#26ffffff", control: "#73242424", controlBorder: "#33ffffff",
            popup: "#a61e1e1e", popupBorder: "#3dffffff", text: "#ffffff", secondary: "#dadada",
            bubble: "#24ffffff", code: "#40000000" },
        contrast: { dark: true, accent: "",
            window: "#000000", layer: "#000000", layerBorder: "#ffffff",
            card: "#000000", cardBorder: "#ffffff", control: "#000000", controlBorder: "#ffffff",
            popup: "#000000", popupBorder: "#ffffff", text: "#ffffff", secondary: "#d0d0d0",
            bubble: "#000000", code: "#000000" }
    })

    // "auto" (the theme's own accent, or the Mac's) or one of accentNames;
    // saved between launches. High contrast always uses cyan.
    readonly property string accentChoice: savedSettings.accent
    readonly property list<string> accentNames:
        ["blue", "teal", "green", "yellow", "orange", "pink", "purple", "gray"]

    // "custom" (JetBrains Mono, which comes with LEVAx; Settings calls it
    // "LEVAx") or "system"; saved between launches
    readonly property string fontChoice: savedSettings.font
    readonly property string fontFamily: fontChoice === "system" ? Application.font.family
                                                                 : "JetBrains Mono"

    // Three values each: light, dark, high contrast. The other themes take
    // the light or dark value.
    function pick(light, darkValue, contrast) {
        return highContrast ? contrast : dark ? darkValue : light
    }

    // A solid colour like the window's, also in the see-through themes,
    // such as for an icon on a light button
    readonly property color windowBackground: colors.base ?? colors.window
    // What the window paints: transparent in the see-through themes
    readonly property color windowFill: colors.window
    readonly property color layerBackground: colors.layer
    // The page's colour, solid, to hide what is under it
    readonly property color layerSolid: colors.layerSolid ?? colors.layer
    readonly property color layerBorder: colors.layerBorder
    readonly property color cardBackground: colors.card
    readonly property color cardBorder: colors.cardBorder
    readonly property color controlBackground: colors.control
    readonly property color controlBorder: colors.controlBorder
    readonly property color popupBackground: colors.popup
    readonly property color popupBorder: colors.popupBorder
    readonly property color dimmer: pick("#4d000000", "#80000000", "#cc000000")
    readonly property color textPrimary: colors.text
    readonly property color textSecondary: colors.secondary
    readonly property color itemHover: pick("#08000000", "#0dffffff", "transparent")
    readonly property color itemPressed: pick("#05000000", "#08ffffff", "transparent")
    readonly property color itemSelected: pick("#0d000000", "#14ffffff", "#1aebff")
    readonly property color selectedText: pick(textPrimary, textPrimary, "#000000")
    readonly property color hoverBorder: pick("transparent", "transparent", "#ffffff")
    readonly property color focusRing: textPrimary
    readonly property color accent: accentFor(scheme)
    // Text and icons on an accent background: black on light accents
    // (yellow, green, the high contrast cyan), white on the others
    readonly property color accentText: luminance(accent) > 0.4 ? "#000000" : "#ffffff"
    readonly property color danger: pick("#c42b1c", "#ff99a4", "#ff6b6b")
    readonly property color success: pick("#1e8a4c", "#5cc98a", "#66ff9e")  // something went well, such as a check
    readonly property color dangerText: pick("#ffffff", "#000000", "#000000")
    // A main button that can't be used yet, such as Send with nothing written
    readonly property color fillDisabled: pick("#14000000", "#1fffffff", "#000000")
    readonly property color bubbleBackground: colors.bubble
    readonly property color codeBackground: colors.code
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

    // An accent colour by name, for a light or a dark theme: darker on
    // light themes, with white text on it; lighter on dark ones, with
    // black text (see accentText)
    function accentColor(name, onDark) {
        switch (name) {
        case "blue": return onDark ? "#60cdff" : "#0067c0"
        case "teal": return onDark ? "#4fd1c5" : "#00727a"
        case "green": return onDark ? "#6ccb5f" : "#0f7b0f"
        case "yellow": return onDark ? "#ffd34d" : "#8f6b00"
        case "orange": return onDark ? "#ffa15c" : "#b84f0a"
        case "pink": return onDark ? "#ff8cc6" : "#bf1f72"
        case "purple": return onDark ? "#c9adff" : "#744da9"
        case "gray": return onDark ? "#c8c8c8" : "#5c5c5c"
        }
        return systemPalette.accent
    }

    // The accent a theme has with the accent chosen now, also for the
    // previews in Settings
    function accentFor(schemeName) {
        if (schemeName === "contrast")
            return "#1aebff"
        return accentNames.includes(accentChoice) ? accentColor(accentChoice, schemes[schemeName].dark)
                                                  : automaticAccent(schemeName)
    }

    // The accent a theme has when the accent is Automatic
    function automaticAccent(schemeName) {
        const colours = schemes[schemeName]
        return colours.accent === "" ? systemPalette.accent : accentColor(colours.accent, colours.dark)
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

    function setAccentChoice(choice) {
        savedSettings.accent = choice
    }

    function setFontChoice(choice) {
        savedSettings.font = choice
    }

    // Pass the choice to Qt, so the native window frame matches. The
    // see-through themes follow the system, as System does.
    function applyMode() {
        const chosen = schemes[mode]
        if (mode === "system" || chosen === undefined)
            Application.styleHints.colorScheme = undefined  // follow the system
        else
            Application.styleHints.colorScheme = chosen.dark ? Qt.ColorScheme.Dark : Qt.ColorScheme.Light
    }

    onModeChanged: applyMode()
    Component.onCompleted: applyMode()

    readonly property SystemPalette palette: SystemPalette { id: systemPalette }
    readonly property Settings settings: Settings {
        id: savedSettings
        category: "appearance"
        property string mode: "system"
        property string font: "custom"
        property string accent: "auto"
    }
}
