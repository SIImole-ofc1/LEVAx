import QtQuick
import QtQuick.Layouts
import LEVAx

// A page for a part of LEVAx that has nothing in it yet.
Item {
    id: page

    required property string title
    required property string iconPath
    required property string heading
    required property string description

    UiText {
        x: 36
        y: 36
        text: page.title
        font.pixelSize: 28
        font.weight: Font.DemiBold
    }

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width - 72, 480)
        spacing: 0

        Icon {
            Layout.alignment: Qt.AlignHCenter
            path: page.iconPath
            size: 40
            color: Theme.textSecondary
        }
        UiText {
            Layout.fillWidth: true
            Layout.topMargin: 16
            horizontalAlignment: Text.AlignHCenter
            text: page.heading
            font.pixelSize: 18
            font.weight: Font.DemiBold
            wrapMode: Text.Wrap
        }
        UiText {
            Layout.fillWidth: true
            Layout.topMargin: 6
            horizontalAlignment: Text.AlignHCenter
            text: page.description
            color: Theme.textSecondary
            wrapMode: Text.Wrap
        }
    }
}
