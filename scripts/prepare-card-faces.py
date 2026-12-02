#!/usr/bin/env python3
"""Generate the project's original poker faces for Web and Xcode from one source."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WEB = ROOT / "Web/Controller/assets/cards"
CATALOG = ROOT / "Apps/Shared/CardFaces.xcassets"

SUITS = {
    "hearts": "M0 11C-3 8-12 2-12-4C-12-11-4-13 0-7C4-13 12-11 12-4C12 2 3 8 0 11Z",
    "diamonds": "M0-13 10 0 0 13-10 0Z",
    "clubs": "M-4 11Q-1 7-1 3C-10 11-16-3-8-5Q-5-6-3-4C-10-16 10-16 3-4Q5-6 8-5C16-3 10 11 1 3Q1 7 4 11Z",
    "spades": "M0-13C3-9 12-4 12 2C12 8 5 10 1 5Q2 10 5 12H-5Q-2 10-1 5C-5 10-12 8-12 2C-12-4-3-9 0-13Z",
}
INDICES = {
    "A": "M0 16 5 1 10 16M2 11H8", "2": "M0 4Q4-2 9 2Q13 6 0 15H10",
    "3": "M0 2Q10-2 9 5Q8 8 4 8Q11 7 10 12Q9 18 0 15", "4": "M7 16V1L0 11H10",
    "5": "M10 1H1L0 8Q10 5 10 11Q9 18 0 15", "6": "M9 2Q1-2 0 9Q0 19 8 15Q14 9 7 7Q3 5 0 10",
    "7": "M0 1H10L3 16", "8": "M5 8Q-3 4 2 1Q7-2 10 3Q11 6 5 8Q-3 11 1 15Q5 18 10 14Q13 10 5 8",
    "9": "M1 15Q9 19 10 7Q10-2 3 1Q-3 5 2 9Q6 13 10 7", "0": "M5 0Q10 0 10 8Q10 16 5 16Q0 16 0 8Q0 0 5 0Z",
    "1": "M2 4 6 1V16M2 16H10", "J": "M0 12Q0 17 5 16Q9 16 9 10V1H3",
    "Q": "M5 0Q10 0 10 8Q10 16 5 16Q0 16 0 8Q0 0 5 0ZM6 11 11 17",
    "K": "M0 0V16M10 0 0 9M4 6 11 16",
    "R": "M0 16V1H6Q11 1 10 5Q10 8 0 8M5 8 11 16",
    "E": "M10 1H0V16H10M0 8H8",
}
INDICES["O"] = INDICES["0"]
RANKS = ("A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K")
# Side columns and center pips in the upper half. Their opposing pips rotate 180°.
TOP = {
    2: ((), (37,)), 3: ((), (37,)), 4: ((37,), ()), 5: ((37,), ()),
    6: ((37,), ()), 7: ((37,), ()), 8: ((37,), (54,)),
    9: ((37, 60), ()), 10: ((37, 60), (49,)),
}


def glyphs(label, x, y, scale, ink):
    paths = "".join(f'<path d="{INDICES[c]}" transform="translate({i * 13})"/>' for i, c in enumerate(label))
    return (f'<g transform="translate({x} {y}) scale({scale})" fill="none" stroke="{ink}" '
            f'stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round">{paths}</g>')


def pip(path, x, y, scale, ink, rotation=0, counted=False):
    marker = ' data-pip="true"' if counted else ""
    return (f'<path{marker} d="{path}" fill="{ink}" '
            f'transform="translate({x} {y}) rotate({rotation}) scale({scale})"/>')


def numbered(rank, suit, ink):
    positions = []
    if rank == 1:
        return pip(suit, 60, 84, 1.72, ink, counted=True)
    sides, center = TOP[rank]
    for y in sides:
        positions.extend([(39, y), (81, y)])
    positions.extend((60, y) for y in center)
    face = "".join(pip(suit, x, y, .71, ink, counted=True) +
                   pip(suit, 120 - x, 168 - y, .71, ink, 180, True) for x, y in positions)
    if rank in (3, 5, 9):
        face += pip(suit, 60, 84, .71, ink, counted=True)
    if rank in (6, 7, 8):
        face += "".join(pip(suit, x, 84, .71, ink, counted=True) for x in (39, 81))
    if rank == 7:
        face += pip(suit, 60, 54, .71, ink, counted=True)
    return face


CROWNS = {
    11: '<path d="M44 53 48 37 64 39 74 45 70 52 57 48Z" fill="#274b66"/><path d="M51 40 60 24 67 23 64 36 58 43Z" fill="#b22d39"/>',
    12: '<path d="M46 50 43 36 52 42 59 31 66 42 75 35 72 51Z" fill="#edbc59"/><circle cx="59" cy="45" r="3" fill="#b22d39"/>',
    13: '<path d="M44 50 40 34 51 39 59 29 68 39 79 34 74 50Z" fill="#edbc59"/><path d="M45 47H74M51 39V46M68 39V46" fill="none"/>',
    0: '<path d="M46 52Q30 42 40 33Q47 33 54 45Q57 20 65 31L64 45Q81 28 83 43L72 53Z" fill="#683d7d"/>'
       '<g fill="#edbc59"><circle cx="39" cy="33" r="3"/><circle cx="64" cy="30" r="3"/><circle cx="83" cy="42" r="3"/></g>',
}
EMBLEMS = {
    11: '<path d="M81 78 91 37M84 43 91 34 94 46 90 50Z" fill="#edbc59"/>',
    12: '<path d="M79 80 90 54M81 71Q91 64 93 68Q88 74 81 71Z" fill="#6d8555"/><circle cx="91" cy="51" r="5" fill="#b22d39"/>',
    13: '<path d="M82 77 91 42 95 37 94 56 87 79ZM80 74 91 78" fill="#edbc59"/>',
    0: '<path d="M83 81 90 44" fill="none"/><path d="m90 32 3 8 8 3-8 3-3 8-3-8-8-3 8-3Z" fill="#edbc59"/>',
}


def court(rank, suit, ink):
    robe = {11: "#284c68", 12: "#87374d", 13: "#294951", 0: "#5d3975"}[rank]
    chin = {11: "", 12: '<circle cx="69" cy="63" r="2" fill="#e5a331"/>',
            13: '<path d="M51 62Q58 65 65 61L68 67 62 73 54 68Z" fill="#4a3027"/>',
            0: '<path d="M54 62Q60 67 65 61" fill="none"/>'}[rank]
    half = (
        '<g stroke="#302128" stroke-width="1.25" stroke-linejoin="round">'
        '<path d="M25 84V29H95V84Z" fill="#f2dca0"/>'
        f'<path d="M28 84Q32 68 48 63L72 64Q86 69 92 84Z" fill="{robe}"/>'
        '<path d="M39 84 48 66 59 76 72 65 82 84H69L59 79 50 84Z" fill="#edbc59"/>'
        '<path d="M46 49Q46 44 58 44Q71 45 71 55L70 64Q63 72 56 67L49 61Z" fill="#f5c496"/>'
        '<path d="M47 50Q43 57 49 62M54 55H57M64 54H67M60 55 59 60H62" fill="none"/>'
        f'{chin}{CROWNS[rank]}{EMBLEMS[rank]}</g>'
        f'{pip(suit, 34, 42, .32, ink)}'
    )
    return (f'<g data-court="true">{half}</g><g transform="rotate(180 60 84)">{half}</g>'
            '<rect x="25" y="29" width="70" height="110" rx="1" fill="none" stroke="#5c3329" stroke-width="1.8"/>')


def face(rank, suit):
    joker = rank == 0
    ink = "#a51e36" if suit in ("hearts", "diamonds") else "#242025"
    shape = SUITS[suit] if not joker else "M0-11 3-3 11 0 3 3 0 11-3 3-11 0-3-3Z"
    label = "JOKER" if joker else RANKS[rank - 1]
    if joker:
        corner = "".join(glyphs(letter, 9, 10 + i * 10, .48, ink) for i, letter in enumerate(label))
    else:
        corner = glyphs(label, 7, 8, 1, ink) + pip(shape, 13, 33, .45, ink)
    art = court(rank, shape, ink) if joker or rank > 10 else numbered(rank, shape, ink)
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" width="120" height="168" viewBox="0 0 120 168">'
        '<rect width="120" height="168" rx="8" fill="#fbf1dc"/>'
        '<rect x="2" y="2" width="116" height="164" rx="7" fill="none" stroke="#ab7a48" stroke-width="1"/>'
        f'<g data-corner="true">{corner}</g>{art}'
        f'<g data-corner="true" transform="rotate(180 60 84)">{corner}</g></svg>\n'
    )


def write_face(identifier, svg):
    (WEB / f"{identifier}.svg").write_text(svg, encoding="utf-8")
    image_set = CATALOG / f"card-face-{identifier}.imageset"
    image_set.mkdir(exist_ok=True)
    (image_set / "face.svg").write_text(svg, encoding="utf-8")
    metadata = {"images": [{"filename": "face.svg", "idiom": "universal"}],
                "info": {"author": "xcode", "version": 1},
                "properties": {"preserves-vector-representation": True}}
    (image_set / "Contents.json").write_text(json.dumps(metadata), encoding="utf-8")


def main():
    WEB.mkdir(parents=True, exist_ok=True)
    CATALOG.mkdir(exist_ok=True)
    (CATALOG / "Contents.json").write_text('{"info":{"author":"xcode","version":1}}', encoding="utf-8")
    for suit in SUITS:
        for rank in range(1, 14):
            write_face(f"{suit}-{rank}", face(rank, suit))
    write_face("joker", face(0, None))


if __name__ == "__main__":
    main()
