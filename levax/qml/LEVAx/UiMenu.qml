pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import LEVAx

// A menu that pops up where it was asked for. entries lists its items as
// {id, text, iconPath, danger, dividerAbove, detail, detailIconPath,
// disabled}; choosing one emits chosen(id). detail is a short note on the
// far side, such as "Sees images"; a disabled item shows, dimmed, but
// can't be chosen. Up and Down move through it, Return chooses, Escape
// closes.
T.Popup {
    id: menu

    property var entries: []
    property int highlighted: -1  // the item under the pointer or the arrow keys
    signal chosen(string id)

    // From the app, not from mirrored: a popup only takes on the window's
    // mirroring once it is open, which is too late for openAt
    readonly property bool rightToLeft: Application.layoutDirection === Qt.RightToLeft

    // Opens at (x, y) in item's coordinates, down and to the right of that
    // point (to the left in right-to-left languages). Opened from the
    // keyboard, it starts with the first item highlighted.
    function openAt(item, x, y, fromKeyboard) {
        const point = item.mapToItem(parent, x, y)
        menu.x = Math.round(rightToLeft ? point.x - width : point.x)
        menu.y = Math.round(point.y)
        highlighted = fromKeyboard ? nextChoosable(-1, 1) : -1
        open()
    }

    // Opens with its bottom at (x, y) in item's coordinates, for a menu
    // that belongs to something near the bottom of the window
    function openAbove(item, x, y, fromKeyboard) {
        const rows = entries.reduce((sum, entry) => sum + 32 + (entry.dividerAbove ? 9 : 0), 0)
        openAt(item, x, y - rows - topPadding - bottomPadding, fromKeyboard)
    }

    function choose(index) {
        if (index < 0 || index >= entries.length || entries[index].disabled)
            return
        const id = entries[index].id
        close()
        chosen(id)
    }

    function textWidth(entry) {
        return metrics.advanceWidth(entry.text)
               + (entry.detail ? 24 + detailMetrics.advanceWidth(entry.detail) + (entry.detailIconPath ? 18 : 0) : 0)
    }

    // The next item that can be chosen, going by step (1 or -1) from index
    function nextChoosable(index, step) {
        for (let i = 1; i <= entries.length; ++i) {
            const next = (index + step * i + entries.length * 2) % entries.length
            if (!entries[next].disabled)
                return next
        }
        return -1
    }

    parent: T.Overlay.overlay
    padding: 4
    margins: 8  // stays this far inside the window
    focus: true
    implicitWidth: Math.min(420, Math.max(180, 64 + Math.max(0, ...entries.map(textWidth))))
    implicitHeight: column.implicitHeight + topPadding + bottomPadding
    transformOrigin: rightToLeft ? Item.TopRight : Item.TopLeft

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Theme.quick }
        NumberAnimation {
            property: "scale"
            from: 0.94
            to: 1
            duration: Theme.quick
            easing.type: Easing.OutCubic
        }
    }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 80 } }

    background: PopupBackground { }

    FontMetrics {
        id: metrics
        font.family: Theme.fontFamily
        font.pixelSize: 13
    }
    FontMetrics {
        id: detailMetrics
        font.family: Theme.fontFamily
        font.pixelSize: 11
    }

    contentItem: Column {
        id: column
        focus: true

        Keys.onUpPressed: menu.highlighted = menu.nextChoosable(menu.highlighted < 0 ? 0 : menu.highlighted, -1)
        Keys.onDownPressed: menu.highlighted = menu.nextChoosable(menu.highlighted, 1)
        Keys.onReturnPressed: menu.choose(menu.highlighted)
        Keys.onEnterPressed: menu.choose(menu.highlighted)
        Keys.onSpacePressed: menu.choose(menu.highlighted)

        Repeater {
            model: menu.entries

            delegate: Column {
                id: entry

                required property int index
                required property var modelData
                readonly property bool highlighted: menu.highlighted === index
                readonly property bool disabled: modelData.disabled === true
                readonly property color contentColor:
                    disabled ? Theme.textSecondary
                    : highlighted && Theme.highContrast ? Theme.selectedText
                    : modelData.danger ? Theme.danger
                    : Theme.textPrimary

                width: column.width

                Item {
                    width: parent.width
                    height: 9
                    visible: entry.modelData.dividerAbove === true

                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width - 8
                        height: 1
                        color: Theme.popupBorder
                    }
                }

                Rectangle {
                    objectName: menu.objectName + "-" + entry.modelData.id
                    width: parent.width
                    height: 32
                    radius: 4
                    color: entry.highlighted ? Theme.itemSelected : "transparent"

                    Accessible.role: Accessible.MenuItem
                    Accessible.name: entry.modelData.text + (entry.modelData.detail ? ", " + entry.modelData.detail : "")
                    Accessible.onPressAction: menu.choose(entry.index)

                    Icon {
                        id: entryIcon
                        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
                        path: entry.modelData.iconPath
                        color: entry.contentColor
                    }
                    UiText {
                        anchors {
                            left: entryIcon.right
                            leftMargin: 10
                            right: detailRow.visible ? detailRow.left : parent.right
                            rightMargin: detailRow.visible ? 12 : 10
                            verticalCenter: parent.verticalCenter
                        }
                        text: entry.modelData.text
                        color: entry.contentColor
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                    Row {
                        id: detailRow
                        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                        visible: (entry.modelData.detail ?? "") !== ""
                        spacing: 4

                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: (entry.modelData.detailIconPath ?? "") !== ""
                            path: entry.modelData.detailIconPath ?? ""
                            size: 14
                            color: Theme.textSecondary
                        }
                        UiText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: entry.modelData.detail ?? ""
                            color: Theme.textSecondary
                            font.pixelSize: 11
                        }
                    }

                    // A MouseArea, not a TapHandler: it keeps the click,
                    // so nothing under the menu gets it too
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: if (!entry.disabled) menu.highlighted = entry.index
                        onExited: if (menu.highlighted === entry.index) menu.highlighted = -1
                        onClicked: menu.choose(entry.index)
                    }
                }
            }
        }
    }
}
