"""Builds glyphs.png: the ASCII characters the shader draws with, white on black.

8 x 4 grid; each slot has the same 1 : 1.45 shape as a shader cell, and the
glyph sits where the original canvas renderer puts it (font = 0.74 x cell
height, weight 600, centred, 1px low).  Slot order must match the G_* ids in
animals-core.hlsl.
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

GLYPHS = [" ", ".", ":", ";", "+", "=", "*", "%", "#", "@", "o", "8", "-", "\\", "|", "/",
          "'", ",", "`", "\u25cf", "{", "}", "~", "\u00a7"]
COLS, ROWS = 8, 4
CW, CH = 32, 46  # 2x the typical on-screen cell, so bilinear minification acts as a box filter

FONT = "C:/Windows/Fonts/CascadiaMono.ttf"


def main() -> None:
    font = ImageFont.truetype(FONT, round(CH * 0.74))
    try:
        font.set_variation_by_name("SemiBold")
    except Exception:
        pass
    img = Image.new("RGB", (COLS * CW, ROWS * CH), (0, 0, 0))
    draw = ImageDraw.Draw(img)
    for i, ch in enumerate(GLYPHS):
        x0, y0 = (i % COLS) * CW, (i // COLS) * CH
        cx, cy = x0 + CW / 2, y0 + CH / 2 + CH / 17
        if ch == "\u25cf":  # a round dot that fills about half the cell, like the canvas font's
            r = CW * 0.3
            draw.ellipse((cx - r, cy - r - CH / 17, cx + r, cy + r - CH / 17), fill=(255, 255, 255))
            continue
        draw.text((cx, cy), ch, font=font, fill=(255, 255, 255), anchor="mm")
    out = Path(__file__).with_name("glyphs.png")
    img.save(out)
    print(out, img.size)


if __name__ == "__main__":
    main()
