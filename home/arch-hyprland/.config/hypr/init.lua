local scripts = os.getenv("HOME") .. "/.config/hypr/scripts/"

hl.on("hyprland.start", function()
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE && systemctl --user restart mimiclip.service")
    hl.exec_cmd("uwsm app -- " .. scripts .. "start-waybar.sh")
    hl.exec_cmd("uwsm app -- hyprpaper --config " .. os.getenv("HOME") .. "/.config/hypr/hyprpaper.conf")
    hl.exec_cmd("uwsm app -- hypridle")
    hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP XDG_SESSION_TYPE && systemctl --user restart croissant-quickshell.service")
    hl.exec_cmd("ghostty -e " .. os.getenv("HOME") .. "/.local/scripts/tmux-sessions Main")
    hl.exec_cmd(scripts .. "displays.py apply")
    hl.exec_cmd(os.getenv("HOME") .. "/.local/scripts/croissant-wallpaper apply")
    hl.exec_cmd(os.getenv("HOME") .. "/.local/scripts/croissant-nightlight apply")
    hl.exec_cmd(os.getenv("HOME") .. "/.local/scripts/croissant-bookmarks")
    hl.exec_cmd(os.getenv("HOME") .. "/.local/scripts/croissant-welcome")
end)

hl.on("monitor.added", function()
    hl.exec_cmd(scripts .. "displays.py apply")
end)

hl.on("monitor.removed", function()
    hl.exec_cmd(scripts .. "displays.py apply")
end)

hl.on("config.reloaded", function()
    -- Initial parsing also emits this event, before any monitor exists.
    if not hl.get_active_monitor() then
        return
    end
    hl.exec_cmd(scripts .. "displays.py apply")
end)
