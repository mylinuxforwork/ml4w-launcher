//@ pragma UseQApplication

import Quickshell
import qs.LauncherApp

// Entry point of the ML4W Launcher. Start it with:
//
//   qs -p ~/.local/share/ml4w-launcher
//
// and control it over IPC (qs ipc show lists the functions):
//
//   qs -p ~/.local/share/ml4w-launcher ipc call launcher toggle
ShellRoot {
    // Creates the launcher window only while the launcher is open.
    LauncherLoader {}
}
