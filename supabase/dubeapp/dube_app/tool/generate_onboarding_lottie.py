"""Generates the four small, self-contained Lottie animations used by onboarding.

Every scene is built from shape layers only (no embedded images or fonts), so
each asset stays a few kilobytes and renders cheaply on low-end devices. The
illustrations show a friendly shopkeeper in a shop with money, matching the
Dube story: welcome, give credit, record payments, dashboard.

Run from anywhere:  python tool/generate_onboarding_lottie.py
"""
from __future__ import annotations

import json
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "assets" / "animations"
OUT.mkdir(parents=True, exist_ok=True)

W = H = 300
FR = 30
END = 120  # 4 second composition


def S(v):
    return {"a": 0, "k": v}


def K(frames):
    return {"a": 1, "k": frames}


def kf(t, s, ease_in=(0.36, 0.0), ease_out=(0.64, 1.0)):
    return {
        "i": {"x": ease_in[0], "y": ease_in[1]},
        "o": {"x": ease_out[0], "y": ease_out[1]},
        "t": t,
        "s": s,
    }


def last(t, s):
    return {"t": t, "s": s}


def rgba(hex_color):
    h = hex_color.lstrip("#")
    return [round(int(h[i:i + 2], 16) / 255, 4) for i in (0, 2, 4)] + [1]


def fill(hex_color, opacity=100):
    return {"ty": "fl", "c": S(rgba(hex_color)), "o": S(opacity), "r": 1, "nm": "Fill"}


def stroke(hex_color, width, opacity=100):
    return {
        "ty": "st", "c": S(rgba(hex_color)), "o": S(opacity), "w": S(width),
        "lc": 2, "lj": 2, "nm": "Stroke",
    }


def prop(value):
    return value if isinstance(value, dict) and "a" in value and "k" in value else S(value)


def ellipse(size, pos=(0, 0)):
    return {"ty": "el", "d": 1, "p": prop(pos), "s": prop(size), "nm": "Ellipse"}


def rect(size, radius=6, pos=(0, 0)):
    return {
        "ty": "rc", "d": 1, "p": prop(pos), "s": prop(size),
        "r": prop(radius), "nm": "Rect",
    }


def path(points, closed=False):
    return {
        "ty": "sh",
        "ks": S({
            "i": [[0, 0] for _ in points],
            "o": [[0, 0] for _ in points],
            "v": [list(p) for p in points],
            "c": closed,
        }),
        "nm": "Path",
    }


def trim(start=0, end=100):
    return {"ty": "tm", "s": S(start), "e": S(end), "o": S(0), "m": 1, "nm": "Trim"}


def group(name, items, pos=(0, 0), scale=None, opacity=None, rotation=None,
          anchor=(0, 0)):
    tr = {
        "ty": "tr", "p": S(list(pos)), "a": S(list(anchor)),
        "s": scale or S([100, 100]), "r": rotation or S(0),
        "o": opacity or S(100), "sk": S(0), "sa": S(0), "nm": "Transform",
    }
    return {"ty": "gr", "it": items + [tr], "nm": name}


def layer(ind, name, shapes, pos=(150, 150), scale=None, opacity=None,
          rotation=None, anchor=(0, 0, 0), ip=0, op=END):
    return {
        "ddd": 0, "ind": ind, "ty": 4, "nm": name, "sr": 1,
        "ks": {
            "o": opacity or S(100),
            "r": rotation or S(0),
            "p": pos if isinstance(pos, dict) else S([pos[0], pos[1], 0]),
            "a": S(list(anchor)),
            "s": scale if isinstance(scale, dict) else S(scale or [100, 100, 100]),
        },
        "ao": 0, "shapes": shapes, "ip": ip, "op": op, "st": 0, "bm": 0,
    }


def comp(name, layers, op=END):
    return {
        "v": "5.9.0", "fr": FR, "ip": 0, "op": op, "w": W, "h": H,
        "nm": name, "ddd": 0, "assets": [], "layers": layers, "markers": [],
    }


def write(name, data):
    path = OUT / name
    path.write_text(json.dumps(data, separators=(",", ":")), encoding="utf-8")
    print(f"{name}: {path.stat().st_size} bytes")


# Palette
BLUE = "#004FF2"
BLUE_BRIGHT = "#256AFF"
NAVY = "#00316E"
NAVY_MID = "#004390"
GREEN = "#039B52"
GOLD = "#F5B942"
GOLD_DARK = "#D9962B"
BLUE_TINT = "#E7EFFF"
GREEN_TINT = "#E4F6EC"
WHITE = "#FFFFFF"
SOFT = "#D8E6FA"
SKIN = "#F2C6A0"
SKIN_SHADE = "#E0AC85"
HAIR = "#3A2A22"
SHIRT = "#0B3A7A"
APRON = "#1E5FD8"
COUNTER = "#0A2E66"


