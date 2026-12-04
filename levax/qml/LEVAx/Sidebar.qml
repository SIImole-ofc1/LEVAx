import QtQuick
import QtQuick.Layouts
import LEVAx

// Left column: the LEVAx logo and name, then the list of pages.
Item {
    id: sidebar

    required property url logoSource
    property real topInset: 0  // room for the macOS traffic-light buttons
    property int currentIndex: 0

    // Icons as SVG paths on a 24 × 24 grid
    readonly property string homeIcon:
        "M4 10.5L12 4L20 10.5V19A1 1 0 0 1 19 20H15V14.5H9V20H5A1 1 0 0 1 4 19Z"
    readonly property string settingsIcon:
        "M4 7H7M11 7H20M7 7A2 2 0 1 0 11 7A2 2 0 1 0 7 7"
        + "M4 12H13M17 12H20M13 12A2 2 0 1 0 17 12A2 2 0 1 0 13 12"
        + "M4 17H5M9 17H20M5 17A2 2 0 1 0 9 17A2 2 0 1 0 5 17"

    implicitWidth: 240

    ColumnLayout {
        anchors {
            fill: parent
            topMargin: sidebar.topInset + 10
            leftMargin: 12
            rightMargin: 12
            bottomMargin: 12
        }
        spacing: 4

        RowLayout {
            Layout.leftMargin: 6
            Layout.bottomMargin: 20
            spacing: 10

            LogoTile {
                source: sidebar.logoSource
                size: 28
            }
            Text {
                text: "LEVAx"
                color: Theme.textPrimary
                font.pixelSize: 17
                font.weight: Font.DemiBold
            }
        }

        NavItem {
            Layout.fillWidth: true
            text: "Home"
            iconPath: sidebar.homeIcon
            selected: sidebar.currentIndex === 0
            onClicked: sidebar.currentIndex = 0
        }

        Item { Layout.fillHeight: true }

        NavItem {
            Layout.fillWidth: true
            text: "Settings"
            iconPath: sidebar.settingsIcon
            selected: sidebar.currentIndex === 1
            onClicked: sidebar.currentIndex = 1
        }
    }
}
