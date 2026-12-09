"""Builds media/cooldowny.gif for the README and the CurseForge page.

Smooth, the way to go: the script records the screen itself with ffmpeg.

    python tools/make_gif.py --record

It counts down 10 seconds: switch to the game and type /cd gif. Then it records the main screen for 35
seconds (the game must be in windowed or borderless fullscreen mode) and builds the GIF from seconds 8 to 20.

From a video you already have:

    python tools/make_gif.py "some recording.mp4" [--start 2] [--length 12]

ffmpeg finds nothing by itself: the script reads one frame, cuts the picture to Cooldowny (the stage has a
plain background, see crop_shots.py) and lets ffmpeg make a GIF at 15 frames a second with one palette.

From screenshots (choppy, the game takes at most one a second):

    python tools/make_gif.py --shots [--last 36] [screenshots folder]

Common options: --width 480, --fps 15, [out file] as the last argument.
"""
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

from crop_shots import DEFAULT_IN, content_box

DEFAULT_OUT = Path(__file__).resolve().parent.parent / "media" / "cooldowny.gif"


def option(argv, name, default):
    if name in argv:
        i = argv.index(name)
        value = argv[i + 1]
        del argv[i:i + 2]
        return type(default)(value)
    return default


def window_box(img):
    """Like content_box, but only rows and columns with plenty of content count: a mouse pointer or a stray
    speck next to the window does not widen the box."""
    rgb = img.convert("RGB")
    w, h = rgb.size
    px = rgb.load()
    cols, rows = [0] * w, [0] * h
    for y in range(0, h, 2):
        br, bg, bb = px[2, y]
        for x in range(0, w, 2):
            r, g, b = px[x, y]
            if abs(r - br) + abs(g - bg) + abs(b - bb) > 14:
                cols[x] += 1
                rows[y] += 1
    need = 40  # sampled pixels: a pointer is about 10 high and wide at every second pixel
    xs = [x for x in range(w) if cols[x] >= need]
    ys = [y for y in range(h) if rows[y] >= need]
    if not xs or not ys:
        return None
    m = 24
    return (max(0, xs[0] - m), max(0, ys[0] - m), min(w, xs[-1] + m), min(h, ys[-1] + m))


def union(a, b):
    if a is None:
        return b
    if b is None:
        return a
    return (min(a[0], b[0]), min(a[1], b[1]), max(a[2], b[2]), max(a[3], b[3]))


def from_video(video, out, width, fps, start, length):
    # the box: the union over a few frames, so a window that grows during the clip is not cut
    box = None
    with tempfile.TemporaryDirectory() as tmp:
        for i, t in enumerate((start + 0.5, start + length / 2, start + length - 0.5)):
            frame = Path(tmp) / f"f{i}.png"
            subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-ss", str(t), "-i", str(video),
                            "-frames:v", "1", str(frame)], check=True)
            with Image.open(frame) as img:
                box = union(box, window_box(img))
    if not box:
        sys.exit("found no Cooldowny window in the video")
    x, y, w, h = box[0], box[1], box[2] - box[0], box[3] - box[1]
    w, h = w - w % 2, h - h % 2
    scale = f"scale={min(width, w)}:-1:flags=lanczos"
    graph = (f"[0:v]crop={w}:{h}:{x}:{y},fps={fps},{scale},split[a][b];"
             f"[a]palettegen=max_colors=256:stats_mode=diff[p];[b][p]paletteuse=dither=none:diff_mode=rectangle")
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-ss", str(start), "-t", str(length), "-i", str(video),
                    "-filter_complex", graph, "-loop", "0", str(out)], check=True)


def from_shots(src, out, width, last, ms):
    shots = sorted(src.glob("WoWScrnShot_*.jpg"), key=lambda p: p.stat().st_mtime)[-last:]
    if not shots:
        sys.exit(f"no screenshots in {src}")
    images = [Image.open(p).convert("RGB") for p in shots]
    box = None
    for img in images:
        box = union(box, content_box(img))
    if not box:
        sys.exit("nothing found in the screenshots")
    w, h = box[2] - box[0], box[3] - box[1]
    size = (width, round(h * width / w)) if w > width else (w, h)
    frames = [img.crop(box).resize(size, Image.LANCZOS) for img in images]
    palette = frames[0].quantize(colors=255, method=Image.Quantize.MEDIANCUT)
    gif = [f.quantize(palette=palette, dither=Image.Dither.NONE) for f in frames]
    gif[0].save(out, save_all=True, append_images=gif[1:], duration=ms, loop=0, optimize=True, disposal=1)


def record(seconds, countdown):
    import time
    for left in range(countdown, 0, -1):
        print(f"recording starts in {left} s: switch to the game and type /cd gif", flush=True)
        time.sleep(1)
    video = Path(tempfile.gettempdir()) / "cooldowny-recording.mp4"
    # only the main screen: "desktop" alone spans every monitor, and the crop needs the stage at the left edge
    import ctypes
    ctypes.windll.user32.SetProcessDPIAware()
    w, h = ctypes.windll.user32.GetSystemMetrics(0), ctypes.windll.user32.GetSystemMetrics(1)
    print(f"recording {seconds} s ...", flush=True)
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "gdigrab", "-framerate", "30", "-draw_mouse", "0", "-t", str(seconds),
                    "-offset_x", "0", "-offset_y", "0", "-video_size", f"{w}x{h}", "-i", "desktop", "-c:v", "libx264", "-preset", "ultrafast", "-crf", "18", str(video)], check=True)
    return video


def main(argv):
    argv = list(argv)
    recording = "--record" in argv
    if recording:
        argv.remove("--record")
    shots = "--shots" in argv
    if shots:
        argv.remove("--shots")
    width = option(argv, "--width", 560)
    fps = option(argv, "--fps", 15)
    last = option(argv, "--last", 36)
    ms = option(argv, "--ms", 500)
    start = option(argv, "--start", 2.0)
    length = option(argv, "--length", 12.0)
    out = DEFAULT_OUT
    if argv and argv[-1].lower().endswith(".gif"):
        out = Path(argv.pop())
    out.parent.mkdir(parents=True, exist_ok=True)
    if recording:
        # /cd gif needs a moment to set the stage after the countdown: the clip starts 8 seconds in
        video = record(option(argv, "--seconds", 35), option(argv, "--countdown", 10))
        from_video(video, out, width, fps, option(argv, "--from", 8.0), length)
    elif shots:
        from_shots(Path(argv[0]) if argv else DEFAULT_IN, out, width, last, ms)
    else:
        if not argv:
            sys.exit(__doc__)
        from_video(Path(argv[0]), out, width, fps, start, length)
    print(f"{out} ({out.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main(sys.argv[1:])
