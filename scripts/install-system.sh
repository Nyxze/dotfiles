#!/bin/bash
# Repository -> the system paths ./apply-config cannot reach because root owns them.
# Right now that is the SDDM greeter theme and the drop-in that selects it.
#
# The theme is not a second copy of the interface language. Everything in it
# that already exists in the quickshell config is derived from that config
# here, so a colour or a plate shape keeps one definition instead of two.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHELL_DIR="$ROOT/home/common/.config/quickshell/croissant"
PALETTE="$ROOT/home/common/.config/theme"
THEME="$ROOT/system/sddm/themes/croissant"
DEST=/usr/share/sddm/themes/croissant

# Components that are already pure QtQuick and carry no Quickshell import, so
# they cross over untouched.
SHARED=(ChamferedRect IconButton LoginWell)

# The materials those components load.
TEXTURES=(hatch hatch-dark)

stage() {
    # Theme.qml is a Quickshell singleton, and the greeter has no such module.
    # Dropping the import and swapping the base type is the whole difference —
    # small enough to derive, which is the point: a hand-kept copy would be the
    # eighth place the palette lives and the first one to fall behind.
    sed -e '/^import Quickshell$/d' -e 's/^Singleton {$/QtObject {/' \
        "$SHELL_DIR/Theme.qml" > "$THEME/Theme.qml"

    if grep -q 'Quickshell' "$THEME/Theme.qml"; then
        echo "✗ Theme.qml still imports Quickshell — the shell's copy was reformatted." >&2
        exit 1
    fi

    local name
    for name in "${SHARED[@]}"; do
        install -Dm644 "$SHELL_DIR/components/$name.qml" "$THEME/components/$name.qml"
    done
    for name in "${TEXTURES[@]}"; do
        install -Dm644 "$PALETTE/$name.png" "$THEME/textures/$name.png"
    done

    # Stage a single static wallpaper. Remove generated scene assets from the
    # staged theme so rsync also removes them from the installed greeter.
    install -Dm644 "$PALETTE/blackhole-bar-3440x1440.png" "$THEME/ground.png"
    rm -rf -- "$THEME/backdrop"
    rm -f -- "$THEME/components/BannerPlate.qml" "$THEME/components/ListRow.qml"

    echo "✓ staged ${#SHARED[@]} component(s), ${#TEXTURES[@]} texture(s), the wallpaper and the palette"
}

publish() {
    sudo install -dm755 "$DEST"
    sudo rsync -a --delete "$THEME/" "$DEST/"
    sudo install -Dm644 "$ROOT/system/sddm/sddm.conf.d/10-croissant.conf" \
        /etc/sddm.conf.d/10-croissant.conf
    # The old managed drop-in sorts after 10-croissant.conf and overrides it.
    local legacy=/etc/sddm.conf.d/10-endfield.conf
    if cmp -s "$legacy" <(printf '[Theme]\nCurrent=endfield\n'); then
        sudo rm -- "$legacy"
    fi
    echo "✓ installed to $DEST, selected in /etc/sddm.conf.d/10-croissant.conf"
}

stage
case "${1-}" in
    --stage-only) ;;
    "") publish ;;
    *) echo "usage: $0 [--stage-only]" >&2; exit 2 ;;
esac
