pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Templates as T
import LEVAx

// The menu for one chat: pin or unpin it, or delete it. The arrow keys
// move through it, Return chooses, Escape closes.
T.Popup {
    id: menu

    property string chatId
    property string chatTitle
    property bool chatPinned
    property int highlighted: -1  // the row under the pointer or the arrow keys

    signal pinToggled(string chatId, bool pinned)
    signal deleteChosen(string chatId, string title)

    readonly property var rows: [
        { text: chatPinned ? "Unpin" : "Pin", icon: Icons.pin, danger: false },
        { text: "Delete", icon: Icons.trash, danger: true },
    ]

    // Opens the menu for a chat at (x, y) in item's coordinates. Opened from
    // the keyboard, it starts with the first row highlighted.
    function openFor(item, x, y, chatId, title, pinned, fromKeyboard) {
        const point = item.mapToItem(menu.parent, x, y)
        menu.x = Math.round(point.x)
        menu.y = Math.round(point.y)
        menu.chatId = chatId
        menu.chatTitle = title
        menu.chatPinned = pinned
        menu.highlighted = fromKeyboard ? 0 : -1
        menu.open()
    }

    function trigger(row) {
        if (row < 0 || row >= rows.length)
            return
        close()
        if (row === 0)
            pinToggled(chatId, !chatPinned)
        else
            deleteChosen(chatId, chatTitle)
    }

    padding: 4
    margins: 8  // stays this far inside the window
    focus: true
    implicitWidth: 168
    implicitHeight: column.implicitHeight + topPadding + bottomPadding

    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 100 } }
    exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: 80 } }

    background: Rectangle {
        radius: 8
        color: Theme.popupBackground
        border.color: Theme.popupBorder
    }

    contentItem: Column {
        id: column
        focus: true

        Keys.onUpPressed: menu.highlighted = menu.highlighted <= 0 ? menu.rows.length - 1
                                                                   : menu.highlighted - 1
        Keys.onDownPressed: menu.highlighted = (menu.highlighted + 1) % menu.rows.length
        Keys.onReturnPressed: menu.trigger(menu.highlighted)
        Keys.onEnterPressed: menu.trigger(menu.highlighted)
        Keys.onSpacePressed: menu.trigger(menu.highlighted)

        Repeater {
            model: menu.rows

            delegate: Rectangle {
                id: row

                required property int index
                required property var modelData
                readonly property bool highlighted: menu.highlighted === index
                readonly property color contentColor:
                    highlighted && Theme.highContrast ? Theme.selectedText
                    : modelData.danger ? Theme.danger
                    : Theme.textPrimary

                objectName: "chatMenuRow" + index
                width: column.width
                height: 32
                radius: 4
                color: highlighted ? Theme.itemSelected : "transparent"

                Accessible.role: Accessible.MenuItem
                Accessible.name: modelData.text
                Accessible.onPressAction: menu.trigger(index)

                Icon {
                    id: rowIcon
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    path: row.modelData.icon
                    color: row.contentColor
                }
                UiText {
                    anchors { left: rowIcon.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
                    text: row.modelData.text
                    color: row.contentColor
                    font.pixelSize: 13
                }

                HoverHandler {
                    onHoveredChanged: {
                        if (hovered)
                            menu.highlighted = row.index
                        else if (menu.highlighted === row.index)
                            menu.highlighted = -1
                    }
                }
                TapHandler {
                    onTapped: menu.trigger(row.index)
                }
            }
        }
    }
}
