local scripts = os.getenv("HOME") .. "/.config/hypr/scripts"
local mod = "SUPER"
local bin = os.getenv("HOME") .. "/.local/scripts"

-- ## Apps
hl.bind(mod .. " + Return", hl.dsp.exec_cmd("uwsm app -- ghostty")) -- Terminal
hl.bind(mod .. " + E", hl.dsp.exec_cmd("uwsm app -- nautilus")) -- Files
hl.bind(mod .. " + F", hl.dsp.exec_cmd("uwsm app -- rofi -show drun")) -- Launch an app
hl.bind(mod .. " + B", hl.dsp.exec_cmd("uwsm app -- brave --enable-features=UseOzonePlatform --ozone-platform=wayland")) -- Browser
hl.bind(mod .. " + N", hl.dsp.exec_cmd("uwsm app -- code")) -- Editor
hl.bind(mod .. " + ALT + Space", hl.dsp.exec_cmd(bin .. "/croissant-menu")) -- System menu
hl.bind(mod .. " + SHIFT + K", hl.dsp.exec_cmd(bin .. "/croissant-keys")) -- Keybindings
hl.bind(mod .. " + F1", hl.dsp.exec_cmd("qs -c croissant ipc call shortcuts toggle")) -- Shortcut overlay
hl.bind(mod .. " + ALT + S", hl.dsp.exec_cmd("pkill -x orca || uwsm app -- orca")) -- Screen reader

-- ## Windows
hl.bind(mod .. " + R", hl.dsp.exec_cmd(scripts .. "/refresh.sh")) -- Reload Hyprland and the shell
hl.bind(mod .. " + F4", hl.dsp.window.close()) -- Close window
hl.bind(mod .. " + SHIFT + F4", hl.dsp.exec_cmd(scripts .. "/kill-current.sh")) -- Force-kill window
hl.bind(mod .. " + P", hl.dsp.window.pseudo()) -- Pseudo-tile
hl.bind(mod .. " + V", hl.dsp.window.float({ action = "toggle" })) -- Toggle floating
hl.bind(mod .. " + SHIFT + F", hl.dsp.window.fullscreen({ mode = "fullscreen" })) -- Fullscreen
for key, direction in pairs({ left = "left", right = "right", up = "up", down = "down", k = "up", j = "down" }) do
    hl.bind(mod .. " + " .. key, hl.dsp.focus({ direction = direction }))
end
-- @key SUPER+JK / SUPER+←↓↑→ | Focus window
hl.bind(mod .. " + H", hl.dsp.group.prev()) -- Previous tab in group
hl.bind(mod .. " + L", hl.dsp.group.next()) -- Next tab in group
hl.bind(mod .. " + G", hl.dsp.exec_cmd(scripts .. "/workspace-group.sh")) -- Group windows as tabs
hl.bind(mod .. " + Space", hl.dsp.exec_cmd(scripts .. "/workspace-layout.sh")) -- Flip layout
--: -
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
-- @key SUPER+MOUSE L | Drag window
--: -
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
-- @key SUPER+MOUSE R | Resize window

-- ## Workspaces
for i = 1, 5 do
    hl.bind(mod .. " + " .. i, hl.dsp.exec_cmd(scripts .. "/workspace-cycle.sh " .. i))
    hl.bind(mod .. " + SHIFT + " .. i, hl.dsp.window.move({ workspace = i }))
end
-- @key SUPER+1-5 | Go to workspace
-- @key SUPER+SHIFT+1-5 | Move window to workspace
hl.bind(mod .. " + 0", hl.dsp.focus({ workspace = "name:Laptop" })) -- Go to laptop workspace
hl.bind(mod .. " + SHIFT + M", hl.dsp.exec_cmd(scripts .. "/move-to-workspace.sh")) -- Move window to a workspace
hl.bind(mod .. " + SHIFT + 0", hl.dsp.exec_cmd(scripts .. "/move-workspace.sh")) -- Move workspace to this screen
hl.bind(mod .. " + Tab", hl.dsp.exec_cmd("qs -c croissant ipc call overview next")) -- Workspace overview
hl.bind(mod .. " + SHIFT + Tab", hl.dsp.exec_cmd("qs -c croissant ipc call overview previous")) -- Workspace overview, backwards
--: -
hl.bind(mod .. " + Super_L", hl.dsp.exec_cmd("qs -c croissant ipc call overview accept"), { release = true, transparent = true })
--: -
hl.bind(mod .. " + Super_R", hl.dsp.exec_cmd("qs -c croissant ipc call overview accept"), { release = true, transparent = true })

