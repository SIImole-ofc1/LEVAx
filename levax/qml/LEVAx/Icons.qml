pragma Singleton
import QtQuick

// Line icons as SVG path data on a 24 × 24 grid, drawn by Icon.qml.
QtObject {
    readonly property string newChat:
        "M12 4.5H6.5A2 2 0 0 0 4.5 6.5V17.5A2 2 0 0 0 6.5 19.5H17.5A2 2 0 0 0 19.5 17.5V12"
        + "M17.8 4.2A1.6 1.6 0 0 1 20.1 6.5L12.5 14.1L9.5 14.8L10.2 11.8Z"
    readonly property string search:
        "M10.5 4.5A6 6 0 1 0 10.5 16.5A6 6 0 1 0 10.5 4.5ZM14.8 14.8L19.5 19.5"
    readonly property string projects:
        "M4.5 7.5A2 2 0 0 1 6.5 5.5H9.8L11.8 7.5H17.5A2 2 0 0 1 19.5 9.5V16.5"
        + "A2 2 0 0 1 17.5 18.5H6.5A2 2 0 0 1 4.5 16.5Z"
    readonly property string design:
        "M5 8.5A3.5 3.5 0 1 0 12 8.5A3.5 3.5 0 1 0 5 8.5Z"
        + "M13.5 13.5H19.5V19.5H13.5ZM16.5 4.5L20 10.5H13Z"
    readonly property string plugins:
        "M4.5 4.5H10V10H4.5ZM14 4.5H19.5V10H14ZM4.5 14H10V19.5H4.5ZM16.75 14V19.5M14 16.75H19.5"
    readonly property string settings:
        "M4 7H7M11 7H20M7 7A2 2 0 1 0 11 7A2 2 0 1 0 7 7"
        + "M4 12H13M17 12H20M13 12A2 2 0 1 0 17 12A2 2 0 1 0 13 12"
        + "M4 17H5M9 17H20M5 17A2 2 0 1 0 9 17A2 2 0 1 0 5 17"
    readonly property string chat:
        "M5 6.5A2 2 0 0 1 7 4.5H17A2 2 0 0 1 19 6.5V14.5A2 2 0 0 1 17 16.5H10.5L6.5 19.5V16.5"
        + "A1.5 1.5 0 0 1 5 15Z"
    readonly property string more:
        "M5.25 12A0.75 0.75 0 1 0 6.75 12A0.75 0.75 0 1 0 5.25 12Z"
        + "M11.25 12A0.75 0.75 0 1 0 12.75 12A0.75 0.75 0 1 0 11.25 12Z"
        + "M17.25 12A0.75 0.75 0 1 0 18.75 12A0.75 0.75 0 1 0 17.25 12Z"
    readonly property string pin:
        "M9 4.5H15M10 4.5V10L7.5 13.5H16.5L14 10V4.5M12 13.5V19.5"
    readonly property string trash:
        "M5 7H19M10 7V5H14V7M7 7L8 19H16L17 7M10.5 10.5V15.5M13.5 10.5V15.5"
    readonly property string send:
        "M12 18.5V5.5M6.5 11L12 5.5L17.5 11"
}
