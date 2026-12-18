#!/bin/bash
# Render the black hole scene used by the lock screen and the greeter.
#
#   ./scripts/build-blackhole.sh [--still-only]
#   ./scripts/build-blackhole.sh --wallpaper PATH [--still-only]
#
# The wallpaper mode builds blackhole-panorama.jpg and a matching native-resolution loop.
# Blender bakes the gas of the accretion disc, scripts/blackhole/bh.c bends the
# light through it and writes the frames, ffmpeg encodes a seamless loop. The
# output goes to ~/.config/theme/scenes/ (blackhole.mp4 and blackhole.jpg); both
# are generated; the repository carries one render as a seed (see apply-config-ignore). The render is heavy: it runs niced on half
# of the cores, about half an hour for the loop and seconds for the still.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC="$ROOT/scripts/blackhole"
if [[ ${1-} == --wallpaper ]]; then
    shift
    exec "$SRC/build-closeup.sh" "$@"
fi
OUT="${CROISSANT_SCENES_DIR:-$HOME/.config/theme/scenes}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$OUT"

for tool in gcc blender ffmpeg python3; do
    command -v "$tool" >/dev/null || { echo "✗ $tool is required" >&2; exit 1; }
done

GAS=4096
SEED=23
THREADS=$(( $(nproc) / 2 )); [ "$THREADS" -ge 1 ] || THREADS=1

echo "→ baking the gas with Blender"
nice -n 10 blender -b -P "$SRC/gas.py" -- "$WORK/gas.f32" "$GAS" "$SEED" >/dev/null 2>&1
python3 "$SRC/gas-to-f32.py" "$WORK/gas.f32.png" "$WORK/gas.f32" >/dev/null

echo "→ compiling the renderer"
gcc -O3 -march=native -fopenmp -o "$WORK/bh" "$SRC/bh.c" -lm

echo "→ rendering the still (3440x1440)"
OMP_NUM_THREADS="$THREADS" BH_N0=4 nice -n 10 "$WORK/bh" 3440 1440 1 20 24 3 0 "$WORK/gas.f32" "$GAS" 2>/dev/null > "$WORK/still.rgb"
ffmpeg -loglevel error -y -f rawvideo -pix_fmt rgb24 -s 3440x1440 -i "$WORK/still.rgb" -frames:v 1 -q:v 2 "$OUT/blackhole.jpg"
echo "✓ $OUT/blackhole.jpg"

[ "${1-}" = "--still-only" ] && exit 0

echo "→ rendering the loop (2048x858, 20 fps, 24 s)"
OMP_NUM_THREADS="$THREADS" BH_N0=4 nice -n 10 "$WORK/bh" 2048 858 480 20 24 2 0 "$WORK/gas.f32" "$GAS" 2>/dev/null |
    ffmpeg -loglevel error -y -f rawvideo -pix_fmt rgb24 -s 2048x858 -r 20 -i - \
        -c:v libx264 -preset slow -crf 20 -pix_fmt yuv420p -movflags +faststart "$OUT/blackhole.mp4"
echo "✓ $OUT/blackhole.mp4"
