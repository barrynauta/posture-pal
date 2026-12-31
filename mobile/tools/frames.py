#!/usr/bin/env python3
"""Makes mobile/Shared/Frames from the Mac artwork in Pal/Resources: small ready-cut pictures per character.

The Mac app cuts sheets while it runs; a watch should not have to. Run again after a change in the artwork:
    pip install pillow numpy scipy && python3 mobile/tools/frames.py
"""
import json, shutil
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage as nd

ROOT = Path(__file__).resolve().parents[2]
SRC, OUT = ROOT / "Pal/Resources", ROOT / "mobile/Shared/Frames"
HEIGHT = 360

def cut(cell):
    """Clears the white around a drawing and keeps the white inside its outline."""
    a = np.array(cell.convert("RGBA"))
    light = (a[..., 3] < 20) | (a[..., :3] > 228).all(-1)
    seal = np.ones((13, 13), bool)
    free = ~nd.binary_dilation(~light, seal)
    labels, _ = nd.label(np.pad(free, 1, constant_values=True))
    outside = (labels == labels[0, 0])[1:-1, 1:-1]
    outside = nd.binary_dilation(outside, np.ones((15, 15), bool)) & light
    alpha = np.where(outside, 0, a[..., 3]).astype(float)
    rim = nd.binary_dilation(outside, np.ones((3, 3), bool)) & ~outside
    low = a[..., :3].min(-1).astype(float)
    soft = rim & (low > 170) & (a[..., 3] > 250)
    alpha[soft] = np.clip((255 - low[soft]) * 3, 0, 255)
    a[..., 3] = alpha.astype(np.uint8)
    return Image.fromarray(a)

def save(name, frames, **info):
    """All frames on one canvas (already lined up), trimmed together, small, 256 colours."""
    boxes = [f.getchannel("A").point(lambda v: 255 if v > 30 else 0).getbbox() for f in frames]
    x0, y0 = min(b[0] for b in boxes) - 4, min(b[1] for b in boxes) - 4
    x1, y1 = max(b[2] for b in boxes) + 4, max(b[3] for b in boxes) + 2
    folder = OUT / name
    folder.mkdir(parents=True)
    for i, f in enumerate(frames):
        f = f.crop((x0, y0, x1, y1)).convert("RGBa")
        f = f.resize((round(HEIGHT * f.width / f.height), HEIGHT), Image.LANCZOS).convert("RGBA")
        f.quantize(256, method=Image.Quantize.FASTOCTREE, dither=Image.Dither.FLOYDSTEINBERG).save(folder / f"{i:02d}.png", optimize=True)
    (folder / "info.json").write_text(json.dumps(info) + "\n")

def sheet(name, posed, hero):
    im = Image.open(SRC / f"Sheets/{name}.png").convert("RGBA")
    c = im.width // 4
    cells = [cut(im.crop((x * c, y * c, (x + 1) * c, (y + 1) * c))) for y in range(4) for x in range(4)]
    box = [f.getchannel("A").point(lambda v: 255 if v > 40 else 0).getbbox() for f in cells]
    out = []
    for i, f in enumerate(cells):
        floor = max(b[3] for b in box[i // 4 * 4:i // 4 * 4 + 4])       # a jump stays a jump
        low = f.crop((0, box[i][1] + (box[i][3] - box[i][1]) * 2 // 3, c, c)).getchannel("A").point(lambda v: 255 if v > 40 else 0).getbbox()
        canvas = Image.new("RGBA", (c * 2, c * 2))
        canvas.paste(f, (c - (low[0] + low[2]) // 2, c * 2 - 10 - floor))
        out.append(canvas)
    save(name, out, sequence=list(range(16)), posed=posed, seconds=7.0, bubbleAt=0.42, hero=hero)

def bear():
    legs = Image.open(SRC / "Bear/legs.png").convert("RGBA")
    def pose(i):
        up = Image.open(SRC / f"Bear/upper-{i:02d}.png").convert("RGBA")
        return Image.alpha_composite(legs, up)
    picks = list(range(0, 39, 3)) + [39]
    frames = [pose(i) for i in picks]
    w, h = legs.size
    for s in (1.02, 1.04):                                                  # standing tall, feet on the floor
        t = frames[0].resize((w, round(h * s)), Image.LANCZOS)
        c = Image.new("RGBA", (w, h + 40)); c.paste(t, (0, h + 40 - t.height)); frames.append(c)
    base = []
    for f in frames[:len(picks)]:
        c = Image.new("RGBA", (w, h + 40)); c.paste(f, (0, 40)); base.append(c)
    n = len(picks)
    seq = [0] + list(range(n)) + [n - 1] * 4 + list(range(n - 1, -1, -1)) + [n] + [n + 1] * 12
    save("bear", base + frames[n:], sequence=seq, posed=False, seconds=6.5, bubbleAt=0.72, hero=n + 1)

if OUT.exists(): shutil.rmtree(OUT)
bear()
sheet("owl", False, 10)
sheet("panda-bamboo", False, 5)
sheet("panda-martial-arts", True, 0)
