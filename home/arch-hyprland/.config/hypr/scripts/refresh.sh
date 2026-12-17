#!/bin/bash
# Reload the desktop: close rofi and restart the Croissant shell, which draws
# the top strip. Hyprland itself is reloaded by the keybind.

pkill -x rofi || true
systemctl --user restart croissant-quickshell.service
