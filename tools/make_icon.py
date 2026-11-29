"""Draws Talker's app icon: two speech bubbles on true black, hers in grey and his in a coral-to-rose gradient.

python tools/make_icon.py   ->   App/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png and shots/icon-preview.png
"""
import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "App", "Assets.xcassets", "AppIcon.appiconset", "AppIcon-1024.png")
S = 4  # drawn four times larger, then scaled down, for smooth edges
N = 1024 * S

EMBER = (255, 115, 92)
ROSE = (255, 64, 120)
GREY = (44, 44, 50)


def gradient(size, a, b):
    """Diagonal gradient from the top left to the bottom right."""
    w, h = size
    small = Image.new("RGB", (64, 64))
    px = small.load()
    for y in range(64):
        for x in range(64):
            t = (x + y) / 126
            px[x, y] = tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))
    return small.resize((w, h), Image.BILINEAR)


def bubble(draw, box, radius, tail, fill):
    """A rounded bubble with a small tail; `tail` is a list of three points."""
    draw.rounded_rectangle(box, radius=radius, fill=fill)
    draw.polygon(tail, fill=fill)


def main():
    img = Image.new("RGB", (N, N), (0, 0, 0))

    # Her bubble: grey, upper left, tail at the bottom left.
    d = ImageDraw.Draw(img)
    her = (150 * S, 190 * S, 660 * S, 520 * S)
    bubble(d, her, 120 * S, [(210 * S, 470 * S), (170 * S, 610 * S), (330 * S, 505 * S)], GREY)
    for i in range(3):
        cx = (300 + i * 105) * S
        cy = 355 * S
        r = 30 * S
        d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=(120, 120, 130))

    # His bubble: gradient, lower right, tail at the bottom right, overlapping hers with a black gap.
    mask = Image.new("L", (N, N), 0)
    m = ImageDraw.Draw(mask)
    his = (330 * S, 430 * S, 880 * S, 800 * S)
    gap = Image.new("L", (N, N), 0)
    g = ImageDraw.Draw(gap)
    pad = 26 * S
    bubble(g, (his[0] - pad, his[1] - pad, his[2] + pad, his[3] + pad), 150 * S,
           [(800 * S, 740 * S), (870 * S, 900 * S), (690 * S, 800 * S)], 255)
    img.paste((0, 0, 0), (0, 0), gap)
    bubble(m, his, 130 * S, [(790 * S, 745 * S), (848 * S, 878 * S), (700 * S, 790 * S)], 255)
    img.paste(gradient((N, N), EMBER, ROSE), (0, 0), mask)

    # Three lines of "text" in his bubble: the scripted reply.
    d = ImageDraw.Draw(img)
    for i, width in enumerate((380, 300, 200)):
        x0 = 420 * S
        y0 = (520 + i * 78) * S
        d.rounded_rectangle((x0, y0, x0 + width * S, y0 + 34 * S), radius=17 * S, fill=(255, 255, 255))

    img = img.resize((1024, 1024), Image.LANCZOS)
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.save(OUT, "PNG")
    shots = os.path.join(ROOT, "shots")
    os.makedirs(shots, exist_ok=True)
    # Preview as the Home Screen shows it: rounded corners, at 180 px and at full size.
    preview = Image.new("RGB", (1024 + 240, 1024), (18, 18, 20))
    corner = Image.new("L", (1024, 1024), 0)
    ImageDraw.Draw(corner).rounded_rectangle((0, 0, 1023, 1023), radius=230, fill=255)
    preview.paste(img, (0, 0), corner)
    small = img.resize((180, 180), Image.LANCZOS)
    small_corner = corner.resize((180, 180), Image.LANCZOS)
    preview.paste(small, (1054, 60), small_corner)
    preview.save(os.path.join(shots, "icon-preview.png"), "PNG")
    print("wrote", OUT)


if __name__ == "__main__":
    main()