-- ## Capture
hl.bind("Print", hl.dsp.exec_cmd(bin .. "/croissant-capture region")) -- Screenshot region
hl.bind("SHIFT + Print", hl.dsp.exec_cmd(bin .. "/croissant-capture screen")) -- Screenshot screen
hl.bind("ALT + Print", hl.dsp.exec_cmd(bin .. "/croissant-record toggle")) -- Record screen
hl.bind(mod .. " + Print", hl.dsp.exec_cmd(bin .. "/croissant-colorpick")) -- Colour picker
hl.bind(mod .. " + C", hl.dsp.exec_cmd(bin .. "/croissant-colorpick")) -- Colour picker
hl.bind(mod .. " + S", hl.dsp.exec_cmd(bin .. "/croissant-capture region --no-save")) -- Region to clipboard
hl.bind(mod .. " + SHIFT + S", hl.dsp.exec_cmd('grim -g "$(slurp)" - | swappy -f -')) -- Region to annotator

-- ## Style
hl.bind(mod .. " + CTRL + N", hl.dsp.exec_cmd(bin .. "/croissant-nightlight toggle")) -- Night light
hl.bind(mod .. " + CTRL + Space", hl.dsp.exec_cmd(bin .. "/croissant-wallpaper next")) -- Next wallpaper
hl.bind(mod .. " + CTRL + SHIFT + Space", hl.dsp.exec_cmd(bin .. "/croissant-wallpaper prev")) -- Previous wallpaper

-- ## Panels
hl.bind(mod .. " + D", hl.dsp.exec_cmd("qs -c croissant ipc call sidebar toggle")) -- Sidebar
hl.bind(mod .. " + CTRL + C", hl.dsp.exec_cmd("qs -c croissant ipc call sidebar toggle")) -- Sidebar
hl.bind(mod .. " + CTRL + V", hl.dsp.exec_cmd("qs -c croissant ipc call sidebar page clipboard")) -- Clipboard history
hl.bind(mod .. " + CTRL + A", hl.dsp.exec_cmd("qs -c croissant ipc call sidebar page output")) -- Sound output
hl.bind(mod .. " + CTRL + M", hl.dsp.exec_cmd("qs -c croissant ipc call sidebar page input")) -- Microphone
hl.bind(mod .. " + CTRL + W", hl.dsp.exec_cmd("qs -c croissant ipc call sidebar page network")) -- Network
hl.bind(mod .. " + CTRL + B", hl.dsp.exec_cmd("qs -c croissant ipc call sidebar page bluetooth")) -- Bluetooth
hl.bind(mod .. " + CTRL + D", hl.dsp.exec_cmd("qs -c croissant ipc call sidebar page calendar")) -- Calendar
hl.bind(mod .. " + CTRL + P", hl.dsp.exec_cmd("qs -c croissant ipc call sidebar page power")) -- Power

-- ## System
hl.bind(mod .. " + SHIFT + L", hl.dsp.exec_cmd("qs -c croissant ipc call lock lock || uwsm app -- hyprlock")) -- Lock screen
hl.bind("CTRL + ALT + Delete", hl.dsp.exit()) -- Exit Hyprland

-- ## Media
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), { locked = true, repeating = true }) -- Volume up
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), { locked = true, repeating = true }) -- Volume down
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true, repeating = true }) -- Mute
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true, repeating = true }) -- Mute microphone
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true }) -- Next track
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true }) -- Play or pause
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true }) -- Play or pause
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true }) -- Previous track

--: -
hl.bind("mouse:272", hl.dsp.exec_cmd(scripts .. "/dismiss-rofi-on-outside-click.sh"), {
    click = true,
    non_consuming = true,
    description = "Dismiss Rofi when clicking outside",
})
