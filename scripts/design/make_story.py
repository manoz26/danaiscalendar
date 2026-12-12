"""Writes the made-up planner of the App Store screenshots: UITests/Story/story-<language>.json.

    python scripts/design/make_story.py [preview folder]

March 2027, in Greek and in English: events, lists, a journal page, a sketch, and the ink
on each page as strokes in canvas units (1000 x 1400). Nothing in it is anyone's.
With a folder, also draws quick previews there (needs Pillow).
"""
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
from handwriting import G, write  # noqa: E402

PINK, BLACK, RED, BLUE, GREEN, PURPLE = "F0559B", "111111", "E02424", "1E6FE8", "1F8A3B", "8A2BB5"
COLUMN = 900 / 7
ROW = 690 / 5


def smooth(points, step=2.2):
    """Catmull-Rom through the points, with a point about every `step` units."""
    q = [points[0], *points, points[-1]]
    out = []
    for i in range(1, len(q) - 2):
        a, b, c, d = q[i - 1:i + 3]
        n = max(2, round(((c[0] - b[0]) ** 2 + (c[1] - b[1]) ** 2) ** 0.5 / step))
        for k in range(n):
            t = k / n
            out.append(tuple(0.5 * (2 * b[j] + (c[j] - a[j]) * t + (2 * a[j] - 5 * b[j] + 4 * c[j] - d[j]) * t * t
                                    + (3 * b[j] - a[j] - 3 * c[j] + d[j]) * t ** 3) for j in (0, 1)))
    return [*out, points[-1]]


class Page:
    def __init__(self):
        self.strokes = []

    def stroke(self, points, color=BLACK, width=3.0, marker=False):
        flat = [round(v, 1) for p in smooth(points) for v in p]
        self.strokes.append({"c": color, "w": width, "m": marker, "p": flat})

    def text(self, words, x, y, size=9, color=BLACK, width=None, right=None):
        missing = [c for c in words if c != " " and c not in G]
        assert not missing, f"no letters {missing} for {words!r}"
        lines, end = write(words, x, y, size, seed=sum(map(ord, words)))
        assert right is None or end <= right, f"{words!r} ends at {end:.0f}, past {right:.0f}"
        for line in lines:
            self.stroke(line, color, width or 2.1 + size * 0.11)
        return end

    def draw(self, lines, x=0, y=0, scale=1.0, color=BLACK, width=3.0, marker=False):
        for line in lines:
            self.stroke([(x + a * scale, y + b * scale) for a, b in zip(line[::2], line[1::2])], color, width, marker)


HEART = [[0, -8, -7, -21, -21, -23, -29, -11, -24, 5, -11, 19, 2, 31], [0, -8, 8, -22, 22, -22, 28, -9, 22, 7, 11, 20, 1, 32]]
STAR = [[-19, 22, 0, -27, 17, 23, -25, -7, 26, -9, -19, 23]]
SUN = [[14, -3, 9, -13, -3, -15, -13, -8, -14, 4, -6, 14, 6, 14, 14, 5, 13, -6], [22, -3, 33, -5], [17, -18, 25, -27], [-1, -25, -2, -36],
       [-19, -17, -27, -25], [-23, 1, -34, 2], [-17, 18, -25, 26], [1, 24, 2, 35], [18, 16, 26, 24]]