# ---------------------------------------------------------------------------
# Shared building blocks: a friendly shopkeeper, a shop counter, shelves,
# coins and banknotes. Everything is drawn with basic shapes so it stays tiny.
# ---------------------------------------------------------------------------
def shopkeeper_shapes():
    """A simple flat character: head, apron, arms resting on the counter."""
    return [
        group("Torso", [rect([92, 78], 24, (0, 16)), fill(SHIRT)]),
        group("Apron", [rect([56, 66], 14, (0, 22)), fill(APRON)]),
        group("Apron pocket", [rect([30, 20], 5, (0, 30)), fill(WHITE, 30)]),
        group("Neck", [rect([18, 16], 7, (0, -24)), fill(SKIN_SHADE)]),
        group("Head", [ellipse([54, 54], (0, -54)), fill(SKIN)]),
        group("Hair", [ellipse([58, 32], (0, -72)), fill(HAIR)]),
        group("Eye left", [ellipse([5, 6], (-11, -52)), fill(HAIR)]),
        group("Eye right", [ellipse([5, 6], (11, -52)), fill(HAIR)]),
        group("Smile", [rect([16, 3], 2, (0, -36)), fill("#C4705A")]),
        group("Arm left", [rect([20, 52], 10, (-54, 6)), fill(SHIRT)],
              rotation=S(18)),
        group("Arm right", [rect([20, 52], 10, (54, 6)), fill(SHIRT)],
              rotation=S(-18)),
        group("Hand left", [ellipse([20, 20], (-68, 30)), fill(SKIN)]),
        group("Hand right", [ellipse([20, 20], (68, 30)), fill(SKIN)]),
    ]


def counter_shapes():
    return [
        group("Counter front", [rect([280, 62], 14, (0, 12)), fill(COUNTER)]),
        group("Counter top", [rect([292, 14], 7, (0, -18)), fill(NAVY_MID)]),
        group("Counter shine", [rect([120, 4], 2, (-40, -18)), fill(WHITE, 30)]),
    ]


def shelf_shapes():
    return [
        group("Shelf top", [rect([210, 7], 3, (0, -26)), fill(BLUE_TINT)]),
        group("Shelf bottom", [rect([210, 7], 3, (0, 26)), fill(BLUE_TINT)]),
        group("Jar 1", [rect([22, 30], 6, (-72, -40)), fill(GREEN)]),
        group("Jar 2", [rect([26, 26], 6, (-30, -42)), fill(GOLD)]),
        group("Jar 3", [rect([20, 32], 6, (18, -39)), fill(BLUE)]),
        group("Jar 4", [rect([24, 24], 6, (66, -43)), fill(GREEN)]),
        group("Box 1", [rect([30, 22], 5, (-56, 14)), fill(SOFT)]),
        group("Box 2", [rect([26, 20], 5, (4, 15)), fill(GREEN_TINT)]),
        group("Box 3", [rect([30, 22], 5, (62, 14)), fill(BLUE_TINT)]),
    ]


def coin_shapes(diameter):
    return [
        group("Coin", [ellipse([diameter, diameter]), fill(GOLD),
                       stroke(GOLD_DARK, 2.5)]),
        group("Coin inner", [ellipse([diameter * 0.56, diameter * 0.56]),
                             stroke(GOLD_DARK, 2, 70)]),
        group("Coin mark", [rect([diameter * 0.28, 4], 2), fill(GOLD_DARK, 85)]),
    ]


def note_shapes(width=50):
    h = width * 0.56
    return [
        group("Note", [rect([width, h], 5), fill("#57B58B"),
                       stroke("#2E8A63", 1.5)]),
        group("Note seal", [ellipse([h * 0.5, h * 0.5], (0, 0)),
                            stroke("#2E8A63", 1.5, 75)]),
        group("Note line", [rect([width * 0.34, 3], 2, (0, -h * 0.25)),
                            fill("#2E8A63", 65)]),
    ]


def float_pos(x, y, dx, dy, phase=0):
    return K([
        kf(0, [x, y, 0]),
        kf(60, [x + dx, y + dy, 0]),
        kf(120, [x, y, 0]),
    ])


def pop_scale(start, end, overshoot=112):
    return K([
        kf(0, [0, 0, 100]), kf(start, [0, 0, 100]),
        kf(end, [overshoot, overshoot, 100]),
        last(min(end + 12, END), [100, 100, 100]),
    ])


