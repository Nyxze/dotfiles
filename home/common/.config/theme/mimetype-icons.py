#!/usr/bin/env python3
"""Generate the croissant file-type icons.

Papirus draws mimetype icons in saturated colours. In this palette colour is
punctuation: only folders carry the accent, so file types are one grey outline
family instead. A sheet with a 45 degree cut on its top-right corner (the same
chamfer as the interface's plates), a three-letter tag drawn from a small
stroke font, or a pictogram for media. No gradients and no accent.

The tag is paths, not <text>, so it renders the same in every SVG engine and
needs no installed font. Output is deterministic: run it again and git sees
nothing.

    python3 mimetype-icons.py            # write into the croissant icon theme
    python3 mimetype-icons.py --check    # exit 1 if the files differ
"""

import argparse
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[4]
OUT = ROOT / "home/common/.local/share/icons/croissant/mimetypes"

LINE = "#8A99A6"   # text-muted: the sheet outline
INK = "#AAB7C2"    # text-secondary: tag, pictogram, text lines
FILL = "#111A23"   # bg-panel, at low alpha
ALLOWED_COLOURS = {LINE, INK, FILL}

# Stroke font on a 4 x 6 grid. Corners are cut instead of rounded to match the
# chamfered plates. Each glyph is a list of open polylines.
GLYPHS = {
    "A": [[(0, 6), (0, 2), (1, 0), (3, 0), (4, 2), (4, 6)], [(0, 4), (4, 4)]],
    "B": [[(0, 0), (3, 0), (4, 1), (4, 2), (3, 3), (4, 4), (4, 5), (3, 6), (0, 6), (0, 0)],
          [(0, 3), (3, 3)]],
    "C": [[(4, 1), (3, 0), (1, 0), (0, 1), (0, 5), (1, 6), (3, 6), (4, 5)]],
    "D": [[(0, 0), (3, 0), (4, 1), (4, 5), (3, 6), (0, 6), (0, 0)]],
    "E": [[(4, 0), (0, 0), (0, 6), (4, 6)], [(0, 3), (3, 3)]],
    "F": [[(4, 0), (0, 0), (0, 6)], [(0, 3), (3, 3)]],
    "G": [[(4, 1), (3, 0), (1, 0), (0, 1), (0, 5), (1, 6), (3, 6), (4, 5), (4, 3), (2, 3)]],
    "H": [[(0, 0), (0, 6)], [(4, 0), (4, 6)], [(0, 3), (4, 3)]],
    "I": [[(0.5, 0), (3.5, 0)], [(2, 0), (2, 6)], [(0.5, 6), (3.5, 6)]],
    "J": [[(4, 0), (4, 5), (3, 6), (1, 6), (0, 5)]],
    "K": [[(0, 0), (0, 6)], [(4, 0), (0, 3), (4, 6)]],
    "L": [[(0, 0), (0, 6), (4, 6)]],
    "M": [[(0, 6), (0, 0), (2, 2.5), (4, 0), (4, 6)]],
    "N": [[(0, 6), (0, 0), (4, 6), (4, 0)]],
    "O": [[(1, 0), (3, 0), (4, 1), (4, 5), (3, 6), (1, 6), (0, 5), (0, 1), (1, 0)]],
    "P": [[(0, 6), (0, 0), (3, 0), (4, 1), (4, 2), (3, 3), (0, 3)]],
    "Q": [[(1, 0), (3, 0), (4, 1), (4, 5), (3, 6), (1, 6), (0, 5), (0, 1), (1, 0)],
          [(2.5, 4.5), (4, 6)]],
    "R": [[(0, 6), (0, 0), (3, 0), (4, 1), (4, 2), (3, 3), (0, 3)], [(2, 3), (4, 6)]],
    "S": [[(4, 1), (3, 0), (1, 0), (0, 1), (0, 2), (1, 3), (3, 3), (4, 4), (4, 5),
           (3, 6), (1, 6), (0, 5)]],
    "T": [[(0, 0), (4, 0)], [(2, 0), (2, 6)]],
    "U": [[(0, 0), (0, 5), (1, 6), (3, 6), (4, 5), (4, 0)]],
    "V": [[(0, 0), (2, 6), (4, 0)]],
    "W": [[(0, 0), (1, 6), (2, 3), (3, 6), (4, 0)]],
    "X": [[(0, 0), (4, 6)], [(4, 0), (0, 6)]],
    "Y": [[(0, 0), (2, 3), (4, 0)], [(2, 3), (2, 6)]],
    "Z": [[(0, 0), (4, 0), (0, 6), (4, 6)]],
    "a": [[(0, 2.5), (1, 2), (3, 2), (4, 3), (4, 6)],
          [(4, 4), (1, 4), (0, 5), (1, 6), (4, 6)]],
    "7": [[(0, 0), (4, 0), (1.5, 6)]],
    "+": [[(2, 1.5), (2, 4.5)], [(0.5, 3), (3.5, 3)]],
    "?": [[(0, 1), (1, 0), (3, 0), (4, 1), (4, 2), (2, 3.5), (2, 4.5)], [(2, 5.5), (2, 6)]],
}


