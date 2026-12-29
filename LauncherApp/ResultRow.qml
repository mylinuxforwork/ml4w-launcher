import QtQuick
import qs.LauncherApp

// One row of the list: an app with its icon and description, or a plain line of
// text in dmenu mode.
Item {
    id: row

    property string label: ""
    property string description: ""
    property string iconSource: ""
    property int iconSize: 28
    property bool selected: false

    signal hovered(real sceneX, real sceneY)
    signal clicked()
    signal menuRequested(real sceneX, real sceneY)

    Rectangle {
        anchors.fill: parent
        radius: 8
        color: LauncherTheme.primary
        opacity: row.selected ? 0.25 : 0
    }

    Image {
        id: icon
        visible: row.iconSource !== ""
        anchors.verticalCenter: parent.verticalCenter
        x: 10
        width: visible ? row.iconSize : 0
        height: row.iconSize
        sourceSize.width: row.iconSize * 2
        sourceSize.height: row.iconSize * 2
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        source: row.iconSource
    }

    Text {
        id: labelText
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: icon.right
        anchors.leftMargin: icon.visible ? 12 : 0
        width: Math.min(implicitWidth, row.width - x - 12)
        text: row.label
        // Entries are arbitrary text; never interpret markup in them.
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: LauncherTheme.on_surface
        font.family: LauncherTheme.fontFamily
        font.pixelSize: 15
    }

    Text {
        anchors.baseline: labelText.baseline
        anchors.left: labelText.right
        anchors.leftMargin: 12
        anchors.right: parent.right
        anchors.rightMargin: 12
        visible: row.description !== "" && width > 40
        horizontalAlignment: Text.AlignRight
        text: row.description
        textFormat: Text.PlainText
        maximumLineCount: 1
        elide: Text.ElideRight
        color: LauncherTheme.on_surface_variant
        opacity: 0.8
        font.family: LauncherTheme.fontFamily
        font.pixelSize: 13
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onPositionChanged: mouse => {
            const p = mouseArea.mapToItem(null, mouse.x, mouse.y)
            row.hovered(p.x, p.y)
        }
        onClicked: mouse => {
            const p = mouseArea.mapToItem(null, mouse.x, mouse.y)
            if (mouse.button === Qt.RightButton)
                row.menuRequested(p.x, p.y)
            else
                row.clicked()
        }
    }
}