def fade_in(start, end):
    return K([kf(0, 0), kf(start, 0), kf(end, 100), last(END, 100)])


# ---------------------------------------------------------------------------
# Slide 1 - Welcome: a shopkeeper in the shop, money floating in.
# ---------------------------------------------------------------------------
def welcome():
    layers = []

    # Floating money (front).
    layers.append(layer(1, "Floating note", note_shapes(52),
                        pos=float_pos(232, 96, -10, -14),
                        rotation=K([kf(0, -10), kf(60, 8), kf(120, -10)])))
    for ind, (x, y, size, dx) in enumerate(
            [(62, 138, 40, 8), (244, 176, 34, -8), (92, 214, 44, 10)], start=2):
        layers.append(layer(ind, f"Coin {ind}", coin_shapes(size),
                            pos=float_pos(x, y, dx, -16),
                            rotation=K([kf(0, -14), kf(60, 14), kf(120, -14)])))

    # Counter in front of the person.
    layers.append(layer(6, "Counter", counter_shapes(), pos=(150, 246)))

    # Shopkeeper gently bobbing.
    layers.append(layer(7, "Shopkeeper", shopkeeper_shapes(),
                        pos=float_pos(150, 156, 0, -6)))

    # Shelves behind the person.
    layers.append(layer(8, "Shelves", shelf_shapes(), pos=(150, 148),
                        opacity=K([kf(0, 70), kf(60, 100), kf(120, 70)])))

    # Soft background glow.
    layers.append(layer(9, "Glow", [
        group("Glow", [ellipse([240, 240]), fill(BLUE_TINT, 60)]),
    ], pos=(150, 150)))

    return comp("welcome", layers)


# ---------------------------------------------------------------------------
# Slide 2 - Give credit: shopkeeper hands over a credit slip with items.
# ---------------------------------------------------------------------------
def give_credit():
    layers = []

    # Green + badge pops in front.
    layers.append(layer(1, "Add badge", [
        group("Badge", [ellipse([40, 40]), fill(GREEN)]),
        group("Plus horizontal", [rect([18, 5], 2), fill(WHITE)]),
        group("Plus vertical", [rect([5, 18], 2), fill(WHITE)]),
    ], pos=(244, 84), scale=pop_scale(16, 30)))

    # The credit slip is intentionally NOT drawn here. It is drawn in Flutter
    # together with the figures written on it, inside one translating widget,
    # so the card and its numbers can never drift apart mid-animation.

    # A banknote moving from the shopkeeper toward the slip.
    layers.append(layer(3, "Banknote", note_shapes(46),
                        pos=K([kf(0, [72, 130, 0]), kf(30, [96, 118, 0]),
                               last(END, [96, 118, 0])]),
                        rotation=K([kf(0, -12), kf(30, 6), last(END, 6)])))

    # Counter and shopkeeper behind the slip.
    layers.append(layer(5, "Counter", counter_shapes(), pos=(150, 252)))
    layers.append(layer(6, "Shopkeeper", shopkeeper_shapes(),
                        pos=float_pos(150, 160, 0, -5)))
    layers.append(layer(7, "Shelves", shelf_shapes(), pos=(150, 150),
                        opacity=S(70)))
    layers.append(layer(8, "Glow", [
        group("Glow", [ellipse([240, 240]), fill(BLUE_TINT, 60)]),
    ], pos=(150, 150)))

    return comp("give_credit", layers)