def num(value):
    text = f"{value:.2f}".rstrip("0").rstrip(".")
    return text or "0"


def points(pts):
    return " ".join(f"{num(x)} {num(y)}" for x, y in pts)


def path(polylines, colour, width, close=False):
    d = ""
    for pl in polylines:
        d += "M" + points([pl[0]]) + "".join(
            "L" + points([p]) for p in pl[1:]) + ("Z" if close else "")
    return (f'<path d="{d}" fill="none" stroke="{colour}" stroke-width="{num(width)}" '
            f'stroke-linejoin="miter" stroke-miterlimit="4"/>')


def tag(text, cx, cy, h, stroke):
    """Centre `text` in the stroke font at (cx, cy), `h` units high."""
    n = len(text)
    w = {1: 8, 2: 7, 3: 6, 4: 4.4, 5: 4}[n] * (h / 8)
    gap = {1: 0, 2: 3, 3: 2.5, 4: 1.8, 5: 1.5}[n] * (h / 8)
    total = n * w + (n - 1) * gap
    x0 = cx - total / 2
    y0 = cy - h / 2
    lines = []
    for i, ch in enumerate(text):
        ox = x0 + i * (w + gap)
        for pl in GLYPHS[ch]:
            lines.append([(ox + x * w / 4, y0 + y * h / 6) for x, y in pl])
    return path(lines, INK, stroke)


# --- 48 unit artwork --------------------------------------------------------

SHEET_48 = (
    f'<path d="M9 4H29L39 14V44H9Z" fill="{FILL}" fill-opacity="0.4" stroke="{LINE}" '
    'stroke-width="1.5" stroke-linejoin="miter"/>'
    f'<path d="M29 4V14H39" fill="none" stroke="{LINE}" stroke-width="1.5" '
    'stroke-linejoin="miter"/>'
)

PICTOS_48 = {
    "lines": [[[(15, 22), (33, 22)], [(15, 28), (33, 28)], [(15, 34), (27, 34)]]],
    "image": [[[(14, 38), (21, 27), (25, 32), (28, 29), (34, 38), (14, 38)]],
              [[(28, 20), (32, 20), (32, 24), (28, 24), (28, 20)]]],
    "audio": [[[(15, 27), (15, 31)], [(19.5, 23), (19.5, 35)], [(24, 19), (24, 39)],
               [(28.5, 24), (28.5, 34)], [(33, 27), (33, 31)]]],
    "video": [[[(19, 21), (33, 29), (19, 37), (19, 21)]]],
    "prompt": [[[(16, 23), (23, 29), (16, 35)], [(26, 35), (33, 35)]]],
}


def icon_48(kind, value):
    parts = [SHEET_48]
    if kind == "tag":
        parts.append(tag(value, 24, 29.5, 8, 1.5))
    else:
        for polylines in PICTOS_48[value]:
            parts.append(path(polylines, INK, 1.5))
    body = "\n  ".join(parts)
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48" '
            f'width="48" height="48">\n  {body}\n</svg>\n')


