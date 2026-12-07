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
    // A thought bubble: a cloud trailing two small circles
    readonly property string thought:
        "M7.5 15H16.5A3.5 3.5 0 1 0 15.89 8.06A4 4 0 0 0 8.11 8.06A3.5 3.5 0 1 0 7.5 15Z"
        + "M5.25 18A1.25 1.25 0 1 0 7.75 18A1.25 1.25 0 1 0 5.25 18Z"
        + "M3.25 20.75A0.75 0.75 0 1 0 4.75 20.75A0.75 0.75 0 1 0 3.25 20.75Z"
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
    readonly property string plus: "M12 5V19M5 12H19"
    readonly property string mic:
        "M12 4.5A2.5 2.5 0 0 1 14.5 7V11.5A2.5 2.5 0 0 1 9.5 11.5V7A2.5 2.5 0 0 1 12 4.5Z"
        + "M6.5 11A5.5 5.5 0 0 0 17.5 11M12 16.5V19.5M9 19.5H15"
    // Sound bars, for voice mode
    readonly property string voice: "M5 10.5V13.5M8.5 8V16M12 5.5V18.5M15.5 8V16M19 10.5V13.5"
    // A loudspeaker with sound coming out, for reading aloud
    readonly property string speaker:
        "M4.5 9.5H7.5L11.5 6V18L7.5 14.5H4.5Z"
        + "M15 9.5A3.5 3.5 0 0 1 15 14.5M17.5 7A7 7 0 0 1 17.5 17"
    readonly property string micOff:
        "M12 4.5A2.5 2.5 0 0 1 14.5 7V11.5A2.5 2.5 0 0 1 9.5 11.5V7A2.5 2.5 0 0 1 12 4.5Z"
        + "M6.5 11A5.5 5.5 0 0 0 17.5 11M12 16.5V19.5M9 19.5H15M5 5L19 19"
    readonly property string copy: "M9 9H18.5V18.5H9ZM15 9V5.5H5.5V15H9"
    readonly property string stop: "M7.5 7.5H16.5V16.5H7.5Z"
    // A person, for My LEVAx
    readonly property string person: "M12 4.5A3.5 3.5 0 1 1 12 11.5A3.5 3.5 0 1 1 12 4.5ZM5 19.5A7 6 0 0 1 19 19.5"
    readonly property string play: "M8 5.5L18 12L8 18.5Z"
    readonly property string attach:
        "M15.5 7.5L9.3 13.7A1.5 1.5 0 0 0 11.4 15.8L17.6 9.6A3 3 0 0 0 13.4 5.4L7.2 11.6"
        + "A4.5 4.5 0 0 0 13.6 18L19 12.6"
    readonly property string sidebar:
        "M4.5 6.5A2 2 0 0 1 6.5 4.5H17.5A2 2 0 0 1 19.5 6.5V17.5A2 2 0 0 1 17.5 19.5H6.5"
        + "A2 2 0 0 1 4.5 17.5ZM9.5 4.5V19.5"
    readonly property string chevronDown: "M7 10L12 15L17 10"
    readonly property string arrowDown: "M12 5V19M6 13L12 19L18 13"
    readonly property string code: "M8.5 7.5L4 12L8.5 16.5M15.5 7.5L20 12L15.5 16.5M13.5 5L10.5 19"
    readonly property string back: "M15 6L9 12L15 18"
    readonly property string forward: "M9 6L15 12L9 18"
    readonly property string archive: "M4.5 5.5H19.5V9H4.5ZM6 9V18.5H18V9M10 12.5H14"
    readonly property string edit: "M14.5 5.5L18.5 9.5L9 19H5V15ZM12.5 7.5L16.5 11.5"
    readonly property string close: "M6.5 6.5L17.5 17.5M17.5 6.5L6.5 17.5"
    readonly property string file: "M7 4.5H13.5L17.5 8.5V19.5H7ZM13.5 4.5V8.5H17.5"
    readonly property string check: "M5.5 12.5L10 17L18.5 7.5"
    // The Mac control plugin
    readonly property string computer:
        "M5.5 5H18.5A2 2 0 0 1 20.5 7V14.5A2 2 0 0 1 18.5 16.5H5.5A2 2 0 0 1 3.5 14.5V7A2 2 0 0 1 5.5 5Z"
        + "M12 16.5V19.5M8.5 19.5H15.5"
    // A model that sees images
    readonly property string eye: "M2.5 12C4.5 7.8 8 5.5 12 5.5C16 5.5 19.5 7.8 21.5 12C19.5 16.2 16 18.5 12 18.5C8 18.5 4.5 16.2 2.5 12ZM12 9A3 3 0 1 1 12 15A3 3 0 1 1 12 9Z"
    readonly property string model: "M12 3.5L19.5 7.75V16.25L12 20.5L4.5 16.25V7.75ZM4.5 7.75L12 12L19.5 7.75M12 12V20.5"
    readonly property string droplet:
        "M12 4.5C12 4.5 6.5 10.5 6.5 14A5.5 5.5 0 0 0 17.5 14C17.5 10.5 12 4.5 12 4.5Z"
    readonly property string globe:
        "M12 4.5A7.5 7.5 0 1 0 12 19.5A7.5 7.5 0 1 0 12 4.5ZM4.5 12H19.5"
        + "M12 4.5C9.9 6.6 8.9 9.1 8.9 12C8.9 14.9 9.9 17.4 12 19.5"
        + "M12 4.5C14.1 6.6 15.1 9.1 15.1 12C15.1 14.9 14.1 17.4 12 19.5"
    readonly property string palette:
        "M12 4.5A7.5 7.5 0 0 0 12 19.5C13 19.5 13.5 18.8 13.5 18C13.5 17 12.8 16.6 12.8 15.8"
        + "C12.8 15 13.4 14.5 14.2 14.5H16A3.5 3.5 0 0 0 19.5 11C19.5 7.4 16.1 4.5 12 4.5Z"
        + "M7.75 11A0.75 0.75 0 1 0 9.25 11A0.75 0.75 0 1 0 7.75 11Z"
        + "M10.75 8A0.75 0.75 0 1 0 12.25 8A0.75 0.75 0 1 0 10.75 8Z"
        + "M14.25 8.75A0.75 0.75 0 1 0 15.75 8.75A0.75 0.75 0 1 0 14.25 8.75Z"
    readonly property string info:
        "M12 4.5A7.5 7.5 0 1 0 12 19.5A7.5 7.5 0 1 0 12 4.5ZM12 11V16"
        + "M11.4 8.2A0.6 0.6 0 1 0 12.6 8.2A0.6 0.6 0 1 0 11.4 8.2Z"
}
