#!/usr/bin/env python3
"""Deterministic generator for Verge's roof pickups: dollar stacks and city ability items.

Every pickup is a 16x16 pixel map with a crisp 1px dark outline, multi-tone shading,
and specular highlights so it reads cleanly against both bright day skies and dark
night roofs once the game draws it at 16-24pt.

Outputs:
    Assets/images/dollar-pickup.png              2 frames of 16x16: $1 stack, $4 bundle
    Assets/images/city/<city>/ability-pickup.png 1 frame of 16x16: that city's ability item

Usage:
    python3 scripts/generate_powerups.py
    python3 scripts/generate_powerups.py --preview /tmp/verge-powerups.png
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

SCRIPT_DIR = Path(__file__).resolve().parent
if str(SCRIPT_DIR) not in sys.path:
    sys.path.insert(0, str(SCRIPT_DIR))

from generate_art import Canvas, _stamp_map  # noqa: E402

RGBA = tuple

OUTLINE = (22, 18, 30, 255)

# Shared shaded palette. Crisp 1px dark outline is added around every opaque pixel.
PAL = {
    "K": OUTLINE,
    "W": (255, 255, 255, 255),   # pure specular white
    "w": (218, 226, 236, 255),   # cool light highlight
    "x": (158, 168, 182, 255),   # soft neutral mid-gray

    # Emerald cash bills (3-tone + bright mint specular)
    "H": (184, 246, 162, 255),   # bright mint sheen
    "G": (106, 206, 108, 255),   # emerald face
    "g": (54, 146, 74, 255),     # bill shade
    "d": (26, 86, 48, 255),      # deep bill edge / stack shadow

    # Gold / brass / warm band
    "Z": (255, 248, 192, 255),   # specular gold glint
    "Y": (255, 214, 72, 255),    # bright gold
    "y": (214, 152, 34, 255),    # rich shaded gold
    "E": (240, 228, 194, 255),   # cream paper / cork light
    "e": (186, 162, 118, 255),   # shaded paper / cork

    # Coffee / leather warm browns
    "C": (252, 250, 244, 255),   # lid / cream white
    "c": (212, 206, 196, 255),   # lid underside shadow
    "F": (214, 154, 92, 255),    # warm kraft sleeve highlight
    "b": (162, 104, 54, 255),    # kraft / leather mid-light
    "B": (110, 66, 36, 255),     # espresso / chestnut leather
    "L": (140, 86, 46, 255),     # polished leather face
    "l": (76, 44, 24, 255),      # deep leather shadow

    # Crimson sneaker / lanyard accents
    "Q": (255, 134, 128, 255),   # crimson specular highlight
    "R": (232, 58, 68, 255),     # vibrant red
    "r": (152, 28, 42, 255),     # deep red shade

    # Tokyo jewel shrink potion
    "V": (246, 186, 255, 255),   # bright pink-violet meniscus / bubble
    "P": (204, 96, 248, 255),    # luminous magenta-violet liquid
    "p": (122, 42, 182, 255),    # deep jewel purple
    "U": (186, 234, 255, 255),   # crisp glass highlight
    "u": (118, 182, 224, 255),   # shaded glass wall

    # London umbrella & LA slate
    "N": (52, 62, 92, 255),      # navy canopy mid
    "n": (92, 112, 156, 255),    # navy canopy highlight
    "D": (34, 38, 54, 255),      # dark slate / canopy shadow
    "S": (206, 214, 228, 255),   # bright polished steel
    "s": (114, 124, 144, 255),   # shaded steel

    # Barcelona mosaic & Shanghai electric magnet
    "T": (56, 212, 222, 255),    # bright mosaic teal / electric cyan
    "t": (24, 128, 150, 255),    # deep mosaic teal
    "I": (212, 246, 255, 255),   # crisp ice / cyan gleam
    "M": (250, 198, 54, 255),    # sunlit mosaic gold
    "m": (218, 128, 26, 255),    # warm amber ray shade

    # Bangkok iced Thai tea
    "O": (255, 162, 56, 255),    # bright iced amber tea
    "A": (238, 124, 30, 255),    # rich Thai tea mid
    "o": (176, 74, 18, 255),     # deep tea shadow
}


def outlined(rows: list[str], eight_way: bool = False) -> list[str]:
    """Wrap a 14x14 drawing in a 16x16 frame and add a crisp 1px dark outline around it."""
    assert len(rows) == 14 and all(len(r) == 14 for r in rows), rows
    grid = [["."] * 16 for _ in range(16)]
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != ".":
                grid[y + 1][x + 1] = ch
    out = [r[:] for r in grid]
    offsets = (
        [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)]
        if eight_way
        else [(0, -1), (-1, 0), (1, 0), (0, 1)]
    )
    for y in range(16):
        for x in range(16):
            if grid[y][x] != ".":
                continue
            for dx, dy in offsets:
                ny, nx = y + dy, x + dx
                if 0 <= ny < 16 and 0 <= nx < 16 and grid[ny][nx] not in (".", "K"):
                    out[y][x] = "K"
                    break
    return ["".join(r) for r in out]


# Frame 0 ($1): Crisp emerald cash bundle with gold wrapper band, specular corner sheen, and 3D stack depth.
DOLLAR_SMALL = [
    "..............",
    "..............",
    "..HHHHYYHHHH..",
    ".HGWHgYYgGGgd.",
    ".HGGgGGGGgGGd.",
    ".GGGGGGGGGGGd.",
    ".GGGGGGGGGGGd.",
    ".gGGGGGGGGggd.",
    ".dGGggYYggGGd.",
    ".dddddyyddddd.",
    ".gGGGgYYgGGgd.",
    "..ddddyydddd..",
    "..............",
    "..............",
]

# Frame 1 ($4 featured): Thick double-stacked emerald bundle with gleaming gold band & top-right sparkle!
DOLLAR_BIG = [
    "..........W...",
    "..HHHHYYHZWZ..",
    ".HGWHgYYgGWgd.",
    ".dGGGGyyGGGGd.",
    ".HGGgGYYGgGGd.",
    ".GGGGGGGGGGGd.",
    ".GGGGGGGGGGGd.",
    ".gGGGGGGGGggd.",
    ".dGGggYYggGGd.",
    ".dddddyyddddd.",
    ".gGGGgYYgGGgd.",
    ".dddddyyddddd.",
    "..gGGgyygGGd..",
    "..............",
]

# Crisp centered gold `$` emblem with subtle dark drop-shadow so it pops cleanly on emerald bills.
DOLLAR_MARK_SMALL = [
    "..Z..",
    ".ZYZ.",
    ".Yd..",
    ".ZYZ.",
    "..dY.",
    ".ZYZ.",
    "..y..",
]

DOLLAR_MARK_BIG = [
    "..Z..",
    ".ZYZ.",
    ".Yd..",
    ".ZYZ.",
    "..dY.",
    ".ZYZ.",
    "..y..",
]

ABILITIES = {
    # New York (grow): Shaded takeaway espresso cup, domed specular lid, textured sleeve, rising steam curl.
    "newyork": [
        "....W....W....",
        "...W....W.....",
        "..............",
        "..CCCCCCCCCC..",
        ".CWWCCCCCCwwC.",
        ".cccccccccccc.",
        "..bBBBBBBBBBl.",
        "..FFFFFFFFFbl.",
        "..FFFbBBbFFbl.",
        "..FFbBllBbFbl.",
        "..bbbbbbbbbb..",
        "...BBBBBBBB...",
        "...BllllllB...",
        "....llllll....",
    ],
    # Tokyo (shrink): Jewel-like glowing violet alchemy flask, cork rim, meniscus & specular bubbles.
    "tokyo": [
        ".....EEEE.....",
        ".....EeeE.....",
        "....UUUUUU....",
        ".....UWWu.....",
        "....UUWuuU....",
        "...UUWuuUuU...",
        "..UWWVVVVVuU..",
        "..UWPWVPPpPU..",
        "..UWPPPPVpPU..",
        "..uPPPPVPPpu..",
        "..uPPpPPPPpu..",
        "..uppppppppu..",
        "...uUUUUUUu...",
        "....uuuuuu....",
    ],
    # Los Angeles (slow-mo): Crisp angled film clapperboard with sharp diagonal stripes, brass hinge & gloss.
    "losangeles": [
        "..............",
        ".YWWDDWWDDWWD.",
        ".yDWWDDWWDDWW.",
        ".DDDDDDDDDDDD.",
        ".YDDWWDDWWDDW.",
        ".yWDDWWDDWWDD.",
        ".DxxxxxxxxxxD.",
        ".DDDDDDDDDDWD.",
        ".DDWWDDWWWWDD.",
        ".DDDDDDDDDDDD.",
        ".DDWWWWDDWWDD.",
        ".DDDDDDDDDDDD.",
        ".DxxxxxxxxxxD.",
        "..............",
    ],
    # San Francisco (spring shoes): Vibrant red runner sneaker with lace ticks, white sole & coiled steel spring.
    "sanfrancisco": [
        "..............",
        "..QQRR........",
        "..QWRWR.......",
        "..RRRWRR......",
        "..RRRQWRRRR...",
        ".RRRRRWWWRRR..",
        ".rrrRRRRRRRRr.",
        ".WWWWWWWWWWWW.",
        ".wwwwwwwwwwww.",
        "...sSWWWWSs...",
        "...Ss....sS...",
        "....sSWWSs....",
        "...Ss....sS...",
        "...sSSSSSSs...",
    ],
    # London (umbrella glide): Sleek domed navy canopy with curved specular ribs, steel tip & brass J-hook.
    "london": [
        "......SW......",
        "...nnnNNnnn...",
        "..nWWWNNNNNN..",
        ".nWWnNNnNNnND.",
        ".nNnNNNNNNNND.",
        ".NNnNNNNNNnND.",
        ".N..NN..NN..D.",
        "......SW......",
        "......Ss......",
        "......Ss......",
        "......Ss......",
        "...Y..Yy......",
        "...ZYYy.......",
        "....yy........",
    ],
    # Barcelona (triple jump): Vibrant Gaudi mosaic sun medallion with alternating gold/amber rays & teal jewel.
    "barcelona": [
        "......ZM......",
        "..m...MM...m..",
        "...M.YMMY.M...",
        "....MTTTTM....",
        "..mMTTIITTmm..",
        "..MMTIWWITMM..",
        ".ZMTITWWTITMZ.",
        ".MMTTIWWTTTMm.",
        "..mMTTTTttMM..",
        "...MTTttTTM...",
        "...m.mMMm.m...",
        "..m...mm...m..",
        "......mm......",
        "..............",
    ],
    # Beijing (briefcase guard): Rich chestnut leather attache case with stitched flap, twin gold clasps & corners.
    "beijing": [
        "..............",
        ".....LLLL.....",
        "....Lb..bl....",
        ".YLLbbbbbbLLY.",
        ".yLLBBBBBBLLy.",
        ".LbbbbbbbbbbL.",
        ".lLYZllllZYll.",
        ".lLYyllllyYll.",
        ".LLLLLLLLLLLL.",
        ".LBBBBBBBBBBb.",
        ".LBBBBBBBBBBb.",
        ".YLLllllllLLY.",
        ".yLLLLLLLLLLy.",
        "..............",
    ],
    # Shanghai (badge magnet): Sleek corporate ID lanyard badge with silver clip & glowing electric magnet arcs.
    "shanghai": [
        "...RQ....QR...",
        "....RR..RR....",
        ".....SWSW.....",
        ".....sSSs.....",
        "..T.TTTTTT.T..",
        ".I..CWWWWC..I.",
        "T.I.CWTTWC.I.T",
        "T...CWTWWC...T",
        "T.I.CWxxWC.I.T",
        ".I..CWRRWC..I.",
        "..T.CWxxWC.T..",
        "....CwwwwC....",
        "....CCCCCC....",
        "..............",
    ],
    # Bangkok (thai tea rush): Tall iced amber Thai milk tea with straw, cream swirl, ice cubes & speed streaks.
    "bangkok": [
        ".........WW...",
        "........WR....",
        "..CCCCCCCCCC..",
        "..CWWIIWWIIC..",
        "..CIWCCCIWIC..",
        "..CCOOCCOOCC..",
        "WW.COOOOOOC...",
        "...COAAOAAo.ZW",
        "ZW..CAAAAAo...",
        "....CAAAoAo.WW",
        "WW..CAoooAo...",
        "....Coooooc...",
        ".....ccccc....",
        "..............",
    ],
}


def frame(rows: list[str], dollar_mark: list[str] | None = None, mark_pos: tuple[int, int] = (6, 4)) -> Canvas:
    c = Canvas(16, 16)
    _stamp_map(c, 0, 0, outlined(rows), PAL)
    if dollar_mark is not None:
        _stamp_map(c, mark_pos[0], mark_pos[1], dollar_mark, PAL)
    return c


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", default=str(SCRIPT_DIR.parent / "Assets" / "images"))
    parser.add_argument("--preview")
    args = parser.parse_args()
    root = Path(args.root)

    dollars = Canvas(32, 16)
    dollars.img.paste(frame(DOLLAR_SMALL, dollar_mark=DOLLAR_MARK_SMALL, mark_pos=(6, 3)).img, (0, 0))
    dollars.img.paste(frame(DOLLAR_BIG, dollar_mark=DOLLAR_MARK_BIG, mark_pos=(6, 4)).img, (16, 0))
    dollars.img.save(root / "dollar-pickup.png")

    previews = [dollars.img]
    for city, rows in ABILITIES.items():
        folder = root / "city" / city
        folder.mkdir(parents=True, exist_ok=True)
        icon = frame(rows)
        icon.img.save(folder / "ability-pickup.png")
        previews.append(icon.img)

    if args.preview:
        from PIL import Image
        scale = 8
        sheet = Image.new("RGBA", (32 * scale, 16 * scale * len(previews)), (40, 44, 60, 255))
        for i, img in enumerate(previews):
            big = img.resize((img.width * scale, img.height * scale), Image.NEAREST)
            sheet.paste(big, (0, i * 16 * scale), big)
        sheet.save(args.preview)
    print(f"wrote dollar-pickup.png and {len(ABILITIES)} ability-pickup.png files")


if __name__ == "__main__":
    main()
