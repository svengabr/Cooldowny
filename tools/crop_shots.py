"""Crops the pictures of /cd shots to what Cooldowny shows, for the CurseForge gallery.

The shots have a plain background that only changes from top to bottom, so every row has one background
colour. Pixels that differ from their row's colour are Cooldowny; the picture is cut around them with some
margin and saved as PNG.

    python tools/crop_shots.py [screenshots folder] [out folder] [--last N]

Defaults: the Forever Screenshots folder, media/gallery, the last 8 screenshots.
"""
import sys
from pathlib import Path

from PIL import Image

DEFAULT_IN = Path("C:/Spiele/World of Warcraft/_forever_/Screenshots")
DEFAULT_OUT = Path(__file__).resolve().parent.parent / "media" / "gallery"
MARGIN = 48  # pixels around the content
LIMIT = 14  # difference from the row colour that counts as content


def content_box(img):
    small = img.convert("RGB")
    w, h = small.size
    px = small.load()
    left, top, right, bottom = w, h, -1, -1
    for y in range(0, h, 2):
        # the row's background: the colour at the far left, where Cooldowny never is
        br, bg, bb = px[2, y]
        for x in range(0, w, 2):
            r, g, b = px[x, y]
            if abs(r - br) + abs(g - bg) + abs(b - bb) > LIMIT:
                if x < left:
                    left = x
                if x > right:
                    right = x
                if y < top:
                    top = y
                if y > bottom:
                    bottom = y
    if right < 0:
        return None
    return (max(0, left - MARGIN), max(0, top - MARGIN), min(w, right + MARGIN), min(h, bottom + MARGIN))


def main(argv):
    args = [a for a in argv if not a.startswith("--")]
    last = 8
    if "--last" in argv:
        last = int(argv[argv.index("--last") + 1])
        args = [a for a in args if a != str(last)]
    src = Path(args[0]) if len(args) > 0 else DEFAULT_IN
    out = Path(args[1]) if len(args) > 1 else DEFAULT_OUT
    out.mkdir(parents=True, exist_ok=True)
    shots = sorted(src.glob("WoWScrnShot_*.jpg"), key=lambda p: p.stat().st_mtime)[-last:]
    for i, shot in enumerate(shots, 1):
        with Image.open(shot) as img:
            box = content_box(img)
            if not box:
                print(f"skipped {shot.name}: nothing found")
                continue
            target = out / f"cooldowny-{i}.png"
            img.crop(box).save(target)
            print(f"{shot.name} -> {target.name} {box[2] - box[0]}x{box[3] - box[1]}")


if __name__ == "__main__":
    main(sys.argv[1:])
