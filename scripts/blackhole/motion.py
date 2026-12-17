"""Generate a locked-camera close-up and a periodic plasma motion pass."""

import argparse
import json
import math
from pathlib import Path
import sys

import numpy as np
from PIL import Image, ImageFilter

SIZE = (3440, 1440)
VIDEO_SIZE = (2064, 864)
FPS, SECONDS = 20, 36
REFERENCE_SECONDS, PACE = 24, 1.35
PRESET = Path(__file__).resolve().parents[2] / "home/common/.config/theme/blackhole-camera.json"


def crop(wallpaper, output):
    preset = json.loads(PRESET.read_text())
    with Image.open(wallpaper) as image:
        if image.size != SIZE:
            raise SystemExit("The camera preset expects a 3440 × 1440 wallpaper.")
        width, height = image.size
        cx, cy = preset["x"] * width, preset["y"] * height
        dx, dy = width / (2 * preset["zoom"]), height / (2 * preset["zoom"])
        closeup = image.convert("RGB").resize(
            SIZE, Image.Resampling.LANCZOS, box=(cx - dx, cy - dy, cx + dx, cy + dy)
        )
    closeup.save(output)


def smooth(low, high, value):
    fraction = np.clip((value - low) / (high - low), 0, 1)
    return fraction * fraction * (3 - 2 * fraction)


def sample(image, x, y):
    x = np.clip(x, 0, image.shape[1] - 1.001)
    y = np.clip(y, 0, image.shape[0] - 1.001)
    x0 = x.astype(np.int32)
    y0 = y.astype(np.int32)
    fx = (x - x0).astype(np.float32)
    fy = (y - y0).astype(np.float32)
    top = image[y0, x0] * (1 - fx) + image[y0, x0 + 1] * fx
    bottom = image[y0 + 1, x0] * (1 - fx) + image[y0 + 1, x0 + 1] * fx
    return top * (1 - fy) + bottom * fy


def projected_orbit(x, y, center, tilt, flattening):
    """Return each pixel's offset, orbit tangent and deprojected distance."""
    dx, dy = x - center[0], y - center[1]
    cosine, sine = math.cos(tilt), math.sin(tilt)
    along = cosine * dx + sine * dy
    across = (-sine * dx + cosine * dy) / flattening
    tx = -cosine * across - sine * along * flattening
    ty = -sine * across + cosine * along * flattening
    return dx, dy, tx, ty, np.hypot(along, across)


def gas_fields(x, y, width, height):
    edge = (smooth(0.0, 0.07, x / width) * smooth(1.0, 0.93, x / width)
            * smooth(0.0, 0.08, y / height) * smooth(1.0, 0.91, y / height))
    offset_from_disc = y / height - (0.88 - 0.72 * x / width)
    near_side = smooth(-0.15, 0.14, offset_from_disc)

    # The far side follows the lensed arc and the surrounding plumes.
    *far_orbit, far_radius = projected_orbit(x, y, (1.11 * height, 0.577 * height), -0.526, 0.773)
    far_radius /= height
    far_mask = (smooth(0.674, 0.748, far_radius) * smooth(2.05, 1.22, far_radius)
                * (1 - near_side) * edge)
    far_speed = 0.62 / (1 + (far_radius / 0.98) ** 1.65)

    # The near side includes the streams below the tilted disc.
    *near_orbit, near_radius = projected_orbit(x, y, (0.47 * width, 0.445 * height), -0.292, 0.29)
    near_radius /= height
    near_mask = near_side * smooth(0.94, 0.49, offset_from_disc) * edge
    near_speed = 0.76 / (1 + (near_radius / 0.69) ** 1.65)

    return (
        (far_mask, far_speed, far_orbit),
        (near_mask, near_speed, near_orbit),
    )


def orbit_samples(detail, x, y, orbit, phase):
    dx, dy, tx, ty = orbit
    cosine, sine = np.cos(phase) - 1, np.sin(phase)
    return sample(detail, x + cosine * dx - sine * tx, y + cosine * dy - sine * ty)


def stream(plate):
    with Image.open(plate) as closeup:
        frame = closeup.convert("RGB").resize(VIDEO_SIZE, Image.Resampling.LANCZOS)
    still = np.asarray(frame)
    base = still.astype(np.float32)
    width, height = VIDEO_SIZE
    x, y = np.meshgrid(np.arange(width, dtype=np.float32), np.arange(height, dtype=np.float32))

    light = frame.convert("L")
    local = np.asarray(light.filter(ImageFilter.GaussianBlur(radius=13)), dtype=np.float32)
    broad = np.asarray(light.filter(ImageFilter.GaussianBlur(radius=38)), dtype=np.float32)
    visible_gas = smooth(10, 32, local)
    # Large folds travel with the fine filaments. The softer light stays in the plate.
    structure = np.asarray(light, dtype=np.float32) - 0.83 * broad
    far, near = gas_fields(x, y, width, height)

    u, v = x / width, y / height
    phase_map = 10 * u - 5 * v + 1.2 * np.sin(8 * v + 3 * u) + 0.6 * np.sin(17 * u - 12 * v)
    strength = 0.16 * np.minimum(broad, 78) * visible_gas
    brightness_cos = strength * np.cos(phase_map) * (far[0] + near[0])
    brightness_sin = strength * np.sin(phase_map) * (far[0] - near[0])
    angular_travel = PACE * SECONDS / REFERENCE_SECONDS

    passes = []
    for mask, speed, orbit in (far, near):
        weight = 0.93 * mask * visible_gas
        active = weight > 0.006
        passes.append((active, x[active], y[active], weight[active], speed[active] * angular_travel,
                       tuple(channel[active] for channel in orbit), structure[active]))

    total_frames = FPS * SECONDS
    for index in range(total_frames):
        if index == 0:
            sys.stdout.buffer.write(still.tobytes())
            continue

        phase = index / total_frames
        a, b = (phase + 0.5) % 1, phase
        # The inactive sample wraps as its weight reaches zero.
        weight = math.sin(math.pi * a) ** 2
        angle = math.tau * phase
        drift = brightness_cos * (math.cos(angle) - 1) + brightness_sin * math.sin(angle)
        for active, gx, gy, mask, speed, orbit, original in passes:
            first = orbit_samples(structure, gx, gy, orbit, speed * (a - 0.5))
            second = orbit_samples(structure, gx, gy, orbit, speed * (b - 0.4))
            drift[active] += mask * (first * weight + second * (1 - weight) - original)
        output = np.rint(np.clip(base + drift[..., None], 0, 255)).astype(np.uint8)
        sys.stdout.buffer.write(output.tobytes())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_subparsers(dest="mode", required=True)
    crop_parser = modes.add_parser("crop")
    crop_parser.add_argument("wallpaper")
    crop_parser.add_argument("output")
    stream_parser = modes.add_parser("stream")
    stream_parser.add_argument("closeup")
    args = parser.parse_args()
    if args.mode == "crop":
        crop(args.wallpaper, args.output)
    else:
        stream(args.closeup)


if __name__ == "__main__":
    main()
