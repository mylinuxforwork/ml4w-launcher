pragma Singleton

import Quickshell
import Quickshell.Io

// The launcher's settings file, its parsed contents and the writes back into it:
//
//   ~/.config/ml4w-launcher/config.json
//
// It is created (empty) on first start and merged over the built-in defaults,
// so a partial or empty file still leaves every value defined. The only thing
// the launcher writes itself is the pinned app list. LauncherApp/config.json
// documents these defaults and must be kept in sync with them.
Singleton {
    id: root

    readonly property var defaultSettings: ({
        "launcher": { "width": 640, "rows": 8, "iconSize": 28,
                      "placeholder": "Search applications",
                      "terminalCommand": "",
                      "editorCommand": "~/.config/ml4w/settings/editor.sh" },
        "pinned":   { "show": true, "iconSize": 40 },
        "card":     { "radius": 16, "padding": 16, "animationDuration": 150 },
        "border":   { "width": 2, "colorTop": "", "colorBottom": "" },
        "opacity":  { "normal": 0.9 },
        "theme":    { "colorsFile": "~/.config/ml4w-launcher/colors.json",
                      "opacityFile": "~/.config/ml4w/settings/quickshell-opacity",
                      "transparentBorderFile": "~/.config/ml4w/settings/quickshell-transparent-border",
                      "blurFile": "~/.config/ml4w/settings/quickshell-blur" },
        "apps":     { "pinned": ["firefox", "kitty"] }
    })

    property var settings: defaultSettings

    // The settings file has reported back (loaded, or missing and created), so
    // `settings` holds the values from disk. The window waits for this.
    property bool ready: false

    // Guards the create pass below so a file that cannot be written (read-only
    // home, no permissions) does not retry on every reload.
    property bool seeded: false

    FileView {
        id: settingsFile
        path: Quickshell.env("HOME") + "/.config/ml4w-launcher/config.json"
        blockLoading: true
        watchChanges: true
        printErrors: false
        onFileChanged: settingsFile.reload()
        onLoaded: { root.applySettings(); root.ready = true }
        onLoadFailed: {
            // First miss: create the file, then come back through reload().
            // Qt.callLater because this can fire while the component is still
            // being built, before seedProc exists.
            if (!root.seeded) {
                root.seeded = true
                Qt.callLater(function() { seedProc.running = true })
                return
            }
            root.applySettings()
            root.ready = true
        }
    }

    // FileView only writes files, it does not create the directory.
    Process {
        id: seedProc
        command: ["bash", "-c",
            'd="$HOME/.config/ml4w-launcher"; f="$d/config.json";'
            + ' mkdir -p "$d" || exit 1;'
            + ' [ -f "$f" ] || printf "{\\n}\\n" > "$f"']
        onExited: settingsFile.reload()
    }

    function reloadSettings(): void {
        settingsFile.reload()
    }

    // Parse a settings document that may carry a /* ... */ comment block and —
    // being hand-edited — trailing commas, which strict JSON.parse rejects.
    // Returns undefined when the text is empty or unparseable. Never throws.
    function parseSettings(src) {
        if (!src)
            return undefined
        const raw = src.replace(/\/\*[\s\S]*?\*\//g, "")
        if (raw.trim() === "")
            return undefined
        try {
            return JSON.parse(raw)
        } catch (e) {
            try {
                return JSON.parse(raw.replace(/,(\s*[}\]])/g, "$1"))
            } catch (e2) {
                console.warn("launcher settings: could not parse the settings"
                    + " file, ignoring it:", e2)
                return undefined
            }
        }
    }

    // Rebuild the settings object: the built-in defaults with the file merged
    // on top. An explicit text can be passed (e.g. right after a write) so the
    // merge does not depend on the FileView having refreshed yet.
    function applySettings(text): void {
        let merged = JSON.parse(JSON.stringify(root.defaultSettings))
        const parsed = parseSettings(text !== undefined ? text : settingsFile.text())
        for (let group in parsed ?? {})
            if (merged[group] !== undefined)
                for (let key in parsed[group])
                    merged[group][key] = parsed[group][key]
        if (!Array.isArray(merged.apps.pinned))
            merged.apps.pinned = []
        root.settings = merged
    }

    // Persist the pinned app list. This rewrites the JSON document, so a comment
    // block in the file is lost on the first pin/unpin. An unparseable,
    // non-empty file is left untouched.
    function persistPinned(list): void {
        const src = settingsFile.text()
        let obj = root.parseSettings(src)
        if (obj === undefined && src && src.trim() !== "") {
            console.warn("launcher settings: the settings file is not valid"
                + " JSON; not writing the pinned list.")
            return
        }
        if (typeof obj !== "object" || obj === null)
            obj = {}
        if (obj.apps === undefined)
            obj.apps = {}
        obj.apps.pinned = list
        const updated = JSON.stringify(obj, null, 4) + "\n"
        settingsFile.setText(updated)
        applySettings(updated)
    }

    // Open the settings file in launcher.editorCommand, which gets the file path
    // as its last argument. An empty command, or one whose program is not found,
    // falls back to xdg-open. The command is passed as an argument rather than
    // spliced into the script, so quotes in it cannot break the fallback logic.
    function editConfig(): void {
        Quickshell.execDetached(["bash", "-c",
            'f="$HOME/.config/ml4w-launcher/config.json"; c="${1/#\\~/$HOME}";'
            + ' if [ -n "$c" ] && command -v "${c%% *}" >/dev/null 2>&1;'
            + ' then eval "$c \\"\\$f\\""; else exec xdg-open "$f"; fi',
            "launcher-edit", root.settings.launcher.editorCommand || ""])
    }
}
