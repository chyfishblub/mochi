"""Draws the target look for the productivity plan (plans/productivity-assistant.md).
Run from the project folder: python design/plan/mockup.py      (needs Pillow, macOS fonts)
A picture to build towards, not app code. All sizes are in points, drawn at 2x."""
import os
from PIL import Image, ImageDraw, ImageFont
HERE = os.path.dirname(os.path.abspath(__file__)); RES = os.path.join(HERE, "..", "..", "Resources")
Z = 2
INK, PLUM, SOFT, CREAM, LILAC, PALE = "#1C1726", "#453059", "#6E5982", "#FFFAED", "#D9A6EA", "#EDD9F7"
GRASS, GRASSD, DIRT, SUN = "#8CC077", "#588B4B", "#33303B", "#FFD45E"
def font(size, weight=500):
    f = ImageFont.truetype("/System/Library/Fonts/SFNSRounded.ttf", int(size * Z))
    try:
        axes = f.get_variation_axes(); f.set_variation_by_axes([weight if b"eight" in a["name"] else a["default"] for a in axes])
    except OSError: pass
    return f
img = Image.new("RGB", (1010 * Z, 945 * Z), "#8CADCC"); d = ImageDraw.Draw(img)
def rect(x, y, w, h, c): d.rectangle([x * Z, y * Z, (x + w) * Z - 1, (y + h) * Z - 1], fill=c)
def text(x, y, s, size=13, w=500, c=PLUM, anchor="lm"): d.text((x * Z, y * Z), s, font=font(size, w), fill=c, anchor=anchor)
def width(s, size, w): return d.textlength(s, font=font(size, w)) / Z
def pix(x, y, w, h, c, u=2, steps=(3, 1, 1), top=True):
    for i, s in enumerate(steps):
        rect(x + s * u if top else x, y + i * u, w - (2 * s * u if top else 0), u, c); rect(x + s * u, y + h - (i + 1) * u, w - 2 * s * u, u, c)
    n = len(steps) * u; rect(x, y + n, w, h - 2 * n, c)
def sprite(name, col, row, size, x, y, scale):
    im = Image.open(f"{RES}/{name}.png").crop((col * size, row * size, (col + 1) * size, (row + 1) * size))
    im = im.resize((int(size * scale * Z),) * 2, 0); img.paste(im, (int(x * Z), int(y * Z)), im)
def island(x, y, w, h): pix(x, y, w, h, "#000000", 3, (5, 3, 2, 1, 1), top=False)
def garden(x, y, w, h):
    m = Image.open(f"{RES}/meadow.png"); m = m.resize((m.width * 3 * Z, m.height * 3 * Z), 0)
    left = (m.width - w * Z) // 2; img.paste(m.crop((left, m.height - h * Z, left + w * Z, m.height)).convert("RGB"), (x * Z, y * Z))
    for i, s in enumerate((3, 1, 1)):
        for yy in (y + i * 3, y + h - (i + 1) * 3): rect(x, yy, s * 3, 3, "#000000"); rect(x + w - s * 3, yy, s * 3, 3, "#000000")
def box(x, y, w, h):
    pix(x, y, w, h, INK); pix(x + 2, y + 2, w - 4, h - 4, PALE); pix(x + 2, y + 2, w - 4, h - 8, CREAM)
def tail(x, y):
    for r, i in enumerate((6, 4, 2, 0, 2, 4, 6)):
        rect(x + i, y + r * 2, 10 - i, 2, INK)
        if 0 < r < 6: rect(x + i + 2, y + r * 2, 10 - i, 2, CREAM)
def button(x, y, s, main=False):
    w = width(s, 12, 700) + 20; pix(x, y, w, 24, INK, 2, (1,)); pix(x + 2, y + 2, w - 4, 20, LILAC if main else "#FFFFFF", 2, (1,))
    text(x + w / 2, y + 11.5, s, 12, 700, PLUM, "mm"); return w + 6
def flower(x, y, on, u=1.5):
    p, m = (LILAC, SUN) if on else ("#5A5566", "#5A5566")
    for a, b in ((1, 0), (0, 1), (2, 1), (1, 2)): rect(x + a * u, y + b * u, u, u, p)
    rect(x + u, y + u, u, u, m)
def growbar(x, y, w, h, frac, marks, ground=DIRT):
    rect(x, y, w, h, ground); f = round(w * frac / 2) * 2
    rect(x, y, f, h, GRASS); rect(x, y + h - 2, f, 2, GRASSD)
    for i in range(3, int(f) - 2, 8): rect(x + i, y - 2, 2, 2, GRASS)
    for k in marks:
        cx = x + w * k; flower(cx - 3.4, y - 5.5, k <= frac, 2.2)
def check(x, y, done=False):
    pix(x, y, 16, 16, INK, 2, (1,)); pix(x + 2, y + 2, 12, 12, LILAC if done else "#FFFFFF", 2, (1,))
def label(x, y, s): text(x, y, s, 14, 700, "#FFFFFF")

# 1. closed, focusing
label(20, 24, "1. Closed, while focusing")
pix(20, 40, 297, 42, "#000000", 2, (3, 1, 1), top=False)
text(47, 57, "2:41", 13, 800, CREAM, "mm"); sprite("peek", 0, 0, 24, 272, 37.5, 1.5)
growbar(30, 74, 277, 5, .33, (.25, .5, .75))
text(20, 98, "Grass grows across the bottom. A flower blooms at each check-in.", 12, 600, "#FFFFFF")

