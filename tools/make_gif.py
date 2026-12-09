"""Builds media/cooldowny.gif from the picture series of /cd gif.

Takes the last N screenshots, cuts them all to one box around Cooldowny (the union of what each picture
shows, so the window does not jump), scales them down and writes a looping GIF with one shared palette.

    python tools/make_gif.py [--last 36] [--width 480] [--ms 500] [screenshots folder] [out file]
"""
import sys
from pathlib import Path

from PIL import Image

from crop_shots import DEFAULT_IN, content_box

DEFAULT_OUT = Path(__file__).resolve().parent.parent / "media" / "cooldowny.gif"


def option(argv, name, default):
    if name in argv:
        value = argv[argv.index(name) + 1]
        del argv[argv.index(name):argv.index(name) + 2]
        return type(default)(value)
    return default


def main(argv):
    argv = list(argv)
    last = option(argv, "--last", 36)
    width = option(argv, "--width", 480)
    ms = option(argv, "--ms", 500)  # /cd gif takes a picture every 1.05 seconds: plays about twice as fast
    src = Path(argv[0]) if len(argv) > 0 else DEFAULT_IN
    out = Path(argv[1]) if len(argv) > 1 else DEFAULT_OUT

    shots = sorted(src.glob("WoWScrnShot_*.jpg"), key=lambda p: p.stat().st_mtime)[-last:]
    if not shots:
        sys.exit(f"no screenshots in {src}")
    images = [Image.open(p).convert("RGB") for p in shots]

    box = None
    for img in images:
        b = content_box(img)
        if not b:
            continue
        box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
    if not box:
        sys.exit("nothing found in the screenshots")

    w, h = box[2] - box[0], box[3] - box[1]
    size = (width, round(h * width / w)) if w > width else (w, h)
    frames = [img.crop(box).resize(size, Image.LANCZOS) for img in images]

    # one palette for all frames, so colours do not flicker from frame to frame
    palette = frames[0].quantize(colors=255, method=Image.Quantize.MEDIANCUT)
    gif = [f.quantize(palette=palette, dither=Image.Dither.NONE) for f in frames]
    out.parent.mkdir(parents=True, exist_ok=True)
    gif[0].save(out, save_all=True, append_images=gif[1:], duration=ms, loop=0, optimize=True, disposal=1)
    print(f"{len(gif)} frames, {size[0]}x{size[1]} -> {out} ({out.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main(sys.argv[1:])
