# ML4W Launcher

An application launcher for Hyprland and niri built with
[Quickshell](https://quickshell.org), with a search field, pinned apps and a
dmenu mode for your own menus. Part of
[ML4W OS](https://github.com/mylinuxforwork/dotfiles), but it also runs on its
own.

## Installation

```bash
curl -sSL https://raw.githubusercontent.com/mylinuxforwork/ml4w-launcher/main/install.sh | bash
```

The script clones ml4w-launcher into `$HOME/.local/share/ml4w-launcher`, or pulls
the latest version if the folder already exists, and links the `ml4w-launcher`
command into `$HOME/.local/bin`. Run it again to update.

Requires `git` and `quickshell`.

`$HOME/.local/bin` must be in your `$PATH` to run `ml4w-launcher`. If it is not,
add this line to your shell configuration (e.g. `~/.bashrc` or `~/.zshrc`):

```bash
export PATH="$HOME/.local/bin:$PATH"
```

## Start

```bash
ml4w-launcher          # start it; keeps running until it is stopped
ml4w-launcher toggle   # show or hide it
```

`toggle`, `open` and `dmenu` start the launcher if it is not running. Starting it
with your session makes the first opening faster.

Hyprland:

```lua
hl.on("hyprland.start", function ()
  hl.exec_cmd("~/.local/bin/ml4w-launcher")
end)
hl.bind("SUPER + CTRL + RETURN", hl.dsp.exec_cmd("~/.local/bin/ml4w-launcher toggle"))
```

niri (`~/.config/niri/config.kdl`):

```kdl
spawn-at-startup "ml4w-launcher"

binds {
    Mod+Ctrl+Return { spawn "ml4w-launcher" "toggle"; }
}
```

The launcher needs a Wayland compositor that supports wlr-layer-shell. It opens
on the focused monitor.

## Usage

Type to search the names, keywords and descriptions of your applications.

| Key | Action |
|---|---|
| `Up` / `Down`, `CTRL + P` / `CTRL + N`, `CTRL + K` / `CTRL + J` | Move the selection |
| `Left` / `Right` | Move through the pinned apps |
| `Tab` | Switch between the pinned apps and the list |
| `Page Up` / `Page Down` | Move a page |
| `Return` | Start the selected app |
| `CTRL + F` | Pin or unpin the selected app |
| `Escape`, click outside | Close |

Right-click an app to pin or unpin it, or to run one of its own actions such as
"New Private Window". Drag the pinned apps to reorder them.

## dmenu mode

`ml4w-launcher dmenu` shows the lines from stdin as a menu and prints the
selected one:

```bash
choice=$(printf 'Lock\nLogout\nReboot\n' | ml4w-launcher dmenu -p "Session")
```

| Option | Description |
|---|---|
| `-p`, `--prompt <text>` | Text shown in the empty search field |
| `-l`, `--lines <number>` | Maximum number of visible rows |
| `--index` | Print the index of the line (from 0) instead of the line |
| `--custom` | Also accept typed text that is not in the list. `CTRL + Return` prefers it over a matching line. With `--index` it prints `-1` |

The exit code is 1 when nothing was selected.

## Commands

| Command | Description |
|---|---|
| `start` / `stop` / `restart` | Start or stop the launcher |
| `toggle` / `open` / `close` | Show or hide the launcher |
| `dmenu` | Show a menu, see above |
| `reload` | Re-read `config.json` and the theme files |
| `edit` | Open `config.json` in the configured editor |

## Configuration

The launcher reads `~/.config/ml4w-launcher/config.json`. It is created on first
start and merged over the built-in defaults, so it only needs the values you want
to change. Changes apply when the file is saved.
[`LauncherApp/config.json`](LauncherApp/config.json) lists every setting with its
default value.

- `launcher.rows` is the number of visible rows in the list.
- `launcher.terminalCommand` starts apps that run in a terminal. When it is
  empty, the launcher looks for an installed terminal itself.
- `launcher.editorCommand` opens `config.json`. The file path is appended as the
  last argument. If its program is not found, `xdg-open` is used.
- `pinned.show` hides the pinned apps when set to `false`.
- `apps.pinned` are the pinned apps, as desktop entry ids. The launcher updates
  the list when you pin, unpin or reorder apps.
- `theme.colorsFile` is a JSON file of Material color roles (matugen's
  `colors.json` format). The launcher recolors when it changes.
- `theme.opacityFile` is a plain file holding a background opacity in percent
  (0-100), shared with the rest of the ML4W shell. While it holds a number it
  overrides `opacity.normal`. Set it to `""` to always use `opacity.normal`.
- `theme.transparentBorderFile` holds `on` or `off`. On (also when the file is
  missing): the border fades with the background. Off: it stays at 80%.
- `theme.blurFile` holds `on` or `off`. While it is `on` the drop shadow is
  hidden, because the compositor blur would end in a hard edge around it.

### Blur

Blur comes from the compositor. For Hyprland, add a layer rule for the namespace
`ml4w-launcher`, and turn off Hyprland's own animation for it:

```lua
hl.layer_rule({ match = { namespace = "ml4w-launcher" }, blur = true, ignore_alpha = 0.1, no_anim = true })
```

## Wallpaper colors with matugen

To make the launcher follow your wallpaper, have
[matugen](https://github.com/InioX/matugen) write its colors to
`theme.colorsFile`. Add a template to `~/.config/matugen/config.toml`:

```toml
[templates.ml4w_launcher]
input_path  = "./templates/colors.json"
output_path = "~/.config/ml4w-launcher/colors.json"
```

`templates/colors.json` maps each Material color role to its matugen value, e.g.
`"primary": "{{colors.primary.default.hex}}"`. ML4W OS ships a complete
[config and template](https://github.com/mylinuxforwork/dotfiles/tree/main/dotfiles/.config/matugen).

## Uninstall

```bash
curl -sSL https://raw.githubusercontent.com/mylinuxforwork/ml4w-launcher/main/uninstall.sh | bash
```

Stops the launcher and removes `$HOME/.local/share/ml4w-launcher` and the
`ml4w-launcher` command in `$HOME/.local/bin`. Your configuration in
`~/.config/ml4w-launcher` is kept.
