# Working on these dotfiles

This repository supports Arch/Hyprland and Linux Mint/Xfce/i3 from a shared
base. User files are copied into real directories rather than symlinked.

## Layers and deployment

`home/common/` contains configuration shared by both systems.
`home/arch-hyprland/` contains Hyprland, nwg, GTK3/Qt desktop overrides, the Croissant top strip,
and Wayland-only Croissant files. Shared GTK4 application styling lives in
`home/common/` so applications such as Nautilus render consistently on both
profiles. `home/mint-xfce/` contains i3 and X11/i3
Croissant backends. A profile overlays common files at the same relative path.

```bash
./apply-config
./apply-config --profile arch-hyprland hypr quickshell
./apply-config --profile arch-hyprland .config/hypr/init.lua
./apply-config --profile mint-xfce i3 quickshell
./capture-config --profile mint-xfce .config/i3/config
```

`apply-config` detects `arch-hyprland` for Arch and `mint-xfce` for Linux Mint unless
`--profile` is supplied. It writes only files present in the layers. The state
file under `$XDG_STATE_HOME/dotfiles/deployed-files/` records files previously
created by each profile, so cleanup cannot delete application-owned files in
Code, Xfce, or other configuration directories. Deployment and capture
compare changed files with the last synchronized checksum, regardless of file
timestamps. Reconcile differences before retrying; `--force` explicitly discards
one side. Pass exact home-relative paths when other files in a component are
outside the task.
Two exceptions keep the machines apart without a branch. Files an application
rewrites itself are listed in `apply-config-ignore`: they are copied once when
missing and never compared, overwritten or captured afterwards (btop.conf).
Values that belong to one machine, such as `PROJECTS_DIR` or private Go modules,
go in `~/.config/dotfiles/local.env`, which is shell syntax, never deployed and
never committed; `.zsh_profile` and `tmux-sus` read it. Do not put employer
or host-specific details in this public repository.
Follow the shared [managed-configuration procedure](.agents/knowledge/machine.md)
for all machine changes, including requests made from another project.

`AGENTS.md`, `DESIGN.md`, `README.md`, `TODO.md`, `CLAUDE.md`, PDFs, and
`icon-theme.cache` are documentation or generated artifacts and are not
deployed. Use the [managents skill](.agents/skills/managents/SKILL.md) for shared instructions,
personal skills, and provider links.
Verify changes against the live copy after deployment.

One file manager per profile, and the same one on both: Nautilus (GTK4 styling
in `home/common/`). Mint's installer sets it as the default and does not install
Thunar; do not add Thunar-specific files back.

## Provisioning

`install.sh` detects the host distribution. Arch provisioning is in
`platform/arch/` and keeps the root-owned SDDM theme in `system/`; only Arch
runs `scripts/install-system.sh`. Mint provisioning is in `platform/mint/`,
uses APT, and leaves Mint's display manager and theme untouched.

Mint keeps Xfce as the fallback desktop. Do not deploy Xfce-wide settings,
panels, applet overrides, GTK3/Qt desktop overrides, or notification ownership
there. GTK4 application styling may be shared when it is desktop-independent.
i3 supplies window-management bindings; Xfce retains its panel, tray,
NetworkManager applet, Blueman, audio controls, update tools, and settings.

The Mint desktop has two workspace layouts. Workspace 0, reached with Super+0,
keeps the native Mint/Xfce panel content (menu, launchers, window list, and
tray); placing this panel at the top is acceptable. Workspaces 1–5 should
match the Arch/Hyprland desktop as closely as X11/i3 allows: workspace
controls at the top left, the tray at the top right, and no Mint panel or tray
at the bottom. Switching workspaces must switch the whole layout reliably.
Keep the native Xfce capabilities available when the i3 integration stops.

## Agent source of truth

