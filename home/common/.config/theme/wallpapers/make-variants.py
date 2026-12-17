#!/usr/bin/env python3
"""Regenerates the Croissant wallpapers from the wireframe in ../greeter.png.

    python3 make-variants.py            # run from this directory

`wire` is the greeter art flattened on the deep surface #0B1118. The other
three keep its geometry and only recolour the lines: the wire is a luminance
map above the background, so each variant is that map pushed through a
two-point ramp from #0B1118 to a tint. Pure Pillow, one lookup table per
channel, no numpy.
"""

from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parent / "greeter.png"
BACKGROUND = (0x0B, 0x11, 0x18)
SIZE = (2560, 1440)

# name -> (tint at full line strength, how much of the ramp the brightest line reaches)
VARIANTS = {
    "amber": ((0xFF, 0xD4, 0x00), 0.80),
    "blueprint": ((0x4B, 0x9B, 0xFF), 0.85),
    "mono": ((0xD8, 0xD8, 0xD8), 0.70),
}


def flatten(path):
    art = Image.open(path).convert("RGBA")
    base = Image.new("RGBA", art.size, BACKGROUND + (255,))
    base.alpha_composite(art)
    flat = base.convert("RGB")
    if flat.size != SIZE:
        flat = flat.resize(SIZE, Image.LANCZOS)
    return flat


def ramp(tint, reach):
    """One 256-entry table per channel mapping line strength to a colour."""
    tables = []
    for channel in range(3):
        low, high = BACKGROUND[channel], tint[channel]
        tables.append([round(low + (high - low) * reach * i / 255) for i in range(256)])
    return tables


def recolour(flat, tint, reach):
    luma = flat.convert("L")
    floor = luma.getextrema()[0]
    top = luma.getextrema()[1]
    span = max(top - floor, 1)
    # Stretch so the brightest wire reaches the ramp end, whatever the source level.
    strength = luma.point([min(255, max(0, round((i - floor) * 255 / span))) for i in range(256)])
    channels = [strength.point(table) for table in ramp(tint, reach)]
    return Image.merge("RGB", channels)


def save(image, name):
    target = HERE / f"{name}.png"
    image.save(target, optimize=True)
    print(f"{target.name}: {target.stat().st_size // 1024} KiB")


def main():
    flat = flatten(SOURCE)
    save(flat, "wire")
    for name, (tint, reach) in VARIANTS.items():
        save(recolour(flat, tint, reach), name)


if __name__ == "__main__":
    main()
