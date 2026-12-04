import QtQuick
import QtQuick.Layouts
import LEVAx

// The main window: the page list on the left, the current page on the right.
// On macOS the content reaches under a transparent title bar, and the native
// traffic-light buttons sit on top of the sidebar.
Window {
    id: window

    required property url logoSource
    required property var appInfo  // version, Qt and Python versions (set from Python)

    width: 1100
    height: 720
    minimumWidth: 800
    minimumHeight: 520
    title: "LEVAx"
    color: Theme.windowBackground
    flags: Qt.platform.os === "osx"
           ? Qt.Window | Qt.ExpandedClientAreaHint | Qt.NoTitleBarBackgroundHint
           : Qt.Window

    Shortcut {
        sequences: [StandardKey.Preferences]  // ⌘, on macOS
        onActivated: sidebar.currentIndex = 1
    }

    Item {
        id: root
        anchors.fill: parent

        // Height of the macOS title bar strip (0 on other systems)
        readonly property real titleBarHeight: SafeArea.margins.top

        // Empty space along the top moves the window, like a title bar,
        // and double-clicking it zooms the window.
        Item {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: root.titleBarHeight + 48

            DragHandler {
                target: null
                onActiveChanged: if (active) window.startSystemMove()
            }
            TapHandler {
                onDoubleTapped: window.visibility === Window.Maximized
                                ? window.showNormal() : window.showMaximized()
            }
        }

        Sidebar {
            id: sidebar
            objectName: "sidebar"
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
            topInset: root.titleBarHeight
            logoSource: window.logoSource
        }

        // Page area: a lighter layer with a rounded top-left corner (Fluent
        // style). It runs 1 px past the right and bottom edges, so only its
        // top and left borders show.
        Rectangle {
            anchors {
                left: sidebar.right
                right: parent.right
                top: parent.top
                bottom: parent.bottom
                topMargin: root.titleBarHeight
                rightMargin: -1
                bottomMargin: -1
            }
            color: Theme.layerBackground
            border.color: Theme.layerBorder
            topLeftRadius: 8

            StackLayout {
                anchors { fill: parent; margins: 36 }
                currentIndex: sidebar.currentIndex

                HomePage {
                    logoSource: window.logoSource
                    appInfo: window.appInfo
                }
                SettingsPage {
                    appInfo: window.appInfo
                }
            }
        }
    }
}