`.agents/` holds `AGENTS.md` and `skills/` (personal and CLI-installed skills, with
`.skill-lock.json`); `docs` is a git-ignored link to the personal knowledge base `~/work/docs`.
`managents` (Go source in `scripts/managents/`, built to the git-ignored `bin/managents` by `scripts/install.sh`)
manages it: `managents setup` makes `~/.agents` a symlink to `.agents/`, links
each provider through `~/.agents` (the entry file of Claude Code, Codex and OpenCode, and their
skills, one link per skill so a provider keeps skills of its own beside them; Codex reads
`~/.agents/skills` natively) and links itself into `~/.local/bin`. `managents skills ls` lists every
skill with its scope, `managents skills promote NAME global` makes an agent's skill shared by
all of them, and `skills rm`, `skills disable` and `skills enable` delete, hide or restore a skill.
The provider table and the `dir` mode (one link for the whole skills directory) are in
`scripts/managents/app.go`. Run `setup` with `--dry-run` first; it stops on a conflict before writing anything, and
`--force` backs the conflicting file up.

Edit `~/.agents` as if it were the repository: they are the same files. `.agents/` is not under
`home/`, because `apply-config` copies instead of linking.

## Croissant

Read `home/common/.config/quickshell/croissant/AGENTS.md` before changing common
Croissant components. Keep components independent from compositor APIs. Profile
backends own `Panel.qml`, focused-screen resolution, display handling, session
actions, workspace overview, and notification ownership.

Arch uses layer-shell, Hyprland IPC, Wayland previews, custom lock, and
Croissant notifications. Mint uses X11 panels and `Quickshell.I3`, has no
Wayland imports, uses `xflock4`, opens Xfce display settings, and leaves
`xfce4-notifyd` as the notification server. Croissant must remain optional on
Mint: stopping it cannot remove a core Xfce capability.

`tlp-ctl` and `clipboard-copy` live in `home/common/.local/scripts`. The latter
uses `wl-copy` in Wayland sessions and `xclip` in X11 sessions; tmux uses it
instead of calling a compositor clipboard tool directly.

## Croissant tools

Shared CLIs live in `home/common/.local/scripts/` and work on both profiles
(Wayland tools when `$WAYLAND_DISPLAY` is set, X11 tools otherwise):
`croissant menu|keys|capture|record|colorpick|nightlight|wallpaper|update|doctor|about|welcome`.
`croissant-menu` (Super+Alt+Space) is driven by one data table; `croissant-keys`
(Super+Shift+K) reads the live i3 or Hyprland bindings, so annotate every new
bind with `#:` (i3) or a trailing `--` comment (Hyprland). Packages they need
are in `platform/*/packages`; `croissant doctor` reports what is missing.

The Mint VM is driven by `scripts/mint-preview` and the Arch + Hyprland VM by
`scripts/arch-preview` (see `docs/mint-preview.md`, `docs/arch-preview.md`). The
lock screen, the SDDM greeter and the fallback hyprlock share one composition
(globe backdrop, clock, date, user and host plate): change them together.
`./scripts/install-system.sh` must be re-run after the greeter changes, since
the theme is copied into `/usr/share/sddm/themes`.

The login scene (lock screen and greeter) is a black hole rendered ahead of
time: `./scripts/build-blackhole.sh` bakes the gas with Blender, bends the light
with `scripts/blackhole/bh.c` and encodes a loop into `~/.config/theme/scenes/`
(generated; the rendered loop and its still are committed once as a seed so a
machine without Blender has the scene, and listed in `apply-config-ignore` so a
local rebuild is never overwritten). QML
plays it through Qt Multimedia and falls back to the still, then to the orbit.

## Reloading and validation

| Target | Command |
| --- | --- |
| Hyprland | `hyprctl reload` |
| i3 | `i3-msg reload` |
| Top strip | `~/.config/hypr/scripts/refresh.sh` (restarts the Croissant shell) |
| Quickshell | restart `qs -c croissant` for a clean session |
| Backdrop shaders | `./scripts/build-shaders.sh` |
| SDDM greeter | `./scripts/install-system.sh --stage-only` then preview on Arch |

The Quickshell files are copied, not live-linked. Deploy before testing. Test
Mint with its own session and ensure i3 navigation, Xfce panel/tray, network,
Bluetooth, audio, lock/logout, clipboard fallback, and Quickshell all work.
