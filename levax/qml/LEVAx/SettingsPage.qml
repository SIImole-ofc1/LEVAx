import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import LEVAx

// Settings: the app theme, and version information.
Item {
    id: page

    required property var appInfo

    readonly property var themeModes: ["system", "light", "dark"]

    component SectionHeader: Text {
        Layout.bottomMargin: 4
        color: Theme.textPrimary
        font.pixelSize: 14
        font.weight: Font.DemiBold
    }

    // A row in Fluent settings style: title and description on the left,
    // an optional control on the right.
    component SettingsCard: Rectangle {
        id: card

        property string title
        property string description
        default property alias control: controlArea.data

        Layout.fillWidth: true
        implicitHeight: 68
        radius: 6
        color: Theme.cardBackground
        border.color: Theme.cardBorder

        RowLayout {
            anchors { fill: parent; leftMargin: 20; rightMargin: 16 }
            spacing: 16

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: card.title
                    color: Theme.textPrimary
                    font.pixelSize: 14
                }
                Text {
                    Layout.fillWidth: true
                    text: card.description
                    color: Theme.textSecondary
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
            }

            Item {
                id: controlArea
                implicitWidth: childrenRect.width
                implicitHeight: childrenRect.height
            }
        }
    }

    ColumnLayout {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: 4

        Text {
            Layout.bottomMargin: 24
            text: "Settings"
            color: Theme.textPrimary
            font.pixelSize: 28
            font.weight: Font.DemiBold
        }

        SectionHeader { text: "Appearance" }
        SettingsCard {
            title: "App theme"
            description: "Use the system setting, or always light or dark"

            ComboBox {
                objectName: "themeChoice"
                model: ["System", "Light", "Dark"]
                currentIndex: page.themeModes.indexOf(Theme.mode)
                onActivated: index => Theme.setMode(page.themeModes[index])
            }
        }

        SectionHeader {
            Layout.topMargin: 24
            text: "About"
        }
        SettingsCard {
            title: "LEVAx " + page.appInfo.version
            description: "Qt " + page.appInfo.qt + " · Python " + page.appInfo.python
        }
    }
}
