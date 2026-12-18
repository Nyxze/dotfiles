#!/bin/bash
set -euo pipefail

src="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
wallpaper="${1:?Usage: build-blackhole.sh --wallpaper PATH [--still-only]}"
out="${CROISSANT_SCENES_DIR:-$HOME/.config/theme/scenes}"
case "${2-}" in
    ""|--still-only) ;;
    *) echo "Usage: build-blackhole.sh --wallpaper PATH [--still-only]" >&2; exit 2 ;;
esac
(( $# <= 2 )) || { echo "Usage: build-blackhole.sh --wallpaper PATH [--still-only]" >&2; exit 2; }
mkdir -p "$out"
work="$(mktemp -d "$out/.blackhole.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
export OPENBLAS_NUM_THREADS=1
export OMP_NUM_THREADS=1

if [[ ${2-} != --still-only ]]; then
    nice -n 10 python3 "$src/motion.py" crop "$wallpaper" "$work/master.png"
    nice -n 10 python3 "$src/motion.py" stream "$work/master.png" |
        nice -n 10 ffmpeg -v error -filter_threads 2 -f rawvideo -pixel_format rgb24 \
            -video_size 2064x864 -framerate 20 -i - -an \
            -vf scale=in_range=full:out_range=tv:out_color_matrix=bt709 \
            -c:v libx264 -threads 4 -preset medium -qp 11 -g 480 -bf 0 \
            -x264-params ipratio=1:aq-mode=0:mbtree=0:scenecut=0 \
            -pix_fmt yuv420p -color_range tv -colorspace bt709 -color_trc bt709 \
            -color_primaries bt709 -movflags +faststart "$work/detail.mp4"
    nice -n 10 python3 "$src/motion.py" panorama "$wallpaper" "$work" --motion "$work/detail.mp4"
    mv -f "$work/blackhole-panorama.mp4" "$work/blackhole-panorama.source" "$out/"
else
    nice -n 10 python3 "$src/motion.py" panorama "$wallpaper" "$work"
fi
mv -f "$work/blackhole-panorama.jpg" "$out/"
