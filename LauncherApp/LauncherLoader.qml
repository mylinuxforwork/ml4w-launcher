import Quickshell
import Quickshell.Io
import QtQuick
import qs.LauncherApp

// Owns the launcher's lifecycle and its IPC. The window exists only while the
// launcher is open, so every opening starts fresh on the focused monitor and a
// closed launcher keeps no surface on the screen.
Scope {
    id: root

    property bool isOpen: false

    // The dmenu call being shown, or null for the application launcher:
    //   { dir, rows, custom }
    // `dir` is created by bin/ml4w-launcher and holds the call's files:
    //   input   the entries, one per line
    //   prompt  the placeholder of the search field
    //   output  a FIFO the answer is written to
    property var request: null

    // Loaded with the launcher rather than with its first window, so the first
    // opening does not wait for the application index.
    readonly property int appCount: Apps.all.length

    // Every way of closing ends here. The answer is one line: "i<index>" for an
    // entry, "t<text>" for typed text, "c" for cancelled.
    function finish(answer: string): void {
        const request = root.request
        root.isOpen = false
        root.request = null
        // Opened read-write, so this never blocks if the caller is gone.
        if (request)
            Quickshell.execDetached(["bash", "-c",
                '[ -p "$1/output" ] && printf "%s\\n" "$2" 1<>"$1/output"',
                "launcher-answer", request.dir, answer])
    }

    IpcHandler {
        target: "launcher"

        function toggle(): void {
            if (root.isOpen)
                root.finish("c")
            else
                root.isOpen = true
        }
        function open(): void {
            if (root.request)
                root.finish("c")
            root.isOpen = true
        }
        function close(): void { root.finish("c") }

        // Used by `ml4w-launcher dmenu`. rows = 0 uses launcher.rows. Returns
        // the process id, which the caller watches while it waits.
        function dmenu(dir: string, rows: int, custom: bool): int {
            root.finish("c")
            root.request = { "dir": dir, "rows": rows, "custom": custom }
            root.isOpen = true
            return Quickshell.processId
        }
        // The caller of a dmenu went away: close it if it is still shown.
        function cancel(dir: string): void {
            if (root.request && root.request.dir === dir)
                root.finish("c")
        }

        // Re-read config.json and the theme files.
        function reload(): void {
            LauncherSettings.reloadSettings()
            LauncherTheme.reload()
        }
        // Open config.json in launcher.editorCommand (or xdg-open).
        function edit(): void { LauncherSettings.editConfig() }
    }

    LazyLoader {
        active: root.isOpen && LauncherSettings.ready

        LauncherWindow {
            request: root.request
            onFinished: answer => root.finish(answer)
        }
    }
}
