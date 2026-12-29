import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Effects
import qs.LauncherApp

// The launcher: a card with a search field, the pinned apps and the list of
// applications. In dmenu mode the list holds the lines handed in by the caller
// and there are no pinned apps.
//
// `screen` is left unset on purpose: the compositor then puts the window on the
// focused monitor.
PanelWindow {
    id: root

    // The dmenu call to show, or null for the application launcher. See
    // LauncherLoader.request.
    property var request: null
    readonly property bool dmenu: root.request !== null

    // The launcher is done and wants to be closed. The answer is only used in
    // dmenu mode, see LauncherLoader.finish.
    signal finished(string answer)

    readonly property var settings: LauncherSettings.settings

    WlrLayershell.layer: WlrLayer.Overlay
    // Lets the compositor's layer rules match the launcher (blur, animation).
    WlrLayershell.namespace: "ml4w-launcher"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    // Covers the whole screen, so a click outside the card closes it.
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // --- CONTENT ---
    FileView {
        id: inputFile
        path: root.dmenu ? root.request.dir + "/input" : ""
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: promptFile
        path: root.dmenu ? root.request.dir + "/prompt" : ""
        blockLoading: true
        printErrors: false
    }

    // The lines of the dmenu call. `index` counts every line of the input,
    // which is how the caller finds the original line again.
    readonly property var lines: {
        if (!root.dmenu)
            return []
        const text = inputFile.text()
        if (text === "")
            return []
        return text.replace(/\n$/, "").split("\n").map((line, i) => ({
            "index": i, "name": line, "searchName": line.toLowerCase()
        }))
    }

    readonly property string query: searchInput.text

    readonly property var results: {
        if (!root.dmenu)
            return Apps.search(root.query)
        const words = root.query.toLowerCase().split(/\s+/).filter(w => w !== "")
        return words.length === 0 ? root.lines : root.lines.filter(
            line => words.every(w => line.searchName.indexOf(w) >= 0))
    }

    readonly property bool showPinned: !root.dmenu && root.query === ""
        && root.settings.pinned.show && Apps.pinned.length > 0

    // --- SELECTION ---
    // Either in the pinned apps or in the list; -1 while there is nothing.
    property bool inPinned: false
    property int selectedIndex: 0
    readonly property int sectionCount: root.inPinned
        ? Apps.pinned.length : root.results.length

    function select(pinned: bool, index: int): void {
        root.inPinned = pinned
        root.selectedIndex = index
        if (!pinned && index >= 0)
            list.positionViewAtIndex(index, ListView.Contain)
    }

    function selectFirst(): void {
        root.select(root.showPinned, 0)
        list.positionViewAtBeginning()
    }

    onQueryChanged: { root.closeMenu(); root.selectFirst() }
    // Unpinning the last app removes the section the selection is in.
    onShowPinnedChanged: if (!root.showPinned && root.inPinned) root.selectFirst()
    onSectionCountChanged: if (root.selectedIndex >= root.sectionCount)
        root.selectedIndex = Math.max(0, root.sectionCount - 1)

    Component.onCompleted: {
        root.selectFirst()
        searchInput.forceActiveFocus()
        card.shown = true
    }

    // Up and down: row by row through the pinned apps, then into the list.
    function moveVertical(delta: int): void {
        const columns = pinnedGrid.columns
        if (root.inPinned) {
            const next = root.selectedIndex + delta * columns
            const lastRow = Math.floor((Apps.pinned.length - 1) / columns)
            if (next < 0)
                return
            if (next < Apps.pinned.length)
                root.select(true, next)
            else if (Math.floor(root.selectedIndex / columns) < lastRow)
                root.select(true, Apps.pinned.length - 1)
            else if (root.results.length > 0)
                root.select(false, 0)
            return
        }
        const next = root.selectedIndex + delta
        if (next < 0) {
            if (root.showPinned)
                root.select(true, Math.floor((Apps.pinned.length - 1) / columns) * columns)
            else if (delta === -1)
                root.select(false, root.results.length - 1)
            else
                root.select(false, 0)
        } else if (next >= root.results.length) {
            root.select(false, delta === 1 && !root.showPinned
                ? 0 : root.results.length - 1)
        } else {
            root.select(false, next)
        }
    }

    // Selects what the pointer is on, but only when the pointer really moved:
    // items scrolling or appearing below a resting pointer also report hover.
    property real pointerX: -1
    property real pointerY: -1
    function hoverSelect(pinned: bool, index: int, x: real, y: real): void {
        const known = root.pointerX >= 0
        const moved = Math.abs(x - root.pointerX) + Math.abs(y - root.pointerY) >= 1
        root.pointerX = x
        root.pointerY = y
        if (known && moved && !contextMenu.visible) {
            root.inPinned = pinned
            root.selectedIndex = index
        }
    }

    // --- ACTIONS ---
    readonly property var selectedEntry: {
        if (root.dmenu)
            return null
        const item = root.inPinned ? Apps.pinned[root.selectedIndex]
                                   : root.results[root.selectedIndex]
        return item ? item.entry : null
    }

    function launch(entry: var): void {
        if (!entry)
            return
        // Close first, so the keyboard is free when the app's window opens. The
        // launch itself does not depend on this window, which is gone by then.
        root.finished("")
        Apps.launch(entry)
    }

    function accept(typedText: bool): void {
        if (!root.dmenu) {
            root.launch(root.selectedEntry)
            return
        }
        const line = root.results[root.selectedIndex]
        if (root.request.custom && (typedText || !line)) {
            if (root.query !== "")
                root.finished("t" + root.query)
        } else if (line) {
            root.finished("i" + line.index)
        }
    }

    // --- CONTEXT MENU ---
    function openMenu(entry: var, x: real, y: real): void {
        let actions = [
            { "label": "Launch", "callback": () => root.launch(entry) },
            { "label": Apps.isPinned(entry) ? "Unpin from Launcher"
                                            : "Pin to Launcher",
              "callback": () => Apps.togglePin(entry) }
        ]
        // The app's own actions, e.g. "New Private Window".
        const extra = entry.actions ?? []
        for (let i = 0; i < extra.length; i++) {
            const action = extra[i]
            actions.push({ "label": action.name, "callback": () => {
                root.finished("")
                action.execute()
            } })
        }
        contextMenu.actions = actions
        contextMenu.x = Math.max(8, Math.min(root.width - contextMenu.width - 8, x))
        contextMenu.y = Math.max(8, Math.min(root.height - contextMenu.height - 8, y))
        contextMenu.visible = true
    }

    function closeMenu(): void {
        contextMenu.visible = false
    }

    // Click outside the card to close.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: root.finished("c")
    }

    // ==========================================
    // CARD
    // ==========================================
    Item {
        id: card

        property bool shown: false

        readonly property int padding: root.settings.card.padding
        readonly property int rowHeight: root.dmenu
            ? 38 : Math.max(38, root.settings.launcher.iconSize + 16)
        // dmenu menus are as tall as their entries need, up to the maximum. The
        // height does not follow the search, so the card stays still.
        readonly property int rows: {
            const wanted = Math.max(1, (root.dmenu && root.request.rows > 0)
                ? root.request.rows : root.settings.launcher.rows)
            return root.dmenu
                ? Math.max(1, Math.min(wanted, root.lines.length)) : wanted
        }

        // Kept while searching hides the pinned apps: the list uses their room.
        readonly property int pinnedHeight: root.dmenu
            || !root.settings.pinned.show || Apps.pinned.length === 0
            ? 0 : pinnedGrid.implicitHeight + 13

        anchors.centerIn: parent
        width: Math.min(root.settings.launcher.width, parent.width - 40)
        height: Math.min(parent.height - 40, 2 * card.padding + searchBar.height
            + 12 + card.pinnedHeight + card.rows * card.rowHeight)

        opacity: card.shown ? 1 : 0
        scale: card.shown ? 1 : 0.97

        Behavior on opacity {
            NumberAnimation {
                duration: root.settings.card.animationDuration
                easing.type: Easing.OutQuint
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: root.settings.card.animationDuration
                easing.type: Easing.OutQuint
            }
        }

        RectangularShadow {
            // Hidden while blur is on: the blur would end in a hard edge around
            // the background (see LauncherTheme.blurEnabled).
            visible: !LauncherTheme.blurEnabled
            anchors.fill: parent
            radius: root.settings.card.radius
            blur: 15
            color: Qt.rgba(LauncherTheme.shadow.r, LauncherTheme.shadow.g,
                LauncherTheme.shadow.b, 0.4)
        }

        LauncherBackground {
            anchors.fill: parent
            radius: root.settings.card.radius
            borderWidth: root.settings.border.width
            fillOpacity: LauncherTheme.globalOpacity >= 0
                ? LauncherTheme.globalOpacity / 100
                : root.settings.opacity.normal
            colorTop: root.settings.border.colorTop !== ""
                ? root.settings.border.colorTop : LauncherTheme.primary
            colorBottom: root.settings.border.colorBottom !== ""
                ? root.settings.border.colorBottom : LauncherTheme.on_primary
        }

        // Swallow clicks on the card so they do not close the launcher.
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        // --- SEARCH FIELD ---
        Rectangle {
            id: searchBar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: card.padding
            height: 44
            radius: 10
            color: Qt.alpha(LauncherTheme.surface_container_high, 0.6)

            // Magnifying glass, drawn so it needs no icon font or file.
            Item {
                id: glass
                anchors.verticalCenter: parent.verticalCenter
                x: 14
                width: 18
                height: 18

                Rectangle {
                    width: 13
                    height: 13
                    radius: width / 2
                    color: "transparent"
                    border.width: 2
                    border.color: LauncherTheme.primary
                }
                Rectangle {
                    x: 10
                    y: 13
                    width: 7
                    height: 2
                    radius: 1
                    rotation: 45
                    color: LauncherTheme.primary
                }
            }

            TextInput {
                id: searchInput
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: glass.right
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 14
                clip: true
                focus: true
                color: LauncherTheme.on_surface
                selectionColor: LauncherTheme.primary
                selectedTextColor: LauncherTheme.on_primary
                font.family: LauncherTheme.fontFamily
                font.pixelSize: 16

                Keys.priority: Keys.BeforeItem
                Keys.onPressed: event => {
                    const ctrl = event.modifiers & Qt.ControlModifier
                    event.accepted = true
                    if (event.key === Qt.Key_Escape) {
                        if (contextMenu.visible)
                            root.closeMenu()
                        else
                            root.finished("c")
                        return
                    }
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)
                        root.accept(ctrl !== 0)
                    else if (event.key === Qt.Key_Down
                            || (ctrl && (event.key === Qt.Key_N || event.key === Qt.Key_J)))
                        root.moveVertical(1)
                    else if (event.key === Qt.Key_Up
                            || (ctrl && (event.key === Qt.Key_P || event.key === Qt.Key_K)))
                        root.moveVertical(-1)
                    else if (event.key === Qt.Key_PageDown)
                        root.moveVertical(root.inPinned ? 1 : card.rows)
                    else if (event.key === Qt.Key_PageUp)
                        root.moveVertical(root.inPinned ? -1 : -card.rows)
                    else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
                        if (root.showPinned)
                            root.select(!root.inPinned, 0)
                    } else if (root.inPinned && event.key === Qt.Key_Right)
                        root.selectedIndex = Math.min(Apps.pinned.length - 1,
                            root.selectedIndex + 1)
                    else if (root.inPinned && event.key === Qt.Key_Left)
                        root.selectedIndex = Math.max(0, root.selectedIndex - 1)
                    else if (ctrl && event.key === Qt.Key_F) {
                        if (root.selectedEntry)
                            Apps.togglePin(root.selectedEntry)
                    } else {
                        event.accepted = false
                        return
                    }
                    root.closeMenu()
                }

                Text {
                    anchors.fill: parent
                    visible: searchInput.text === ""
                    text: root.dmenu ? promptFile.text().trim()
                                     : root.settings.launcher.placeholder
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: LauncherTheme.on_surface_variant
                    font: searchInput.font
                }
            }
        }

        // --- PINNED APPS ---
        PinnedGrid {
            id: pinnedGrid
            anchors.top: searchBar.bottom
            anchors.topMargin: 6
            anchors.left: searchBar.left
            anchors.right: searchBar.right
            height: implicitHeight
            visible: root.showPinned
            iconSize: root.settings.pinned.iconSize
            selectedIndex: root.inPinned ? root.selectedIndex : -1

            onHovered: (index, x, y) => root.hoverSelect(true, index, x, y)
            onLaunchRequested: entry => root.launch(entry)
            onMenuRequested: (entry, x, y) => root.openMenu(entry, x, y)
        }

        Rectangle {
            id: divider
            visible: root.showPinned
            anchors.top: pinnedGrid.bottom
            anchors.topMargin: 6
            anchors.left: searchBar.left
            anchors.right: searchBar.right
            height: 1
            color: LauncherTheme.outline_variant
        }

        // --- LIST ---
        ListView {
            id: list
            anchors.top: root.showPinned ? divider.bottom : searchBar.bottom
            anchors.topMargin: root.showPinned ? 6 : 12
            anchors.left: searchBar.left
            anchors.right: searchBar.right
            anchors.bottom: parent.bottom
            anchors.bottomMargin: card.padding
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.results

            delegate: ResultRow {
                id: resultRow
                required property var modelData
                required property int index

                width: list.width
                height: card.rowHeight
                label: resultRow.modelData.name
                description: resultRow.modelData.description ?? ""
                iconSource: root.dmenu ? "" : Apps.iconFor(resultRow.modelData.entry)
                iconSize: root.settings.launcher.iconSize
                selected: !root.inPinned && root.selectedIndex === resultRow.index

                onHovered: (x, y) => root.hoverSelect(false, resultRow.index, x, y)
                onClicked: {
                    root.select(false, resultRow.index)
                    root.accept(false)
                }
                onMenuRequested: (x, y) => {
                    if (root.dmenu)
                        return
                    root.select(false, resultRow.index)
                    root.openMenu(resultRow.modelData.entry, x, y)
                }
            }
        }

        Text {
            anchors.centerIn: list
            visible: root.results.length === 0
            text: "No results"
            color: LauncherTheme.on_surface_variant
            font.family: LauncherTheme.fontFamily
            font.pixelSize: 15
        }
    }

    // ==========================================
    // CONTEXT MENU
    // ==========================================
    // While it is open, a click anywhere else only closes the menu.
    MouseArea {
        anchors.fill: parent
        enabled: contextMenu.visible
        visible: enabled
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: root.closeMenu()
    }

    LauncherMenu {
        id: contextMenu
        onCloseRequested: root.closeMenu()
    }
}
