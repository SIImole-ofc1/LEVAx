import QtQuick
import QtQuick.Layouts
import LEVAx

// Home: the LEVAx logo, name and version.
Item {
    id: page

    required property url logoSource
    required property var appInfo

    Text {
        text: "Home"
        color: Theme.textPrimary
        font.pixelSize: 28
        font.weight: Font.DemiBold
    }

    ColumnLayout {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -24  // sit slightly above center
        spacing: 0

        LogoTile {
            Layout.alignment: Qt.AlignHCenter
            source: page.logoSource
            size: 112
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 24
            text: "LEVAx"
            color: Theme.textPrimary
            font.pixelSize: 34
            font.weight: Font.DemiBold
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 6
            text: "Version " + page.appInfo.version
            color: Theme.textSecondary
            font.pixelSize: 14
        }
    }
}
