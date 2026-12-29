pragma Singleton

import Quickshell
import QtQuick
import qs.LauncherApp

// The installed applications: the list, searching it, starting one of them and
// the pinned favourites.
Singleton {
    id: root

    // Every visible desktop entry with the lowercased texts the search looks at,
    // sorted by name. Built once and rebuilt when an app is (un)installed.
    readonly property var all: {
        const entries = DesktopEntries.applications.values
        let list = []
        for (let i = 0; i < entries.length; i++) {
            const e = entries[i]
            if (e.noDisplay || !e.name)
                continue
            list.push({
                "id": e.id,
                "entry": e,
                "name": e.name,
                "description": e.genericName || e.comment || "",
                "searchName": e.name.toLowerCase(),
                "searchMore": [e.genericName, (e.keywords ?? []).join(" "), e.id]
                    .join(" ").toLowerCase(),
                "searchComment": `${e.comment ?? ""}`.toLowerCase()
            })
        }
        return list.sort((a, b) => a.name.localeCompare(b.name))
    }

    // --- SEARCH ---
    // How well one search word matches an app, 0 = not at all.
    function scoreWord(app, word: string): int {
        const name = app.searchName
        const at = name.indexOf(word)
        if (at === 0)
            return name.length === word.length ? 100 : 90
        if (at > 0)
            return /[\s\-_.(]/.test(name[at - 1]) ? 80 : 60
        if (app.searchMore.indexOf(word) >= 0)
            return 40
        // Letters in order, starting with the name's first one ("ffx").
        if (word.length > 1 && word[0] === name[0]) {
            let n = 0
            for (let i = 0; i < name.length && n < word.length; i++)
                if (name[i] === word[n])
                    n++
            if (n === word.length)
                return 20
        }
        return app.searchComment.indexOf(word) >= 0 ? 10 : 0
    }

    // The apps matching every word of the query, best match first.
    function search(query: string): var {
        const words = query.toLowerCase().split(/\s+/).filter(w => w !== "")
        if (words.length === 0)
            return root.all
        let hits = []
        for (let i = 0; i < root.all.length; i++) {
            let score = 0
            for (let w = 0; w < words.length; w++) {
                const s = root.scoreWord(root.all[i], words[w])
                if (s === 0) {
                    score = 0
                    break
                }
                score += s
            }
            if (score > 0)
                hits.push({ "app": root.all[i], "score": score, "order": i })
        }
        hits.sort((a, b) => b.score - a.score || a.order - b.order)
        return hits.map(h => h.app)
    }

    // --- ICONS ---
    // The provider prefix and query string a desktop entry may carry are
    // stripped, the same way the ML4W Dock does it.
    function iconFor(entry: var): string {
        const name = `${entry?.icon ?? ""}`.trim()
            .replace(/^image:\/\/icon\//, "").split("?")[0].trim()
        return Quickshell.iconPath(name || "application-x-executable",
            "application-x-executable")
    }

    // --- LAUNCHING ---
    function launch(entry: var): void {
        if (!entry)
            return
        if (entry.runInTerminal)
            root.launchInTerminal(entry.command, entry.workingDirectory)
        else
            entry.execute()
    }

    // DesktopEntry.execute() ignores Terminal=true, so a terminal is started
    // here. See launcher.terminalCommand in config.json for the order.
    function launchInTerminal(command: var, directory: string): void {
        Quickshell.execDetached({
            "command": ["bash", "-c",
                't="$1"; shift; s="$HOME/.config/ml4w/settings/terminal.sh";'
                + ' if [ -z "$t" ] && [ -r "$s" ]; then'
                + ' t="$(grep -vE "^[[:space:]]*(#|$)" "$s" | head -n1)"; t="${t%\\"\\$@\\"*}"; fi;'
                + ' t="${t/#\\~/$HOME}";'
                + ' for c in "$t" "$TERMINAL" xdg-terminal-exec kitty foot alacritty'
                + ' ghostty wezterm konsole xterm; do'
                + ' [ -n "$c" ] && command -v "${c%% *}" >/dev/null 2>&1 || continue;'
                + ' [ "$c" = xdg-terminal-exec ] && exec xdg-terminal-exec "$@";'
                + ' read -ra a <<<"$c"; exec "${a[@]}" -e "$@"; done;'
                + ' notify-send "ML4W Launcher" "No terminal found to run $1"',
                "launcher-terminal",
                LauncherSettings.settings.launcher.terminalCommand || ""]
                .concat(Array.from(command)),
            "workingDirectory": directory || Quickshell.env("HOME")
        })
    }

    // --- PINNED APPS ---
    // The desktop entry for a pinned id. An id written by hand may also be an
    // executable name ("claude-desktop") that heuristicLookup does not match.
    function lookupEntry(appId: string): var {
        if (!appId)
            return null
        const direct = DesktopEntries.heuristicLookup(appId)
        if (direct)
            return direct
        const wanted = appId.toLowerCase()
        for (let i = 0; i < root.all.length; i++) {
            const command = root.all[i].entry.command
            if (command && command.length > 0
                    && `${command[0]}`.split("/").pop().toLowerCase() === wanted)
                return root.all[i].entry
        }
        return null
    }

    // The pinned apps in their stored order, as { stored, entry }. Ids without
    // an installed app are skipped here but stay in the settings file.
    readonly property var pinned: {
        root.all   // re-run when the entry index updates
        const ids = LauncherSettings.settings.apps.pinned
        let seen = ({})
        let list = []
        for (let i = 0; i < ids.length; i++) {
            const entry = root.lookupEntry(ids[i])
            if (!entry || seen[entry.id])
                continue
            seen[entry.id] = true
            list.push({ "stored": ids[i], "entry": entry })
        }
        return list
    }

    function isPinned(entry: var): bool {
        return root.pinned.some(p => p.entry.id === entry.id)
    }

    function togglePin(entry: var): void {
        const ids = LauncherSettings.settings.apps.pinned
        if (root.isPinned(entry))
            LauncherSettings.persistPinned(
                ids.filter(id => root.lookupEntry(id)?.id !== entry.id))
        else
            LauncherSettings.persistPinned(ids.concat([entry.id]))
    }

    // Move a pinned app; both arguments are positions in `pinned`.
    function movePinned(from: int, to: int): void {
        const count = root.pinned.length
        if (from === to || from < 0 || to < 0 || from >= count || to >= count)
            return
        let shown = root.pinned.map(p => p.stored)
        const missing = LauncherSettings.settings.apps.pinned
            .filter(id => root.lookupEntry(id) === null)
        shown.splice(to, 0, shown.splice(from, 1)[0])
        LauncherSettings.persistPinned(shown.concat(missing))
    }
}
