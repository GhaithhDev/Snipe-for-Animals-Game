"""Draws developer product thumbnails for Steal an Egg (512x512 PNGs).

Same look as Kill Zombies' product art: a rounded gradient card with a thick
black outline, a gift box, and a caption in white with a black stroke. Run it
from anywhere; it writes into RobloxDev/Art/StealAnEgg/export/products, the
folder Open Cloud uploads come from. Products whose Kill Zombies art is
generic (daily deal, money gifts) are copied over instead of redrawn.

Snipe for Animals adds the Range products (range_products): a target on the
same card. Its other products reuse the StealAnEgg and KillZombies art.
"""

import shutil
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "Art" / "StealAnEgg" / "export" / "products"
KZ = ROOT / "Art" / "KillZombies" / "export" / "products"
FONT = "C:/Windows/Fonts/impact.ttf"

SIZE = 512
OUTLINE = (17, 17, 17)


def card(top: tuple, bottom: tuple) -> Image.Image:
    img = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    grad = Image.new("RGBA", (SIZE, SIZE))
    draw = ImageDraw.Draw(grad)
    for y in range(SIZE):
        t = y / (SIZE - 1)
        draw.line([(0, y), (SIZE, y)], fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,))
    mask = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(mask).rounded_rectangle([24, 24, SIZE - 24, SIZE - 24], radius=70, fill=255)
    img.paste(grad, (0, 0), mask)
    ImageDraw.Draw(img).rounded_rectangle([24, 24, SIZE - 24, SIZE - 24], radius=70, outline=OUTLINE, width=14)
    return img


def gift(draw: ImageDraw.ImageDraw, box: tuple, ribbon: tuple):
    x0, y0, x1, y1 = 185, 140, 327, 320
    draw.ellipse([200, 92, 252, 136], fill=ribbon, outline=OUTLINE, width=7)
    draw.ellipse([260, 92, 312, 136], fill=ribbon, outline=OUTLINE, width=7)
    draw.rectangle([x0 - 12, y0, x1 + 12, y0 + 40], fill=box, outline=OUTLINE, width=7)
    draw.rectangle([x0, y0 + 40, x1, y1], fill=box, outline=OUTLINE, width=7)
    draw.rectangle([246, y0, 266, y1], fill=ribbon, outline=OUTLINE, width=5)


def caption(draw: ImageDraw.ImageDraw, text: str, y: int, size: int):
    font = ImageFont.truetype(FONT, size)
    width = draw.textlength(text, font=font)
    draw.text(((SIZE - width) / 2, y), text, font=font, fill="white", stroke_width=10, stroke_fill=OUTLINE)


def gift_card(name: str, text: str, top: tuple, bottom: tuple, box: tuple, ribbon: tuple):
    img = card(top, bottom)
    draw = ImageDraw.Draw(img)
    gift(draw, box, ribbon)
    caption(draw, text, 345, 96)
    img.save(OUT / f"{name}.png")


def target(draw: ImageDraw.ImageDraw, cx: int, cy: int, radius: int):
    for share, colour in ((1, "white"), (0.72, (240, 64, 92)), (0.44, "white"), (0.18, (240, 64, 92))):
        r = radius * share
        draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=colour, outline=OUTLINE, width=7)


def range_card(name: str, title: str, text: str):
    img = card((150, 215, 255), (40, 110, 230))
    draw = ImageDraw.Draw(img)
    target(draw, SIZE // 2, 235, 115)
    caption(draw, title, 40, 110)
    caption(draw, text, 355, 88)
    img.save(OUT / f"{name}.png")


def range_products():
    """Snipe for Animals' Range passes, boosts, packs and gifts."""
    for multiplier in (2, 4, 8, 16):
        range_card(f"RangePass{multiplier}", f"{multiplier}X", "RANGE")
    range_card("Range2x", "2X", "RANGE")
    for minutes in (10, 30, 60):
        range_card(f"RangeBoost{minutes}", "2X", f"{minutes} MIN")
    blue = ((150, 215, 255), (40, 110, 230))
    gift_card("GiftRange2x", "2X RANGE", *blue, (240, 64, 92), (255, 214, 60))
    for i in range(1, 6):
        range_card(f"RangePack{i}", "RANGE", f"PACK {i}")
        gift_card(f"GiftRangePack{i}", f"RANGE {i}", *blue, (240, 64, 92), (255, 214, 60))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name in ["DailyDeal", "GiftMoney2x", *[f"GiftMoneyPack{i}" for i in range(1, 6)]]:
        shutil.copyfile(KZ / f"{name}.png", OUT / f"{name}.png")

    purple = ((232, 160, 255), (160, 70, 220))
    gift_card("GiftHatchSpeed2x", "2X HATCH", *purple, (240, 64, 92), (255, 214, 60))
    for i in range(1, 6):
        gift_card(f"GiftSpeedPack{i}", f"SPEED {i}", (255, 226, 110), (245, 150, 30), (240, 64, 92), (90, 200, 255))
    range_products()


if __name__ == "__main__":
    main()