# --- 16px pixel-aligned artwork --------------------------------------------
# Three letters are not legible at 16 px, so the small size keeps the sheet and
# a single mark, with 1 px strokes on half pixels so they land on the grid.

SHEET_16 = (
    f'<path d="M3.5 1.5H9.5L12.5 4.5V14.5H3.5Z" fill="{FILL}" fill-opacity="0.4" '
    f'stroke="{LINE}" stroke-width="1" stroke-linejoin="miter"/>'
)

PICTOS_16 = {
    "bar": [[[(5.5, 9.5), (10.5, 9.5)]]],
    "lines": [[[(5.5, 6.5), (10.5, 6.5)], [(5.5, 8.5), (10.5, 8.5)], [(5.5, 10.5), (8.5, 10.5)]]],
    "image": [[[(5, 12.5), (7.5, 8.5), (9, 10.5), (10, 9.5), (11, 12.5), (5, 12.5)]]],
    "audio": [[[(5.5, 9), (5.5, 11)], [(7.5, 8), (7.5, 12)], [(9.5, 7), (9.5, 13)],
               [(11.5, 9), (11.5, 11)]]],
    "video": [[[(6.5, 7.5), (10.5, 10), (6.5, 12.5), (6.5, 7.5)]]],
    "prompt": [[[(5.5, 7.5), (8, 10), (5.5, 12.5)], [(9, 12.5), (11, 12.5)]]],
}


def icon_16(kind, value):
    key = value if kind == "picto" else "bar"
    parts = [SHEET_16]
    for polylines in PICTOS_16[key]:
        parts.append(path(polylines, INK, 1))
    body = "\n  ".join(parts)
    return ('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16" '
            f'width="16" height="16">\n  {body}\n</svg>\n')


# --- what gets generated -----------------------------------------------------
# kind "tag" draws letters, kind "picto" draws a pictogram.

def many(kind, value, *names):
    return {name: (kind, value) for name in names}


ICONS = {}
ICONS.update(many("picto", "lines", "text-x-generic", "text-plain", "text-x-preview"))
ICONS.update(many("picto", "prompt", "text-x-script"))
ICONS.update(many("picto", "image", "image-x-generic", "image-png", "image-jpeg",
                  "image-gif", "image-bmp", "image-webp", "image-tiff", "image-avif",
                  "image-heif", "image-heic", "image-x-icon",
                  "image-vnd.microsoft.icon", "image-svg+xml", "image-x-xcf",
                  "image-x-bmp", "image-x-png", "image-x-tga"))
ICONS.update(many("picto", "audio", "audio-x-generic", "audio-mpeg", "audio-flac",
                  "audio-x-flac", "audio-ogg", "audio-x-vorbis+ogg", "audio-x-opus+ogg",
                  "audio-wav", "audio-x-wav", "audio-aac", "audio-mp4", "audio-x-mp3",
                  "audio-x-aiff", "audio-midi", "audio-x-midi"))
ICONS.update(many("picto", "video", "video-x-generic", "video-mp4", "video-x-matroska",
                  "video-webm", "video-mpeg", "video-quicktime", "video-x-msvideo",
                  "video-ogg", "video-x-flv", "video-x-ogm+ogg"))

