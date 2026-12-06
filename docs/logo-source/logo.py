"""Draws Craftline's logo: media/icon-400.png (CurseForge) and media/Logo.tga (64 px, in game).

Same family as Syncline, Sideline, Paceline and Gatherline: rounded square,
light blue edge, dark inside, light blue mark. Craftline's mark: a shopping
cart with an anvil in it - the group's shop for crafted things.
"""
import os
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
MEDIA = os.path.join(HERE, "..", "..", "media")
S = 4
ACCENT = (79, 195, 247, 255)
DARK = (26, 28, 33, 255)


def mix(a):
    return tuple(int(DARK[i] + (ACCENT[i] - DARK[i]) * a) for i in range(3)) + (255,)


def P(pts):
    return [(x * S, y * S) for x, y in pts]


def draw(size=400):
    img = Image.new("RGBA", (size * S, size * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([10 * S, 10 * S, 390 * S, 390 * S], radius=72 * S, fill=ACCENT)
    d.rounded_rectangle([33 * S, 33 * S, 367 * S, 367 * S], radius=52 * S, fill=DARK)

    # handle and the bar down to the basket
    d.line(P([(70, 108), (112, 108), (150, 262), (300, 262)]), fill=ACCENT, width=22 * S, joint="curve")
    d.ellipse([(59) * S, (97) * S, (81) * S, (119) * S], fill=ACCENT)
    # basket: a trapezoid outline
    basket = [(122, 138), (330, 138), (306, 230), (144, 230)]
    d.polygon(P(basket), fill=mix(0.18))
    d.line(P(basket + [basket[0]]), fill=ACCENT, width=18 * S, joint="curve")
    # anvil in the basket
    anvil = [(172, 158), (292, 158), (292, 172), (262, 178), (252, 194), (268, 210), (196, 210), (212, 194),
             (204, 180), (172, 172)]
    d.polygon(P(anvil), fill=ACCENT)
    # wheels
    for cx in (172, 282):
        d.ellipse([(cx - 22) * S, (300 - 22) * S, (cx + 22) * S, (300 + 22) * S], fill=ACCENT)
        d.ellipse([(cx - 8) * S, (300 - 8) * S, (cx + 8) * S, (300 + 8) * S], fill=DARK)
    return img.resize((size, size), Image.LANCZOS)


def glow(size=128):
    """A white, soft round glow (alpha falls off to the edge); tinted in the game."""
    img = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    px = img.load()
    c = (size - 1) / 2
    for y in range(size):
        for x in range(size):
            r = (((x - c) ** 2 + (y - c) ** 2) ** 0.5) / c
            a = max(0.0, 1.0 - r) ** 1.8
            px[x, y] = (255, 255, 255, int(255 * a))
    return img


if __name__ == "__main__":
    os.makedirs(MEDIA, exist_ok=True)
    big = draw()
    big.save(os.path.join(MEDIA, "icon-400.png"))
    big.resize((64, 64), Image.LANCZOS).save(os.path.join(MEDIA, "Logo.tga"))
    big.resize((128, 128), Image.LANCZOS).save(os.path.join(HERE, "preview-128.png"))
    glow().save(os.path.join(MEDIA, "Glow.tga"))
    print("ok")