WAVES = [[0, 0, 12, -7, 24, 1, 36, -7, 48, 1, 60, -7, 72, 1, 84, -6]]
DAISY = [[5, 0, 1, -5, -5, -1, -2, 5, 4, 3, 5, -2]] + [
    [4, -5, 4, -17, 13, -18, 12, -8, 5, -4], [6, -2, 17, -6, 22, 2, 14, 6, 6, 2], [3, 5, 12, 12, 8, 20, 1, 15, 0, 6],
    [-3, 5, -10, 16, -18, 11, -13, 4, -5, 3], [-6, -1, -18, -2, -19, -11, -10, -11, -4, -4], [-2, -6, -8, -16, -1, -22, 4, -16, 1, -6],
]
TICK = [[0, 0, 4, 5, 12, -8]]
BOAT = [[0, 40, 14, 62, 110, 62, 130, 38, 60, 42, 0, 40], [62, 40, 63, -40], [66, -38, 112, 28, 68, 30], [58, -26, 22, 28, 58, 30]]
TULIP_OUTLINES = [
    [496, 438, 462, 424, 450, 386, 458, 340, 470, 312, 484, 346, 497, 300, 512, 344, 530, 310, 541, 344, 544, 388, 530, 424, 496, 438],
    [470, 314, 472, 362, 486, 402], [529, 312, 524, 364, 508, 404],
    [390, 486, 352, 490, 326, 462, 318, 424, 316, 388, 342, 408, 344, 366, 374, 396, 390, 364, 406, 404, 412, 448, 390, 486],
    [342, 410, 356, 444, 378, 466],
    [612, 506, 588, 472, 590, 430, 608, 396, 626, 422, 648, 380, 660, 420, 690, 400, 688, 440, 674, 480, 646, 504, 612, 506],
    [627, 424, 622, 458, 618, 482], [659, 422, 650, 458, 634, 488],
]
TULIP_GREENS = [
    [498, 690, 500, 600, 492, 520, 496, 438], [470, 690, 452, 610, 418, 540, 390, 486], [530, 690, 552, 612, 590, 552, 612, 506],
    [496, 610, 530, 580, 552, 530, 556, 490, 526, 520, 504, 560, 498, 608], [456, 630, 420, 622, 380, 596, 356, 566, 398, 574, 436, 596, 456, 628],
]
VASE = [
    [418, 690, 424, 742, 404, 806, 392, 876, 408, 944, 452, 972, 512, 976, 566, 968, 602, 936, 612, 872, 598, 802, 580, 742, 586, 688],
    [414, 690, 458, 702, 508, 704, 556, 700, 590, 686, 548, 676, 498, 674, 448, 678, 416, 690],
    [398, 850, 452, 868, 508, 872, 562, 866, 608, 848], [250, 978, 360, 984, 440, 980], [580, 980, 680, 986, 764, 978],
]
TULIP_FILL = [
    [470, 350, 526, 346, 464, 372, 534, 368, 464, 394, 534, 392, 478, 414, 516, 414],
    [334, 414, 352, 428, 384, 412, 336, 446, 402, 434, 346, 466, 400, 456, 368, 478, 394, 474],
    [606, 430, 640, 420, 602, 452, 676, 432, 604, 474, 672, 458, 618, 490, 660, 480],
]
VASE_FILL = [[404, 880, 440, 892, 410, 906, 600, 884, 412, 926, 602, 906, 430, 946, 596, 926, 452, 960, 572, 950]]


def cell(day):
    """Top left corner of a day of March 2027 (which starts on a Monday)."""
    row, column = divmod(day - 1, 7)
    return 50 + COLUMN * column, 300 + ROW * row


def month(t):
    page = Page()
    page.text(t["goal1"], 74, 202, 13, right=560)
    page.text(t["goal2"], 74, 234, 13, right=560)
    page.draw(HEART, 892, 202, 0.75, PINK, 3)

    def note(day, words, color=BLACK, line=0, dy=None, size=9.5):
        x, y = cell(day)
        if dy is None:  # under the printed events of the day
            printed = sum(first <= day <= last for _, first, last, _, _ in t["events"])
            dy = 47 + 13.5 * printed + 19
        page.text(words, x + 10, y + dy + 21 * line, size, color, right=x + COLUMN - 2)

    def mark(day, lines, color=BLACK, scale=0.8, dx=78, dy=80, width=3.2):
        x, y = cell(day)
        page.draw(lines, x + dx, y + dy, scale, color, width)

    note(3, t["coffee1"], BLUE); note(3, t["coffee2"], BLUE, 1)
    note(5, t["cinema"]); mark(5, HEART, PINK, 0.55, dx=64, dy=104, width=3.0)
    mark(7, SUN, BLACK, 0.8, dx=66, dy=80)
    note(9, t["yoga"], GREEN)
    note(10, t["gift1"], PURPLE); note(10, t["gift2"], PURPLE, 1)
    x, y = cell(12)
    page.stroke([(x + 10, y + 91), (x + 60, y + 89), (x + 108, y + 92)], PINK, 18, marker=True)
    note(12, t["sea"], dy=96, size=11)
    mark(13, SUN, RED, 0.6, dx=66, dy=94, width=3.0)
    mark(14, WAVES, BLUE, 1.0, dx=22, dy=88); mark(14, WAVES, BLUE, 1.0, dx=30, dy=104)
    note(16, t["yoga"], GREEN)
    note(18, t["library"])
    mark(20, DAISY, PINK, 1.15, dx=64, dy=72); note(20, t["spring"], GREEN, dy=122)
    note(23, t["yoga"], GREEN)
    note(27, t["party"], BLACK, size=10.5); mark(27, STAR, PINK, 0.7, dx=64, dy=102)
    note(30, t["yoga"], GREEN)
    note(31, t["haircut"], BLUE)

    # Under the printed to-dos (lines 1-3), by hand.
    for index, (words, done) in enumerate(t["todo"]):
        base = 1044 + 33 * (index + 4) - 9
        page.text(words, 76, base, 10.5, right=416)
        if done:
            page.draw(TICK, 54, base - 4, 1.0, PINK, 3.4)
    for index, words in enumerate(t["memo"]):
        page.text(words, 456, 1044 + 33 * (index + 3) - 9, 10.5, right=940)
    return page


