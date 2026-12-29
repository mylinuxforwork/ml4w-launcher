import QtQuick
import qs.LauncherApp

// One pinned app: its icon with the name below. It is placed by PinnedGrid,
// which also owns the drag and drop.
Item {
    id: item

    property var entry: null
    property int iconSize: 40
    property bool selected: false
    property bool dragged: false

    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: 10
        color: LauncherTheme.primary
        opacity: item.selected || item.dragged ? 0.25 : 0

        Behavior on opacity {
            NumberAnimation { duration: 150; easing.type: Easing.OutQuint }
        }
    }

    Image {
        id: icon
        anchors.horizontalCenter: parent.horizontalCenter
        y: 10
        width: item.iconSize
        height: item.iconSize
        sourceSize.width: item.iconSize * 2
        sourceSize.height: item.iconSize * 2
        fillMode: Image.PreserveAspectFit
        source: Apps.iconFor(item.entry)
    }

    Text {
        anchors.top: icon.bottom
        anchors.topMargin: 4
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 6
        horizontalAlignment: Text.AlignHCenter
        text: item.entry ? item.entry.name : ""
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: LauncherTheme.on_surface
        font.family: LauncherTheme.fontFamily
        font.pixelSize: 12
    }
}
