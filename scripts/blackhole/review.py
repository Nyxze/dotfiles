"""Build comparison sheets and measure the decoded loop boundary."""

import argparse
import json
import subprocess

import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageOps

SIZE = (3440, 1440)
THUMB = (760, 318)
CROPS = ((1850, 220, 2470, 490), (450, 735, 1070, 1005))


def sheet(args):
    with Image.open(args.reference) as reference_file, Image.open(args.render) as render_file:
        reference = ImageOps.fit(reference_file.convert("RGB"), SIZE)
        draft = render_file.size != SIZE
        render = render_file.convert("RGB").resize(SIZE, Image.Resampling.LANCZOS)
    canvas = Image.new("RGB", (1548, 970), "#111a23")
    draw = ImageDraw.Draw(canvas)
    font = ImageFont.load_default(size=17)
    for x, label, frame in (
        (10, "Reference", reference),
        (778, "Draft scaled to 3440 × 1440" if draft else "Render", render),
    ):
        draw.text((x, 7), label, font=font, fill="#e8edf1")
        canvas.paste(frame.resize(THUMB, Image.Resampling.LANCZOS), (x, 34))
        for index, box in enumerate(CROPS):
            y = 380 + index * 296
            draw.text((x, y - 22), ("Sky detail", "Architecture detail")[index], font=font, fill="#aab7c2")
            canvas.paste(frame.crop(box), (x, y))
    canvas.save(args.output, quality=94)


def decoded_stats(path):
    meta = subprocess.check_output(
        ["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_streams", "-of", "json", path]
    )
    stream = json.loads(meta)["streams"][0]
    width, height = stream["width"], stream["height"]
    command = ["ffmpeg", "-v", "error", "-threads", "4", "-i", path, "-map", "0:v:0",
               "-filter_threads", "4", "-f", "rawvideo", "-pix_fmt", "gray", "-threads", "4", "-"]
    with subprocess.Popen(command, stdout=subprocess.PIPE) as decoder:
        first = previous = None
        steps = []
        while data := decoder.stdout.read(width * height):
            current = np.frombuffer(data, np.uint8).astype(np.int16)
            if first is None:
                first = current
            else:
                steps.append(float(np.abs(current - previous).mean()))
            previous = current
    if decoder.returncode or not steps:
        raise SystemExit("Could not decode two complete frames.")
    difference = np.abs(previous - first)
    return {
        "width": width,
        "height": height,
        "frames": len(steps) + 1,
        "seam_mean_luma_delta": float(difference.mean()),
        "median_step_mean_luma_delta": float(np.median(steps)),
        "p95_step_mean_luma_delta": float(np.percentile(steps, 95)),
        "seam_peak_luma_delta": int(difference.max()),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_subparsers(required=True)
    compare = modes.add_parser("sheet")
    compare.add_argument("reference")
    compare.add_argument("render")
    compare.add_argument("output")
    compare.set_defaults(run=sheet)
    seam = modes.add_parser("seam")
    seam.add_argument("video")
    seam.set_defaults(run=lambda args: print(json.dumps(decoded_stats(args.video), indent=2)))
    args = parser.parse_args()
    args.run(args)


if __name__ == "__main__":
    main()