def week(t):
    page = Page()

    def line(box, row):
        """Left edge and baseline of a line of a box (Monday to Sunday, then the notes)."""
        return 54 + 462 * (box // 4), 162 + 310 * (box % 4) + 33 * (row + 1) - 9

    for box, row, words, color in t["week"]:
        x, y = line(box, row)
        page.text(words, x, y, 11.5, color, right=x + 434)
    x, y = line(1, 5); page.draw(DAISY, x + 370, y - 20, 1.4, PINK, 3)
    x, y = line(2, 5); page.draw(HEART, x + 366, y - 16, 1.0, PINK, 3.2)
    x, y = line(5, 5); page.draw(BOAT, x + 270, y - 30, 1.0, BLACK, 3); page.draw(WAVES, x + 250, y + 46, 2.0, BLUE, 3)
    x, y = line(6, 5); page.draw(SUN, x + 350, y - 10, 1.2, RED, 3)
    return page


def journal(t):
    page = Page()
    for index, words in enumerate(t["journal"]):
        if words:
            page.text(words, 62, 132 + 33 * (index + 2) - 9, 12.5, right=940)
    row = len(t["journal"]) + 2
    base = 132 + 33 * row - 9
    end = page.text(t["tomorrow"], 62, base, 12.5, PINK, right=940)
    page.stroke([(62, base + 13), (150, base + 10), (240, base + 14), (end, base + 10)], PINK, 3.4)
    top = 1010
    page.draw(BOAT, 420, top - 60, 2.0, BLACK, 4)
    page.draw(SUN, 760, top - 130, 1.7, RED, 3.6)
    for x, y, s in ((170, 90, 3.0), (470, 104, 3.2), (300, 138, 3.6), (640, 150, 2.4), (120, 190, 2.8), (430, 196, 3.4)):
        page.draw(WAVES, x, top + y, s, BLUE, 3.6)
    return page


def more_journal(t):
    """The other pages of the journal (the iPhone shows them small, side by side)."""
    recipes, books, spring, crete, lines = Page(), Page(), Page(), Page(), Page()
    for page, words, step in ((recipes, t["recipes"], 50), (books, t["books"], 50), (crete, t["crete"], 66), (lines, t["lines"], 33)):
        for index, text in enumerate(words):
            if text:
                page.text(text, 66, 132 + 66 + step * index - 9, 17 if step == 50 else 22 if step == 66 else 12.5, right=940)
    recipes.draw(HEART, 800, 1120, 2.4, PINK, 7)
    books.draw(STAR, 790, 1110, 2.6, PURPLE, 7)
    spring.draw(DAISY, 330, 560, 7.5, PINK, 8); spring.draw(DAISY, 690, 800, 5, PURPLE, 7)
    spring.draw([[330, 700, 350, 860, 340, 1040, 360, 1240], [690, 890, 670, 1010, 680, 1130, 660, 1240], [344, 1000, 420, 940, 470, 960, 400, 1030, 342, 1050]], color=GREEN, width=8)
    crete.draw(SUN, 720, 700, 3.4, RED, 7)
    for x, y, scale in ((90, 960, 4.4), (500, 980, 4.4), (180, 1070, 4.8), (90, 1180, 4.2), (520, 1180, 4.4)):
        crete.draw(WAVES, x, y, scale, BLUE, 7)
    lines.draw(BOAT, 560, 900, 2.2, BLACK, 5)
    return [recipes, books, spring, crete, lines]


def sketch():
    page = Page()
    page.draw(TULIP_FILL, color=PINK, width=26, marker=True)
    page.draw(VASE_FILL, color=BLUE, width=26, marker=True)
    page.draw(TULIP_GREENS, color=GREEN, width=5)
    page.draw(TULIP_OUTLINES, color=PINK, width=5)
    page.draw(VASE, color=BLACK, width=5)
    return page


def to_buy(t):
    page = Page()
    for line, words, done in t["buy"]:
        column, row = divmod(line - 1, 36)
        x, base = 50 + 470 * column, 150 + 33 * (row + 1) - 9
        page.text(words, x + 26, base, 11.5, right=x + 430)
        if done:
            page.draw(TICK, x + 4, base - 4, 1.0, PINK, 3.4)
    return page


TEXTS = {
    "el": {
        "goal1": "να ζωγραφίζω λίγο κάθε μέρα", "goal2": "20 σελίδες πριν τον ύπνο",
        "coffee1": "καφές με", "coffee2": "τη Μαρία", "cinema": "σινεμά!", "yoga": "γιόγκα", "gift1": "δώρο για", "gift2": "τη Σοφία",
        "sea": "θάλασσα!", "library": "βιβλιοθήκη", "spring": "άνοιξη!", "party": "πάρτι!", "haircut": "κούρεμα",
        "todo": [("ποτίζω τις γλάστρες", True), ("εισιτήρια για Κρήτη", True), ("κορνίζα για το σκίτσο", False), ("τηλέφωνο στη γιαγιά", False)],
        "memo": ["Για τη βαλίτσα:", "καπέλο, βιβλίο, αντηλιακό,", "πινέλα και το μικρό μπλοκ", "", "Να δοκιμάσω: ψωμί με προζύμι"],
        "week": [
            (0, 1, "λουλούδια για το γραφείο", BLACK), (0, 2, "ψώνια: δες τη λίστα", BLACK),
            (1, 1, "πλυντήριο, σίδερο", BLACK), (1, 3, "νέες γλάστρες στο μπαλκόνι", GREEN),
            (2, 2, "δώρο για τη Σοφία, κάτι μικρό", PURPLE), (2, 4, "βράδυ: σούπα και ταινία", BLACK),
            (3, 1, "βαλίτσα!", PINK), (3, 2, "διαβατήριο, φορτιστής, πινέλα", BLACK), (3, 4, "ύπνος νωρίς", BLACK),
            (4, 2, "πλοίο στις 9 το βράδυ", BLACK), (5, 2, "κολύμπι, όσο κρύο κι αν είναι", BLUE),
            (6, 2, "βόλτα στο παλιό λιμάνι", BLACK), (6, 3, "καρτ ποστάλ για τη γιαγιά", BLACK),
            (7, 0, "Ιδέες για δείπνο:", BLACK), (7, 1, "φακές, πίτα με σπανάκι,", BLACK), (7, 2, "μακαρόνια με λεμόνι", BLACK),
        ],
        "journal": [
            "Ξύπνησα νωρίς και είχε ήλιο.", "Περπάτησα ως τη θάλασσα με τη Μαρία,", "ήπιαμε καφέ και μιλούσαμε ώρες.", "",
            "Τρία πράγματα που μου άρεσαν:", "- το φως πάνω στο νερό", "- η μυρωδιά από τον φούρνο", "- που δεν κοίταξα καθόλου το ρολόι", "",
            "Ζωγράφισα μια βάρκα. Δεν είναι τέλεια,", "αλλά είναι δική μου.", "",
        ],
        "tomorrow": "Αύριο: βαλίτσα για Κρήτη!",
        "buy": [(5, "ντομάτες", False), (6, "φέτα", True), (7, "ελιές", False), (8, "λεμόνια", True), (9, "σπανάκι", False),
                (10, "μέλι θυμαρίσιο", False), (11, "ψωμί με προζύμι", True),
                (39, "κερί για το σαλόνι", False), (40, "χώμα για τις γλάστρες", False), (41, "κορνίζα 30 x 40", False), (42, "τετράδιο με τελείες", True)],
        "events": [
            ["Οδοντίατρος", 8, 8, "9:30", 45], ["Παρουσίαση", 4, 4, "12:00", 60], ["Ταξίδι στην Κρήτη", 12, 15, None, 0],
            ["Συνάντηση", 10, 10, "11:00", 60], ["Φαγητό με την Ελένη", 10, 10, "14:30", 90], ["Συναυλία", 19, 19, "21:00", 120],
            ["Εθνική εορτή", 25, 25, None, 0], ["Κτηνίατρος", 24, 24, "18:00", 30], ["Πιάνο", 2, 2, "17:30", 60], ["Πιάνο", 9, 9, "17:30", 60],
            ["Πιάνο", 16, 16, "17:30", 60], ["Πιάνο", 23, 23, "17:30", 60],
        ],
        "todos": [["Τηλέφωνο στην τράπεζα", True, 1], ["Ραντεβού για λάδια", False, 2], ["Ευχαριστήριο στη Σοφία", False, 3]],
        "toBuy": [["Γάλα", False, 1], ["Καφές", True, 2], ["Μπαταρίες", False, 3], ["Χαρτί κουζίνας", False, 4], ["Δώρο για τη Σοφία", False, 37], ["Κάρτα γενεθλίων", True, 38]],
        "recipes": ["Πίτα με σπανάκι", "", "- σπανάκι, 1 κιλό", "- φέτα, 300 γρ", "- 4 κρεμμυδάκια", "- άνηθος, πολύς", "- φύλλο χωριάτικο", "", "50 λεπτά στους 180"],
        "books": ["Να διαβάσω", "", "- ποίηση, το λεπτό βιβλίο", "- το δώρο της Ελένης", "- κάτι για κήπους", "- ένα αστυνομικό"],
        "crete": ["Κρήτη!", "", "παλιό λιμάνι,", "φαράγγι αν έχει ήλιο,", "ψαράκι, ύπνος, θάλασσα"],
        "lines": ["Έβρεχε όλη μέρα.", "Έφτιαξα σούπα και έκανα τάξη", "στα πινέλα μου.", "", "Το βράδυ είδαμε ταινία με την Ελένη."],
        "birthdays": [["Σοφία", 21], ["Ελένη", 29]],
        "journalPages": [["", 10, "lined"], ["Συνταγές", None, "grid"], ["Βιβλία", None, "dotted"], ["", 7, "blank"], ["Κρήτη", None, "blank"], ["", 2, "lined"]],
    },
    "en": {
        "goal1": "draw a little every day", "goal2": "20 pages before bed",
        "coffee1": "coffee", "coffee2": "with Maria", "cinema": "cinema!", "yoga": "yoga", "gift1": "a gift", "gift2": "for Sophie",
        "sea": "the sea!", "library": "library", "spring": "spring!", "party": "party!", "haircut": "haircut",
        "todo": [("water the plants", True), ("tickets to Crete", True), ("frame for the sketch", False), ("call grandma", False)],
        "memo": ["For the suitcase:", "hat, a good book, sunscreen,", "brushes and the small sketchbook", "", "To try: sourdough bread"],
        "week": [
            (0, 1, "flowers for the office", BLACK), (0, 2, "groceries, see the list", BLACK),
            (1, 1, "laundry, ironing", BLACK), (1, 3, "new pots on the balcony", GREEN),
            (2, 2, "a gift for Sophie, something small", PURPLE), (2, 4, "evening: soup and a film", BLACK),
            (3, 1, "pack!", PINK), (3, 2, "passport, charger, brushes", BLACK), (3, 4, "early to bed", BLACK),
            (4, 2, "boat at 9 in the evening", BLACK), (5, 2, "swim, however cold it is", BLUE),
            (6, 2, "walk to the old harbour", BLACK), (6, 3, "a postcard for grandma", BLACK),
            (7, 0, "Ideas for dinner:", BLACK), (7, 1, "lentils, spinach pie,", BLACK), (7, 2, "pasta with lemon", BLACK),
        ],
        "journal": [
            "I woke up early and it was sunny.", "Walked to the sea with Maria,", "we had coffee and talked for hours.", "",
            "Three things I loved today:", "- the light on the water", "- the smell from the bakery", "- not looking at the clock once", "",
            "I drew a boat. It is not perfect,", "but it is mine.", "",
        ],
        "tomorrow": "Tomorrow: pack for Crete!",
        "buy": [(5, "tomatoes", False), (6, "feta", True), (7, "olives", False), (8, "lemons", True), (9, "spinach", False),
                (10, "thyme honey", False), (11, "sourdough bread", True),
                (39, "candle, living room", False), (40, "soil for the pots", False), (41, "frame 30 x 40", False), (42, "dotted notebook", True)],
        "events": [
            ["Dentist", 8, 8, "9:30", 45], ["Presentation", 4, 4, "12:00", 60], ["Trip to Crete", 12, 15, None, 0],
            ["Meeting", 10, 10, "11:00", 60], ["Lunch with Eleni", 10, 10, "14:30", 90], ["Concert", 19, 19, "21:00", 120],
            ["Independence Day", 25, 25, None, 0], ["Vet", 24, 24, "18:00", 30], ["Piano", 2, 2, "17:30", 60], ["Piano", 9, 9, "17:30", 60],
            ["Piano", 16, 16, "17:30", 60], ["Piano", 23, 23, "17:30", 60],
        ],
        "todos": [["Call the bank", True, 1], ["Car service", False, 2], ["Thank-you note to Sophie", False, 3]],
        "toBuy": [["Milk", False, 1], ["Coffee", True, 2], ["Batteries", False, 3], ["Kitchen paper", False, 4], ["A gift for Sophie", False, 37], ["Birthday card", True, 38]],
        "recipes": ["Spinach pie", "", "- spinach, 1 kilo", "- feta, 300 g", "- 4 spring onions", "- dill, a lot", "- village filo", "", "50 minutes at 180"],
        "books": ["To read", "", "- poetry, the thin book", "- the one from Eleni", "- something on gardens", "- a good mystery"],
        "crete": ["Crete!", "", "old harbour,", "the gorge if it is sunny,", "fish, sleep, sea"],
        "lines": ["It rained all day.", "I made soup and tidied", "my brushes.", "", "In the evening, a film with Eleni."],
        "birthdays": [["Sophie", 21], ["Eleni", 29]],
        "journalPages": [["", 10, "lined"], ["Recipes", None, "grid"], ["Books", None, "dotted"], ["", 7, "blank"], ["Crete", None, "blank"], ["", 2, "lined"]],
    },
}


def story(language):
    t = TEXTS[language]
    pages = {"month": month(t), "week": week(t), "journal": journal(t), "sketch": sketch(), "tobuy": to_buy(t)}
    pages |= {f"journal{index + 2}": page for index, page in enumerate(more_journal(t))}
    return {
        "events": [{"title": a, "first": b, "last": c, "time": d, "minutes": e} for a, b, c, d, e in t["events"]],
        "todos": [{"text": a, "done": b, "line": c} for a, b, c in t["todos"]],
        "toBuy": [{"text": a, "done": b, "line": c} for a, b, c in t["toBuy"]],
        "birthdays": [{"name": a, "day": b} for a, b in t["birthdays"]],
        "journal": [{"title": a, "day": b, "paper": c} for a, b, c in t["journalPages"]],
        "ink": {name: page.strokes for name, page in pages.items()},
    }


def preview(data, name, path):
    from PIL import Image, ImageDraw
    image = Image.new("RGB", (1000, 1400), "white")
    pen = ImageDraw.Draw(image)
    grey = (215, 215, 215)
    if name == "month":
        for i in range(8): pen.line([(50 + COLUMN * i, 300), (50 + COLUMN * i, 990)], fill=grey)
        for i in range(6): pen.line([(50, 300 + ROW * i), (950, 300 + ROW * i)], fill=grey)
        for d in range(1, 32): pen.text((cell(d)[0] + 15, cell(d)[1] + 14), str(d), fill="black")
        for i in range(10): pen.line([(50, 1044 + 33 * i), (950, 1044 + 33 * i)], fill=grey)
        pen.rectangle([50, 162, 950, 246], outline=grey)
    if name == "week":
        for b in range(8):
            for i in range(9): pen.line([(50 + 462 * (b // 4), 162 + 310 * (b % 4) + 33 * i), (488 + 462 * (b // 4), 162 + 310 * (b % 4) + 33 * i)], fill=grey)
    if name.startswith(("journal", "tobuy")):
        for i in range(37): pen.line([(50, (132 if name != "tobuy" else 150) + 33 * i), (950, (132 if name != "tobuy" else 150) + 33 * i)], fill=grey)
    layer = image.load() and image
    for s in data["ink"][name]:
        rgb = tuple(int(s["c"][i:i + 2], 16) for i in (0, 2, 4))
        if s["m"]: rgb = tuple(int(255 - (255 - v) * 0.3) for v in rgb)
        pts = list(zip(s["p"][::2], s["p"][1::2])); r = s["w"] / 2
        pen.line(pts, fill=rgb, width=max(1, round(s["w"])))
        for x, y in pts: pen.ellipse([x - r, y - r, x + r, y + r], fill=rgb)
    layer.save(path)


if __name__ == "__main__":
    folder = Path(__file__).resolve().parents[2] / "UITests/Story"
    folder.mkdir(exist_ok=True)
    for language in TEXTS:
        data = story(language)
        file = folder / f"story-{language}.json"
        file.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
        print(file.name, file.stat().st_size // 1024, "KB")
        if len(sys.argv) > 1:
            for name in data["ink"]:
                preview(data, name, Path(sys.argv[1]) / f"story-{language}-{name}.png")
