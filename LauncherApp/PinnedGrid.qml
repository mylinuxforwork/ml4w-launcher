import QtQuick
import qs.LauncherApp

// The pinned apps, wrapping into further rows when they do not fit into one.
// Drag an app to reorder them.
Item {
    id: grid

    property int iconSize: 40
    // Position of the app selected with the keyboard or pointer, -1 = none.
    property int selectedIndex: -1

    readonly property int count: Apps.pinned.length
    readonly property int slotHeight: grid.iconSize + 36
    readonly property int columns: Math.max(1,
        Math.floor(grid.width / (grid.iconSize + 40)))
    readonly property real slotWidth: grid.width / grid.columns

    signal hovered(int index, real sceneX, real sceneY)
    signal launchRequested(var entry)
    signal menuRequested(var entry, real sceneX, real sceneY)

    implicitHeight: Math.ceil(grid.count / grid.columns) * grid.slotHeight

    // --- DRAG TO REORDER ---
    // The list itself is left alone during the drag (changing it would rebuild
    // the item under the pointer); the other apps step aside instead. The new
    // order is written on release.
    property int dragFrom: -1
    property int dragTo: -1
    readonly property bool dragging: grid.dragFrom >= 0

    // Where an app is shown while another one is dragged past it.
    function shownIndex(index: int): int {
        if (!grid.dragging)
            return index
        if (index === grid.dragFrom)
            return grid.dragTo
        if (index > grid.dragFrom && index <= grid.dragTo)
            return index - 1
        if (index < grid.dragFrom && index >= grid.dragTo)
            return index + 1
        return index
    }

    Repeater {
        model: Apps.pinned

        delegate: PinnedItem {
            id: item
            required property var modelData
            required property int index
            readonly property int slot: grid.shownIndex(item.index)
            property real dragX: 0
            property real dragY: 0

            entry: item.modelData.entry
            iconSize: grid.iconSize
            selected: grid.selectedIndex === item.index && !grid.dragging
            dragged: grid.dragFrom === item.index
            width: grid.slotWidth
            height: grid.slotHeight
            z: item.dragged ? 1 : 0
            x: item.dragged ? item.dragX
                : (item.slot % grid.columns) * grid.slotWidth
            y: item.dragged ? item.dragY
                : Math.floor(item.slot / grid.columns) * grid.slotHeight

            // Only while dragging: the apps must not fly into place when the
            // launcher opens or the list changes.
            Behavior on x {
                enabled: grid.dragging && !item.dragged
                NumberAnimation { duration: 200; easing.type: Easing.OutQuint }
            }
            Behavior on y {
                enabled: grid.dragging && !item.dragged
                NumberAnimation { duration: 200; easing.type: Easing.OutQuint }
            }

            MouseArea {
                id: mouseArea
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: item.dragged ? Qt.ClosedHandCursor
                                          : Qt.PointingHandCursor

                // Press position inside the item; the item moves with the drag.
                property real grabX: 0
                property real grabY: 0
                property bool wasDragged: false
                // Pointer travel before a press becomes a drag.
                readonly property int threshold: 8

                onPressed: mouse => {
                    mouseArea.wasDragged = false
                    mouseArea.grabX = mouse.x
                    mouseArea.grabY = mouse.y
                }

                onPositionChanged: mouse => {
                    if (!(mouseArea.pressedButtons & Qt.LeftButton)) {
                        const p = mouseArea.mapToItem(null, mouse.x, mouse.y)
                        grid.hovered(item.index, p.x, p.y)
                        return
                    }
                    if (!item.dragged) {
                        if (grid.count < 2
                                || Math.abs(mouse.x - mouseArea.grabX)
                                 + Math.abs(mouse.y - mouseArea.grabY)
                                    < mouseArea.threshold)
                            return
                        mouseArea.wasDragged = true
                        item.dragX = item.x
                        item.dragY = item.y
                        grid.dragTo = item.index
                        grid.dragFrom = item.index
                    }
                    const p = mouseArea.mapToItem(grid, mouse.x, mouse.y)
                    item.dragX = Math.max(0, Math.min(grid.width - item.width,
                        p.x - mouseArea.grabX))
                    item.dragY = Math.max(0, Math.min(grid.height - item.height,
                        p.y - mouseArea.grabY))
                    const column = Math.round(item.dragX / grid.slotWidth)
                    const row = Math.round(item.dragY / grid.slotHeight)
                    grid.dragTo = Math.min(grid.count - 1,
                        row * grid.columns + column)
                }

                onReleased: mouse => {
                    if (!item.dragged || mouse.button !== Qt.LeftButton)
                        return
                    const from = grid.dragFrom
                    const to = grid.dragTo
                    grid.dragFrom = -1
                    grid.dragTo = -1
                    // Later: this rebuilds the items, including this one.
                    Qt.callLater(() => Apps.movePinned(from, to))
                }

                onCanceled: {
                    grid.dragFrom = -1
                    grid.dragTo = -1
                }

                onClicked: mouse => {
                    if (mouseArea.wasDragged)
                        return
                    if (mouse.button === Qt.RightButton) {
                        const p = mouseArea.mapToItem(null, mouse.x, mouse.y)
                        grid.menuRequested(item.entry, p.x, p.y)
                    } else {
                        grid.launchRequested(item.entry)
                    }
                }
            }
        }
    }
}