TAGS = {
    "PY": ("text-x-python", "text-x-python3", "application-x-python-code"),
    "C": ("text-x-csrc",),
    "H": ("text-x-chdr",),
    "CPP": ("text-x-c++src",),
    "HPP": ("text-x-c++hdr",),
    "JAVA": ("text-x-java",),
    "JS": ("text-x-javascript", "application-javascript", "application-x-javascript",
           "text-javascript"),
    "TS": ("text-x-typescript", "application-typescript"),
    "RS": ("text-rust", "text-x-rust"),
    "GO": ("text-x-go",),
    "LUA": ("text-x-lua",),
    "PHP": ("text-x-php", "application-x-php"),
    "RB": ("text-x-ruby", "application-x-ruby"),
    "SH": ("application-x-shellscript", "text-x-shellscript", "text-x-sh",
           "application-x-sh"),
    "MK": ("text-x-makefile",),
    "JSON": ("application-json", "application-x-json"),
    "YML": ("application-x-yaml", "text-x-yaml", "application-yaml"),
    "TOML": ("application-toml", "text-x-toml"),
    "XML": ("text-xml", "application-xml"),
    "MD": ("text-x-markdown", "text-markdown"),
    "HTML": ("text-html", "application-xhtml+xml"),
    "CSS": ("text-css",),
    "SQL": ("text-x-sql", "application-sql", "application-x-sql"),
    "CSV": ("text-csv", "text-x-csv"),
    "LOG": ("text-x-log",),
    "DIFF": ("text-x-diff", "text-x-patch"),
    "TAR": ("application-x-tar",),
    "TGZ": ("application-x-compressed-tar",),
    "TBZ": ("application-x-bzip-compressed-tar", "application-x-bzip2-compressed-tar"),
    "TXZ": ("application-x-xz-compressed-tar",),
    "ZIP": ("application-zip", "application-x-zip", "application-x-zip-compressed"),
    "GZ": ("application-gzip", "application-x-gzip"),
    "BZ": ("application-x-bzip", "application-x-bzip2"),
    "XZ": ("application-x-xz",),
    "ZST": ("application-zstd", "application-x-zstd"),
    "7Z": ("application-x-7z-compressed",),
    "RAR": ("application-x-rar", "application-vnd.rar"),
    "DEB": ("application-vnd.debian.binary-package", "application-x-deb"),
    "RPM": ("application-x-rpm",),
    "JAR": ("application-x-java-archive", "application-java-archive"),
    "ISO": ("application-x-iso9660-image", "application-x-cd-image"),
    "PDF": ("application-pdf",),
    "PS": ("application-postscript",),
    "EPUB": ("application-epub+zip",),
    "RTF": ("application-rtf", "text-rtf"),
    "DOC": ("application-msword",
            "application-vnd.openxmlformats-officedocument.wordprocessingml.document"),
    "XLS": ("application-vnd.ms-excel",
            "application-vnd.openxmlformats-officedocument.spreadsheetml.sheet"),
    "PPT": ("application-vnd.ms-powerpoint",
            "application-vnd.openxmlformats-officedocument.presentationml.presentation",
            "application-vnd.openxmlformats-officedocument.presentationml.slideshow"),
    "ODT": ("application-vnd.oasis.opendocument.text",),
    "ODS": ("application-vnd.oasis.opendocument.spreadsheet",),
    "ODP": ("application-vnd.oasis.opendocument.presentation",),
    "Aa": ("font-x-generic",),
    "TTF": ("application-x-font-ttf", "font-ttf", "font-x-truetype"),
    "OTF": ("application-x-font-otf", "font-otf", "font-x-opentype"),
    "WOFF": ("font-woff", "application-font-woff", "font-woff2"),
    "EXE": ("application-x-executable", "application-x-pie-executable",
            "application-x-ms-dos-executable", "application-x-msdos-program",
            "application-vnd.microsoft.portable-executable"),
    "SO": ("application-x-sharedlib",),
    "BIN": ("application-octet-stream",),
    "?": ("unknown", "application-x-zerosize"),
}
for label, names in TAGS.items():
    ICONS.update(many("tag", label, *names))


def render(name):
    kind, value = ICONS[name]
    return icon_48(kind, value), icon_16(kind, value)


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--check", action="store_true",
                        help="report files that differ instead of writing them")
    args = parser.parse_args()

    stale = []
    for name in sorted(ICONS):
        big, small = render(name)
        for sub, text in (("scalable", big), ("16", small)):
            target = OUT / sub / f"{name}.svg"
            if args.check:
                if not target.is_file() or target.read_text() != text:
                    stale.append(str(target))
            else:
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_text(text)
    if args.check:
        for item in stale:
            print("stale:", item)
        return 1 if stale else 0
    print(f"wrote {len(ICONS)} icons x 2 sizes under {OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
