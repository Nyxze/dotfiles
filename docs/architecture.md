# Repository architecture

The repository supports two desktop profiles from one shared base:

```text
home/
  common/                   files shared by both desktops, including GTK4 app styling
  arch-hyprland/            Hyprland, the Croissant top strip, nwg, GTK3/Qt desktop overrides
  mint-xfce/                i3 and X11 Croissant backends
platform/
  arch/                     pacman/AUR provisioning
  mint/                     apt provisioning and Quickshell build
system/                     Arch-only root-owned SDDM configuration
```

## User-file layers

`apply-config` copies `home/common` first and then the selected profile. A profile
file at the same relative path deliberately overlays the common one. It copies
individual files only; application-owned siblings below `~/.config` are never
removed.

The state file at `$XDG_STATE_HOME/dotfiles/deployed-files/<profile>` records
the paths and hashes created by a successful deployment. A later deployment may
remove only paths in that state file, and refuses to remove one that the user or
an application changed unless `--force` is given.

`capture-config` copies a live file back to the source layer that currently wins the
overlay. It keeps the timestamp/checksum guard and never guesses a deletion.

```bash
./apply-config
./apply-config --profile arch-hyprland hypr quickshell
./apply-config --profile mint-xfce i3 quickshell
./capture-config --profile mint-xfce .config/i3/config
```

The default profile comes from `/etc/os-release`: `arch` selects
`arch-hyprland`, and `linuxmint` selects `mint-xfce`. `--profile` is intended
for testing a layer without changing the host distribution.

The repository-owned mise toolset lives in
`~/.config/mise/config.toml`. It is the source of truth for shared tool
versions such as Node, Bun, and fzf; after applying the dotfiles, `mise install`
provisions those exact versions.

`apply-config` keeps the per-file safety guard but is incremental: identical
destinations are not copied again, and managed source hashes are calculated in
one batch instead of spawning one hashing process per file. The output remains
per-file so it is still clear which layer owns each deployed path.

## Platforms

The root `install.sh` bootstraps Git when necessary and dispatches to the
detected platform installer. Arch continues to install its complete Hyprland
desktop and publishes the SDDM theme. Mint installs its terminal and Xfce/i3
dependencies with APT and does not run `scripts/install-system.sh`.

Mint provisions Nautilus and Ghostty alongside the Xfce stack. The installer
sets Brave, Nautilus, and Ghostty as Xfce preferred applications, mirrors the
browser and directory handlers through XDG MIME defaults, and applies the shared
Croissant GTK4/Nautilus styling.  Nautilus is the only file manager on both profiles.

The Mint installer keeps the distribution Qt stack untouched. Quickshell 0.3.1
is provided through a small Nix flake so its newer Qt runtime stays isolated
from APT. The same provisioning pass also installs the required workstation
applications that are not in Mint's default repositories: VS Code and Brave
through their vendor APT repositories, Postman from its vendor Linux bundle,
and ChatGPT from OpenAI's Debian package. The Mint setup also installs the
JetBrains Mono and Noto Nerd Font families used by i3, Ghostty, and terminal
glyphs from the pinned Nerd Fonts release.

Mint also makes Zsh the login shell and installs the user-local Oh My Zsh tree
expected by the shared prompt. This is what makes the common Ghostty/Zsh/Tmux
configuration behave the same way as it does on Arch, including the Ctrl-F
tmux session launcher.

## Desktop boundaries

Arch owns Hyprland, the Croissant top strip (Waybar is no longer started), nwg utilities, GTK3/Qt desktop styling, and the
Wayland implementations of Croissant panels, notifications, lock screen,
display handling, workspace previews, and window groups.

Mint runs a normal Xfce session and uses i3 only as the window manager.
Xfce owns the session manager, desktop, panel, tray, notification daemon,
network/Bluetooth applets, power management, display settings, and logout flow.
An XDG autostart entry runs `i3 --replace` after Xfce starts, replacing xfwm4
without replacing the rest of the desktop environment. i3 supplies tiling,
workspaces, focus, resize, borders/gaps, and the shared window-management
shortcut contract.

Workspace 0 (Super+0) presents the native Mint/Xfce panel content at the top:
menu, launchers, window list, and tray. Workspaces 1–5 present a layout as close as
possible to Arch/Hyprland: workspace controls and tray at the top, with no Mint
panel at the bottom. The i3 workspace integration switches these views while
preserving Xfce's panel and applets as the fallback if the integration stops.

Croissant uses X11 panels and i3 IPC on Mint; its display page opens the
native Xfce settings. The workspace overview has no keybinding on Mint (it
shows workspace metadata rather than Wayland previews and does not work yet).

Common Croissant components may use desktop-independent services such as
PipeWire, BlueZ, NetworkManager, Calendar, and the sidebar UI. Backend files
are always profile-owned. Common files do not import Hyprland, Wayland, or call
`hyprctl` or `wl-copy`.