def head(x, y, l, r): text(x + 18, y + 16, l, 12, 700, CREAM); text(x + 442, y + 16, r, 12, 700, LILAC, "rm")
def scene(x, y, pose, title, sub, buttons, frac=None, frame=0):
    garden(x + 6, y + 32, 448, 126)
    sprite("mochi", frame, pose, 40, x + 8, y + 33, 3)
    box(x + 132, y + 44, 308, 88 if buttons else 58); tail(x + 124, y + 70)
    text(x + 148, y + 62, title, 14, 700); text(x + 148, y + 81, sub, 11.5, 500, SOFT)
    bx = x + 146
    for i, b in enumerate(buttons): bx += button(bx, y + 97, b, i == 0)
    if frac is not None: growbar(x + 15, y + 149, 430, 6, frac, (.25, .5, .75), "#4B6B40")

# 2. hover home
X, Y = 20, 140; label(X, Y - 16, "2. Hover: one bubble, one notepad")
island(X, Y, 460, 478); head(X, Y, "Landing page", "2:41 left")
scene(X, Y, 0, "1 h 19 min in. Going well!", "Next check-in in 41 min", ["Pause", "+15 min", "Finish"], .33)
box(X + 6, Y + 164, 448, 308); yy = Y + 184
def section(t, r): text(X + 20, yy, t, 13, 700); text(X + 440, yy, r, 11.5, 500, SOFT, "rm")
section("Needs you", "2"); yy += 26
for src, kind, t, s in ((0, 0, "Claude has a question", "Brand book"), (1, 3, "Gmail", "2 new")):
    sprite("flowers", kind, src, 17, X + 18, yy - 9, 1); text(X + 44, yy, t); text(X + 440, yy, s, 11.5, 500, SOFT, "rm"); yy += 27
yy += 2; rect(X + 20, yy - 9, 420, 2, PALE); yy += 9
section("Today", "0 of 3 done"); yy += 26
for t, s in (("Client call", "3:00 pm"), ("Workshop prep", "5:30 pm")):
    pix(X + 18, yy - 8, 16, 16, INK, 2, (1,)); pix(X + 20, yy - 6, 12, 12, "#8FC1F5", 2, (1,)); rect(X + 22, yy - 2, 8, 6, "#FFFFFF")
    text(X + 44, yy, t); text(X + 440, yy, s, 11.5, 600, SOFT, "rm"); yy += 27
for t, s, on in (("Landing page", "focusing now", 1), ("Reply to the workshop group", "30 min", 0), ("Send the brand book to print", "2 days", 0)):
    if on: rect(X + 8, yy - 13, 444, 26, PALE)
    check(X + 18, yy - 8); text(X + 44, yy, t, 13, 700 if on else 500); text(X + 440, yy, s, 11.5, 500, SOFT, "rm"); yy += 27
text(X + 26, yy, "+", 16, 800, SOFT, "mm"); text(X + 44, yy, "Add a task", 13, 500, SOFT)

# 3. check-in, 4. event
X, Y = 530, 40; label(X, Y - 16, "3. Pops out: a check-in")
island(X, Y, 460, 164); head(X, Y, "Landing page", "3:00 left")
scene(X, Y, 3, "1 hour in!", "Still on Landing page?", ["Still on it", "I drifted"], .25)
X, Y = 530, 250; label(X, Y - 16, "4. Pops out: something's coming up")
island(X, Y, 460, 164); head(X, Y, "Landing page", "2:10 left")
scene(X, Y, 6, "Client call in 10 min", "3:00 pm · Google Meet", ["Join", "Pause focus"], .46)

# 5. start a focus
X, Y = 530, 460; label(X, Y - 16, "5. Click a task's play button to focus")
island(X, Y, 460, 372); head(X, Y, "New focus", "2 waiting")
scene(X, Y, 0, "Let's focus!", "I'll keep the rest quiet.", [])
box(X + 6, Y + 164, 448, 202)
def chips(y, name, opts, on):
    text(X + 22, y, name, 12, 700); bx = X + 104
    for i, o in enumerate(opts): bx += button(bx, y - 12, o, i == on)
text(X + 22, Y + 190, "Task", 12, 700); text(X + 104, Y + 190, "Landing page", 14, 700)
chips(Y + 226, "How long", ("25 min", "1 h", "2 h", "4 h", "Other"), 3)
chips(Y + 262, "Check in", ("Off", "30 min", "1 h", "Halfway"), 2)
text(X + 104, Y + 292, "Client call is at 3:00 pm. I'll pause for it.", 11.5, 600, "#B4573A")
button(X + 104, Y + 312, "Start", True)

# 6. plan my day
X, Y = 20, 690; label(X, Y - 16, "6. Plan my day: tasks fitted around your calendar")
island(X, Y, 460, 236); head(X, Y, "Wednesday", "2 events"); box(X + 6, Y + 32, 448, 198); yy = Y + 54
for a, t, kind in (("9:30", "Landing page", 1), ("1:30", "Reply to the workshop group", 1), ("3:00", "Client call", 0), ("4:00", "Landing page, part 2", 1), ("5:30", "Workshop prep", 0)):
    text(X + 62, yy, a, 12, 600, SOFT, "rm"); pix(X + 74, yy - 11, 366, 23, PALE if kind else "#CFE3FB", 2, (1,)); text(X + 84, yy, t, 13, 600 if kind else 500); yy += 27
bx = X + 74
for i, b in enumerate(("Looks good", "Not today")): bx += button(bx, yy - 6, b, i == 0)
img.save(os.path.join(HERE, "target-look.png"))
