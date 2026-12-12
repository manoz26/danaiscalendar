"""App Store images from the CI screenshots of StoreScreenshotTests: a short title over each screen.

    python scripts/design/make_store_images.py <screenshots folder> <output folder> [style]

Sizes accepted by App Store Connect (checked 12 December 2026): iPad 13" 2064 x 2752,
iPhone 6.9" 1320 x 2868, no alpha. Styles: "white" (the page continues to the edges) and
"grey" (the screen on quiet grey paper).
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

FONTS = Path(__file__).resolve().parents[2] / "App/Resources/Fonts"
TITLES = {
    "ipad13": {
        "1-month": ("Ο μήνας σου,\nμε τα γράμματά σου.", "Your month,\nin your handwriting."),
        "2-week": ("Χώρος για\nκάθε μέρα.", "Room for\nevery day."),
        "3-journal": ("Ένα τετράδιο\nγια όλα τα άλλα.", "A journal for\neverything else."),
        "4-sketch": ("Ένα σκίτσο,\nόποτε θες.", "A sketch,\nany time."),
        "5-year": ("Όλη η χρονιά\nμε μια ματιά.", "The whole year\nat a glance."),
        "6-tobuy": ("Όσα θέλεις\nνα αγοράσεις.", "Everything\nto buy."),
    },
    "iphone": {
        "1-month": ("Ό,τι έγραψες,\nκαι στο iPhone.", "What you wrote,\non iPhone too."),
        "2-today": ("Το σήμερα,\nμε μια ματιά.", "Today,\nat a glance."),
        "3-lists": ("Οι λίστες σου,\nμαζί σου.", "Your lists,\nwith you."),
        "4-journal": ("Το τετράδιό σου,\nπαντού.", "Your journal,\neverywhere."),
    },
}
# Title size, top of the title, top of the screen, width of the screen, corner radius, status bar to hide.
METRICS = {
    "ipad13": dict(size=132, title=170, top=640, width=1640, radius=44, bar=58),
    "iphone": dict(size=112, title=190, top=620, width=1040, radius=96, bar=0),
}


def compose(screen, title, metrics, style):
    paper = (255, 255, 255) if style == "white" else (238, 238, 236)
    image = Image.new("RGB", screen.size, paper)
    width, height = screen.size
    screen = screen.convert("RGB")
    if metrics["bar"]:  # The iPad's status bar shows the simulator's real date.
        ImageDraw.Draw(screen).rectangle([0, 0, width, metrics["bar"]], fill=screen.getpixel((4, metrics["bar"] + 4)))
    scale = metrics["width"] / width
    small = screen.resize((metrics["width"], round(height * scale)), Image.LANCZOS)
    left = (width - metrics["width"]) // 2
    box = [left, metrics["top"], left + small.width, metrics["top"] + small.height]

    shadow = Image.new("L", image.size, 0)
    ImageDraw.Draw(shadow).rounded_rectangle([box[0], box[1] + 14, box[2], box[3]], metrics["radius"], fill=46 if style == "white" else 34)
    image.paste((0, 0, 0), (0, 0), shadow.filter(ImageFilter.GaussianBlur(46)))
    mask = Image.new("L", (small.width * 2, small.height * 2), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, mask.width - 1, mask.height - 1], metrics["radius"] * 2, fill=255)
    image.paste(small, box[:2], mask.resize(small.size, Image.LANCZOS))

    pen = ImageDraw.Draw(image)
    font = ImageFont.truetype(str(FONTS / "Inter-Medium.ttf"), metrics["size"])
    for index, line in enumerate(title.split("\n")):
        # Tight letter-spacing, like the big titles of the app.
        advance = [font.getlength(line[:i + 1]) - font.getlength(line[:i]) - metrics["size"] * 0.03 for i in range(len(line))]
        x = (width - sum(advance)) / 2
        y = metrics["title"] + index * metrics["size"] * 1.12
        for letter, step in zip(line, advance):
            pen.text((x, y), letter, font=font, fill=(17, 17, 17))
            x += step
    return image


if __name__ == "__main__":
    source, output = Path(sys.argv[1]), Path(sys.argv[2])
    style = sys.argv[3] if len(sys.argv) > 3 else "grey"
    for device, titles in TITLES.items():
        for column, language in enumerate(("el", "en")):
            folder = output / language / ("iPad" if device == "ipad13" else "iPhone")
            folder.mkdir(parents=True, exist_ok=True)
            for name, texts in titles.items():
                file = source / f"{device}-{language}-store-{name}.png"
                if not file.exists():
                    print("missing", file.name)
                    continue
                compose(Image.open(file), texts[column], METRICS[device], style).save(folder / f"{name}.png")
    print("done:", output)
