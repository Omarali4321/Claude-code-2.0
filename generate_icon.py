#!/usr/bin/env python3
"""Generate AppForClaude app icon in all macOS sizes."""
from PIL import Image, ImageDraw
import math, os

ICON_DIR = "AppForClaude/Assets.xcassets/AppIcon.appiconset"

SIZES = [
    (16, 1), (16, 2),
    (32, 1), (32, 2),
    (128, 1), (128, 2),
    (256, 1), (256, 2),
    (512, 1), (512, 2),
]

def draw_sparkle(draw, cx, cy, outer_r, inner_r, color, rotation=0):
    """Draw a 4-pointed star."""
    pts = []
    for i in range(8):
        angle = math.radians(rotation + i * 45)
        r = outer_r if i % 2 == 0 else inner_r
        pts.append((cx + r * math.cos(angle), cy + r * math.sin(angle)))
    draw.polygon(pts, fill=color)

def make_icon(size):
    img = Image.new("RGB", (size, size))
    draw = ImageDraw.Draw(img)

    # --- Gradient background: deep purple (#7C3AED) -> lighter purple (#A855F7) ---
    for y in range(size):
        t = y / size
        r = int(124 * (1 - t) + 168 * t)
        g = int(58 * (1 - t) + 85 * t)
        b = int(237 * (1 - t) + 247 * t)
        draw.line([(0, y), (size - 1, y)], fill=(r, g, b))

    white = (255, 255, 255, 255)

    # --- Two main sparkle stars (Claude-style) ---
    # Larger star (top-left area)
    star1_cx = cx = size * 0.38
    star1_cy = cy = size * 0.42
    star1_outer = size * 0.28
    star1_inner = size * 0.08
    draw_sparkle(draw, star1_cx, star1_cy, star1_outer, star1_inner, white, rotation=0)

    # Smaller star (bottom-right area)
    star2_cx = size * 0.64
    star2_cy = size * 0.60
    star2_outer = size * 0.18
    star2_inner = size * 0.05
    draw_sparkle(draw, star2_cx, star2_cy, star2_outer, star2_inner, white, rotation=15)

    # --- Small accent sparkles ---
    small_r = size * 0.06
    small_inner = size * 0.018
    accents = [
        (size * 0.18, size * 0.22, 10),
        (size * 0.80, size * 0.30, 20),
        (size * 0.75, size * 0.80, 5),
        (size * 0.22, size * 0.78, 25),
    ]
    for ox, oy, rot in accents:
        draw_sparkle(draw, ox, oy, small_r, small_inner, white, rotation=rot)

    return img

def main():
    os.makedirs(ICON_DIR, exist_ok=True)

    base = make_icon(1024)

    files = {}
    for base_size, scale in SIZES:
        px = base_size * scale
        fname = f"icon_{base_size}x{base_size}@{scale}x.png"
        resized = base.resize((px, px), Image.LANCZOS)
        resized.save(os.path.join(ICON_DIR, fname))
        files[(base_size, scale)] = fname
        print(f"  {fname}  ({px}x{px})")

    # Write Contents.json
    entries = []
    for base_size, scale in SIZES:
        fname = files[(base_size, scale)]
        entries.append(f'''    {{
      "filename" : "{fname}",
      "idiom" : "mac",
      "scale" : "{scale}x",
      "size" : "{base_size}x{base_size}"
    }}''')

    contents = f'''{{
  "images" : [
{",".join(entries)}
  ],
  "info" : {{
    "author" : "xcode",
    "version" : 1
  }}
}}'''
    with open(os.path.join(ICON_DIR, "Contents.json"), "w") as f:
        f.write(contents)
    print(f"\nContents.json written. All {len(SIZES)} sizes generated in {ICON_DIR}/")

if __name__ == "__main__":
    main()
