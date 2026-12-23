#!/usr/bin/env python3
"""Deterministic generator for Verge's roof pickups: dollar stacks and city ability items.

Every pickup is a 16x16 pixel map with a 1px dark outline, so it reads against both
bright day skies and dark night roofs once the game draws it at ~24pt.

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

OUTLINE = (24, 20, 32, 255)

# Shared palette. Outline pixels are added automatically around every opaque pixel.
PAL = {
    "K": OUTLINE,
    "W": (255, 255, 255, 255),
    "w": (214, 222, 230, 255),
    "G": (126, 206, 112, 255),   # bill face
    "g": (72, 150, 78, 255),     # bill shade
    "d": (36, 96, 54, 255),      # bill edge
    "E": (232, 222, 190, 255),   # paper band
    "e": (180, 164, 128, 255),
    "Y": (255, 214, 78, 255),    # $ mark
    "B": (92, 58, 34, 255),      # coffee cup
    "b": (140, 92, 52, 255),
    "C": (250, 250, 246, 255),   # cup lid / spring
    "R": (226, 66, 72, 255),
    "r": (150, 32, 44, 255),
    "P": (196, 120, 236, 255),   # potion liquid
    "p": (128, 58, 176, 255),
    "U": (170, 220, 255, 255),   # glass
    "N": (58, 64, 84, 255),      # umbrella canopy
    "n": (96, 104, 130, 255),
    "S": (188, 194, 204, 255),   # steel
    "s": (110, 118, 132, 255),
    "O": (255, 146, 48, 255),
    "o": (196, 92, 24, 255),
    "T": (64, 196, 206, 255),    # mosaic teal
    "t": (30, 120, 140, 255),
    "M": (244, 196, 64, 255),    # mosaic gold
    "L": (120, 78, 44, 255),     # leather
    "l": (78, 48, 26, 255),
    "A": (255, 170, 60, 255),    # Thai tea
    "I": (236, 244, 255, 255),   # ice
}


def outlined(rows: list[str]) -> list[str]:
    """Wrap a 14x14 drawing in a 16x16 frame and add a dark outline around it."""
    assert len(rows) == 14 and all(len(r) == 14 for r in rows), rows
    grid = [["."] * 16 for _ in range(16)]
    for y, row in enumerate(rows):
        for x, ch in enumerate(row):
            if ch != ".":
                grid[y + 1][x + 1] = ch
    out = [r[:] for r in grid]
    for y in range(16):
        for x in range(16):
            if grid[y][x] != ".":
                continue
            for dy in (-1, 0, 1):
                for dx in (-1, 0, 1):
                    ny, nx = y + dy, x + dx
                    if 0 <= ny < 16 and 0 <= nx < 16 and grid[ny][nx] not in (".", "K"):
                        out[y][x] = "K"
    return ["".join(r) for r in out]


DOLLAR_SMALL = [
    "..............",
    "..............",
    "..............",
    ".dddddddddddd.",
    ".dGGGGGGGGGGd.",
    ".dGgYYYYYYgGd.",
    ".dGGGGGGGGGGd.",
    ".EEEEEEEEEEEE.",
    ".dGGGGGGGGGGd.",
    ".dGGggggggGGd.",
    ".dGGGGGGGGGGd.",
    ".dddddddddddd.",
    "..............",
    "..............",
]

DOLLAR_BIG = [
    "..............",
    ".dddddddddddd.",
    ".dGGGGGGGGGGd.",
    ".dddddddddddd.",
    ".dGGGGGGGGGGd.",
    ".dGgYYYYYYgGd.",
    ".dGGGGGGGGGGd.",
    ".EEEEEEEEEEEE.",
    ".dGGGGGGGGGGd.",
    ".dGGggggggGGd.",
    ".dGGGGGGGGGGd.",
    ".dddddddddddd.",
    "..............",
    "..............",
]

# The $ sits on the band. Drawn after outlining so it stays crisp.
DOLLAR_MARK = [
    "..YYY.",
    ".Y....",
    "..YY..",
    "....Y.",
    ".YYY..",
]

ABILITIES = {
    # New York: grow. An oversized coffee cup with steam.
    "newyork": [
        "....W...W.....",
        "...W...W......",
        "....W...W.....",
        "..............",
        ".CCCCCCCCCCCC.",
        ".CwwwwwwwwwwC.",
        ".BBBBBBBBBBbB.",
        ".BBBBBBBBBbbBB",
        ".BbBBBBBBBbbBB",
        ".BBBBBBBBBBbB.",
        "..BBBBBBBBBB..",
        "..BBBBBBBBBB..",
        "...BBBBBBBB...",
        "....bbbbbb....",
    ],
    # Tokyo: shrink. A corked potion bottle.
    "tokyo": [
        ".....EEEE.....",
        ".....EeeE.....",
        ".....UUUU.....",
        ".....UwwU.....",
        "....UUwwUU....",
        "...UUUUUUUU...",
        "..UUUUUUUUUU..",
        "..UPPPPPPPPU..",
        "..UPpPPPPpPU..",
        "..UPPPPPPPPU..",
        "..UpPPPPPPpU..",
        "..UppppppppU..",
        "...UUUUUUUU...",
        "..............",
    ],
    # Los Angeles: slow motion. A film clapperboard.
    "losangeles": [
        "..............",
        ".KWKWKWKWKWKW.",
        ".WKWKWKWKWKWK.",
        ".KKKKKKKKKKKK.",
        ".KKKKKKKKKKKK.",
        ".KWWKKKKKKKKK.",
        ".KKKKKKKKKKKK.",
        ".KKWWWWKKKKKK.",
        ".KKKKKKKKKKKK.",
        ".KKKKKKWWWWKK.",
        ".KKKKKKKKKKKK.",
        ".KKKKKKKKKKKK.",
        "..............",
        "..............",
    ],
    # San Francisco: spring shoes. A red sneaker on a coil.
    "sanfrancisco": [
        "..............",
        "...RRRR.......",
        "..RRRRRR......",
        "..RRwRRRR.....",
        "..RRRRRRRRR...",
        ".RRRRRRRRRRR..",
        ".WWWWWWWWWWWW.",
        ".wwwwwwwwwwww.",
        "....SSSSSS....",
        "...S......S...",
        "....SSSSSS....",
        "...S......S...",
        "....SSSSSS....",
        "..............",
    ],
    # London: umbrella glide. An open black umbrella.
    "london": [
        "......SS......",
        "...NNNNNNNN...",
        "..NNnNNNNnNN..",
        ".NNnNNNNNNnNN.",
        ".NNNNNNNNNNNN.",
        ".N.NN.NN.NN.N.",
        "......SS......",
        "......SS......",
        "......SS......",
        "......SS......",
        "......SS......",
        "...S..SS......",
        "...SSSS.......",
        "..............",
    ],
    # Barcelona: triple jump. A mosaic sun.
    "barcelona": [
        "......MM......",
        "..M...MM...M..",
        "...M.MMMM.M...",
        "....MTTTTTM...",
        "..MMTTTTTTMM..",
        "....TTTTTT....",
        ".MMTTtTTtTTMM.",
        ".MMTTtTTtTTMM.",
        "....TTTTTT....",
        "..MMTTTTTTMM..",
        "...M.MMMM.M...",
        "..M...MM...M..",
        "......MM......",
        "..............",
    ],
    # Beijing: briefcase guard. A leather briefcase.
    "beijing": [
        "..............",
        ".....LLLL.....",
        ".....L..L.....",
        ".LLLLLLLLLLLL.",
        ".LllllllllllL.",
        ".LLLLLLLLLLLL.",
        ".LLLLLMMMLLLL.",
        ".LLLLLMMMLLLL.",
        ".LLLLLLLLLLLL.",
        ".LllllllllllL.",
        ".LLLLLLLLLLLL.",
        ".LLLLLLLLLLLL.",
        "..............",
        "..............",
    ],
    # Shanghai: badge magnet. A lanyard badge.
    "shanghai": [
        "...RR....RR...",
        "....RR..RR....",
        ".....RRRR.....",
        "......RR......",
        "...CCCCCCCC...",
        "...CwwwwwwC...",
        "...CwSSSSwC...",
        "...CwSwwSwC...",
        "...CwSSSSwC...",
        "...CwwwwwwC...",
        "...CwRRRRwC...",
        "...CwwwwwwC...",
        "...CCCCCCCC...",
        "..............",
    ],
    # Bangkok: rush. An iced Thai milk tea with speed lines.
    "bangkok": [
        "........WW....",
        ".......WW.....",
        "..CCCCCCCCCC..",
        "..CIIIIIIIIC..",
        "..CAAIAAIAAC..",
        "..CAAAAAAAAC..",
        "...CAAAAAAC...",
        "WW.CAAAAAAC...",
        "...CAAAAAAC.WW",
        "WW..CAAAAC....",
        "....CAAAAC....",
        "WW..CAAAAC....",
        "....CCCCCC....",
        "..............",
    ],
}


def frame(rows: list[str], dollar: bool = False) -> Canvas:
    c = Canvas(16, 16)
    _stamp_map(c, 0, 0, outlined(rows), PAL)
    if dollar:
        _stamp_map(c, 5, 5, DOLLAR_MARK, PAL)
    return c


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", default=str(SCRIPT_DIR.parent / "Assets" / "images"))
    parser.add_argument("--preview")
    args = parser.parse_args()
    root = Path(args.root)

    dollars = Canvas(32, 16)
    dollars.img.paste(frame(DOLLAR_SMALL, dollar=True).img, (0, 0))
    dollars.img.paste(frame(DOLLAR_BIG, dollar=True).img, (16, 0))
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
