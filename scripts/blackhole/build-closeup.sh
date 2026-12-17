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

nice -n 10 python3 "$src/motion.py" crop "$wallpaper" "$work/master.png"
python3 - "$work/master.png" "$work/blackhole-closeup.jpg" <<'PY'
import sys
from PIL import Image

with Image.open(sys.argv[1]) as master:
    master.save(sys.argv[2], quality=96, subsampling=0, optimize=True)
PY

if [[ ${2-} != --still-only ]]; then
    nice -n 10 python3 "$src/motion.py" stream "$work/master.png" |
        nice -n 10 ffmpeg -v error -filter_threads 2 -f rawvideo -pixel_format rgb24 \
            -video_size 2064x864 -framerate 20 -i - -an \
            -vf scale=in_range=full:out_range=tv:out_color_matrix=bt709 \
            -c:v libx264 -threads 4 -preset medium -qp 11 -g 480 -bf 0 \
            -x264-params ipratio=1:aq-mode=0:mbtree=0:scenecut=0 \
            -pix_fmt yuv420p -color_range tv -colorspace bt709 -color_trc bt709 \
            -color_primaries bt709 -movflags +faststart "$work/blackhole-closeup.mp4"
    mv -f "$work/blackhole-closeup.mp4" "$out/"
fi
mv -f "$work/blackhole-closeup.jpg" "$out/"
if [[ ${2-} != --still-only ]]; then
    printf '%s\n' "${wallpaper##*/}" > "$work/blackhole-closeup.source"
    mv -f "$work/blackhole-closeup.source" "$out/"
fi
