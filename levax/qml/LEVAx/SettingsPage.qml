import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import LEVAx

// Settings: the theme and font, and version information.
Item {
    id: page

    required property url logoSource
    required property var appInfo

    readonly property list<string> themeModes: ["system", "light", "dark", "contrast"]
    readonly property list<string> fontChoices: ["custom", "system"]

    component SectionHeader: UiText {
        Layout.bottomMargin: 4
        font.weight: Font.DemiBold
    }

    // A row in Fluent settings style: title and description on the left, a
    // control on the right, or below them when the window is narrow.
    component SettingsCard: Rectangle {
        id: card

        property string title
        property string description
        default property alias control: controlArea.data
        readonly property bool stacked: width < controlArea.implicitWidth + 300

        Layout.fillWidth: true
        implicitHeight: Math.max(68, grid.implicitHeight + 28)
        radius: 6
        color: Theme.cardBackground
        border.color: Theme.cardBorder

        GridLayout {
            id: grid
            anchors {
                left: parent.left
                right: parent.right
                verticalCenter: parent.verticalCenter
                leftMargin: 20
                rightMargin: 16
            }
            columns: card.stacked ? 1 : 2
            columnSpacing: 16
            rowSpacing: 12

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                UiText {
                    Layout.fillWidth: true
                    text: card.title
                    wrapMode: Text.Wrap
                }
                UiText {
                    Layout.fillWidth: true
                    text: card.description
                    color: Theme.textSecondary
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
            }

            Item {
                id: controlArea
                implicitWidth: childrenRect.width
                implicitHeight: childrenRect.height
            }
        }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: column.implicitHeight + 72
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        T.ScrollBar.vertical: ThinScrollBar { }

        ColumnLayout {
            id: column
            x: 36
            y: 36
            width: flick.width - 72
            spacing: 4

            UiText {
                Layout.bottomMargin: 24
                text: "Settings"
                font.pixelSize: 28
                font.weight: Font.DemiBold
            }

            SectionHeader { text: "Appearance" }
            SettingsCard {
                title: "App theme"
                description: "System follows your computer's light or dark setting"

                ChoiceButtons {
                    objectName: "themeChoice"
                    Accessible.name: "App theme"
                    options: ["System", "Light", "Dark", "High contrast"]
                    currentIndex: page.themeModes.indexOf(Theme.mode)
                    onActivated: index => Theme.setMode(page.themeModes[index])
                }
            }
            SettingsCard {
                title: "Font"
                description: "LEVAx is the font that comes with the app; System uses your computer's font"

                ChoiceButtons {
                    objectName: "fontChoice"
                    Accessible.name: "Font"
                    options: ["LEVAx", "System"]
                    currentIndex: page.fontChoices.indexOf(Theme.fontChoice)
                    onActivated: index => Theme.setFontChoice(page.fontChoices[index])
                }
            }

            SectionHeader {
                Layout.topMargin: 24
                text: "About"
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 68
                radius: 6
                color: Theme.cardBackground
                border.color: Theme.cardBorder

                RowLayout {
                    anchors { fill: parent; leftMargin: 16; rightMargin: 16 }
                    spacing: 14

                    LogoTile {
                        source: page.logoSource
                        size: 36
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        UiText {
                            Layout.fillWidth: true
                            text: "LEVAx " + page.appInfo.version
                            elide: Text.ElideRight
                        }
                        UiText {
                            Layout.fillWidth: true
                            text: "Qt " + page.appInfo.qt + " · Python " + page.appInfo.python
                            color: Theme.textSecondary
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
