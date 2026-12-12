"""Draws the app icon: the days of a month as dots, today in a circle.

    python scripts/design/make_icon.py

Writes the light, dark and tinted icons of App/Resources/Assets.xcassets (needs Pillow).
"""
from pathlib import Path

from PIL import Image, ImageDraw

SIZE, SUPER = 1024, 4
COLUMNS, ROWS, MISSING = 5, 4, 2     # the last row is short, like a month's
STEP_X, STEP_Y = 152, 164
DOT, RING, RING_WIDTH = 30, 78, 18
TODAY = (2, 2)


def draw(background, ink):
    image = Image.new("RGB", (SIZE * SUPER, SIZE * SUPER), background)
    pen = ImageDraw.Draw(image)

    def disc(x, y, radius, fill):
        pen.ellipse([(x - radius) * SUPER, (y - radius) * SUPER, (x + radius) * SUPER, (y + radius) * SUPER], fill=fill)

    left = SIZE / 2 - STEP_X * (COLUMNS - 1) / 2
    top = SIZE / 2 - STEP_Y * (ROWS - 1) / 2
    for row in range(ROWS):
        for column in range(COLUMNS - (MISSING if row == ROWS - 1 else 0)):
            x, y = left + column * STEP_X, top + row * STEP_Y
            if (column, row) == TODAY:
                disc(x, y, RING, ink)
                disc(x, y, RING - RING_WIDTH, background)
            disc(x, y, DOT, ink)
    return image.resize((SIZE, SIZE), Image.LANCZOS)


folder = Path(__file__).resolve().parents[2] / "App/Resources/Assets.xcassets/AppIcon.appiconset"
draw((255, 255, 255), (0, 0, 0)).save(folder / "AppIcon-1024.png")
draw((20, 20, 20), (255, 255, 255)).save(folder / "AppIcon-dark-1024.png")
draw((0, 0, 0), (235, 235, 235)).save(folder / "AppIcon-tinted-1024.png")