# ---------------------------------------------------------------------------
# Slide 3 - Record payment: a coin drops into the shopkeeper's hand, the
# balance shrinks and a green check appears.
# ---------------------------------------------------------------------------
def record_payment():
    layers = []

    # Checkmark draws itself in the bottom-right corner of the scene.
    check_trim = {"ty": "tm", "s": S(0), "e": K([kf(0, 0), kf(22, 0),
                                                kf(50, 100), last(END, 100)]),
                  "o": S(0), "m": 1, "nm": "Trim"}
    layers.append(layer(1, "Check", [
        group("Check", [path([(-20, 2), (-6, 15), (22, -16)]),
                        check_trim, stroke(WHITE, 8)]),
    ], pos=(244, 248)))

    # Green success circle pops in behind the check, tucked into the corner.
    layers.append(layer(2, "Success circle", [
        group("Circle", [ellipse([84, 84]), fill(GREEN)]),
        group("Ring", [ellipse([68, 68]), stroke(WHITE, 2, 35)]),
    ], pos=(244, 248), scale=pop_scale(12, 24)))

    # Coin drops in and fades.
    layers.append(layer(3, "Dropping coin", coin_shapes(42),
                        pos=K([kf(0, [150, 16, 0]), kf(22, [150, 100, 0]),
                               last(32, [150, 100, 0])]),
                        opacity=K([kf(0, 0), kf(6, 100), kf(22, 100),
                                   last(32, 0)]),
                        rotation=K([kf(0, -20), kf(22, 24), last(32, 24)])))

    # Remaining balance bar shrinks.
    layers.append(layer(4, "Remaining balance", [
        group("Fill", [rect([160, 14], 7), fill(BLUE)]),
    ], pos=K([kf(0, [150, 238, 0]), kf(30, [150, 238, 0]),
              kf(66, [90, 238, 0]), last(END, [90, 238, 0])]),
        scale=K([kf(0, [100, 100, 100]), kf(30, [100, 100, 100]),
                 kf(66, [40, 100, 100]), last(END, [40, 100, 100])]),
        anchor=(60, 0, 0)))
    layers.append(layer(5, "Balance track", [
        group("Track", [rect([160, 14], 7), fill(BLUE_TINT)]),
    ], pos=(150, 238)))

    # Counter, shopkeeper, shelves.
    layers.append(layer(6, "Counter", counter_shapes(), pos=(150, 252)))
    layers.append(layer(7, "Shopkeeper", shopkeeper_shapes(),
                        pos=float_pos(150, 160, 0, -5)))
    layers.append(layer(8, "Shelves", shelf_shapes(), pos=(150, 150),
                        opacity=S(65)))
    layers.append(layer(9, "Glow", [
        group("Glow", [ellipse([240, 240]), fill(GREEN_TINT, 65)]),
    ], pos=(150, 150)))

    return comp("record_payment", layers)


# ---------------------------------------------------------------------------
# Slide 4 - Dashboard: the shopkeeper beside a board of growing chart cards.
# ---------------------------------------------------------------------------
def dashboard():
    layers = []

    # Growing bars inside the small chart card at the top left. Keyframes are
    # front-loaded like the other slides so the scene finishes quickly.
    bars = [(1, 34, 46, 18, 28, BLUE), (2, 54, 60, 22, 32, NAVY_MID),
            (3, 74, 50, 26, 36, BLUE), (4, 94, 70, 30, 40, GREEN)]
    for ind, x, height, start, end, color in bars:
        layers.append(layer(ind, f"Bar {ind}", [
            group("Bar", [rect([16, height], 5, (0, -height / 2)), fill(color)]),
        ], pos=(x, 110), scale=K([kf(0, [100, 0, 100]), kf(start, [100, 0, 100]),
                                  kf(end, [100, 100, 100]),
                                  last(END, [100, 100, 100])])))

    # The shopkeeper is full-sized like the other slides, standing in the
    # middle in front of the chart and clear of the cards on the right.
    layers.append(layer(5, "Shopkeeper", shopkeeper_shapes(),
                        pos=float_pos(125, 150, 0, -5)))

    # Chart card behind the shopkeeper at the top left.
    layers.append(layer(6, "Chart card", [
        group("Card", [rect([104, 84], 12), fill(WHITE), stroke(SOFT, 2)]),
        group("Baseline", [rect([84, 2], 1, (0, 28)), fill(SOFT)]),
    ], pos=(60, 82), scale=pop_scale(8, 18), opacity=fade_in(8, 18)))

    # Three blank metric cards stacked on the right. The real numbers are
    # written onto these by Flutter.
    for i, (cy, start, end) in enumerate([(78, 8, 16), (150, 12, 20),
                                          (222, 16, 24)]):
        layers.append(layer(7 + i, f"Metric card {i + 1}", [
            group("Card", [rect([90, 44], 10), fill(WHITE), stroke(SOFT, 2)]),
        ], pos=(250, cy), scale=pop_scale(start, end),
            opacity=fade_in(start, end)))

    # Shelves of goods on the wall behind the shopkeeper, like the other
    # slides. Appended near the end so they render behind him and the cards.
    layers.append(layer(11, "Shelves", shelf_shapes(),
                        pos=(125, 148), opacity=S(65)))

    layers.append(layer(10, "Glow", [
        group("Glow", [ellipse([240, 240]), fill(BLUE_TINT, 30)]),
    ], pos=(150, 150)))

    return comp("dashboard", layers)


if __name__ == "__main__":
    write("welcome.json", welcome())
    write("give_credit.json", give_credit())
    write("record_payment.json", record_payment())
    write("dashboard.json", dashboard())
