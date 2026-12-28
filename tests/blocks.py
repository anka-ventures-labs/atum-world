# A house that is one outline with a flat roof, in two places that have nothing in common: python3 tests/blocks.py WORK
#   parade    a level road, five shops in one long block with a neighbour at one end, names over their windows
#   hillside  a street that climbs, turned by a third, an office round a court with a storey half in the bank
# Every wall is covered from end to end, its courts too, the roof is as large as the outline less its courts, nothing opens into a bank, no baker hangs over an office. Boards that were drawn beforehand have a row for each name.
import json
import math
import sys
from pathlib import Path

import numpy as np
from shapely.geometry import Polygon

HERE = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(HERE))
from tools.fronts.bake import FIELDS
from tools.houses.dress import dress

wall = lambda cells, **more: {"ends": [["wall", 0.3]], "repeat": cells, "plain": "wall", **more}
STYLES = {
    "skins": {"plain": {"rough": 0.8}}, "usual": "shops",
    "palettes": {"white": {"wall": ["#eeeeee", "plain"], "deck": ["#999999", "plain"], "sign": ["#999999", "plain"], "glass": ["#ffffff", 0.2]}, "red": {"like": "white", "wall": ["#aa4433", "plain"]}},
    "kinds": {"wall": {"back": "blind"}, "rim": {"back": "blind", "cope": 0.2}, "door": {"left": 0.2, "right": 0.2, "head": 0.6, "back": "shutter"},
              "shop": {"left": 0.1, "right": 0.1, "sill": 0.4, "head": 0.8, "room": 8, "hood": 0.6, "hood_slot": "sign"}, "way in": {"left": 0.2, "right": 0.2, "head": 1.0, "room": 8, "hood": 0.6, "hood_slot": "sign", "says": "office"}, "window": {"left": 0.3, "right": 0.3, "sill": 0.9, "head": 0.6}},
    "styles": {"shops": {"plain": "wall", "storey": 3.4, "unit": 7.0, "palettes": ["white", "red"], "parapet": 0.9, "crown": {"front": "rim"}, "zones": [{"rows": {"front": wall([["shop", 4.0], ["door", 1.4]]), "side": "wall", "party": "wall"}}]},
               "office": {"plain": "wall", "storey": 3.6, "palettes": ["white"], "parapet": 1.0, "most": {"way in": 1}, "zones": [{"floors": 1, "rows": {"front": wall([["window", 2.5], ["way in", 3.0]]), "side": wall([["window", 2.5]])}}, {"rows": {"side": wall([["window", 2.5]])}}]}},
    "choose": [{"block": True, "use": ["office"], "style": {"office": 1}}, {"style": {"shops": 1}}],
    "signs": ["BREAD", "SHOES", "BOOKS", "TEA", "LAMPS", {"say": "LEDGER & CO", "for": "office"}, {"say": "NORTH ROOMS", "under": "first floor", "for": "office"}], "signs_sight": 30}
NAMES, KINDS = [s if isinstance(s, str) else s["say"] for s in STYLES["signs"]], list(STYLES["kinds"])


def turned(ring, by, at):
    c, s = math.cos(by), math.sin(by)
    return [[x * c - z * s + at[0], x * s + z * c + at[1]] for x, z in ring]


def made(name, houses, work):
    raw = {"houses": houses}
    dress(raw, json.loads(json.dumps(STYLES)), work / name, name.encode())
    (work / f"{name}.json").write_text(json.dumps(raw))
    return np.fromfile(work / name / "records.bin", "<f4").reshape(-1, FIELDS), np.fromfile(work / name / "roofs.bin", "<f4").reshape(-1, 4), np.fromfile(work / name / "boxes.bin", "<f4").reshape(-1, 6)


def look(name, houses, work):
    rows, flats, boxes = made(name, houses, work)
    shapes = [Polygon(h["ring"], h.get("holes", [])) for h in houses]
    area = sum(s.area for s in shapes)
    tri = flats[:, [0, 2]].reshape(-1, 3, 2)
    e, f = tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]
    lies = float(abs(e[:, 0] * f[:, 1] - e[:, 1] * f[:, 0]).sum() / 2)
    assert abs(lies - area) < 0.01 * area, (name, "roof", lies, area)
    # Every storey goes all the way round, the courts as well, and looks out of the house.
    round_ = sum(s.length for s in shapes)
    kinds = np.array([KINDS[int(k)] for k in rows[:, 12]])
    rims = rows[rows[:, 17] < 1.2]
    for h, s in zip(houses, shapes):
        base, top = h.get("base", 0.0), h.get("base", 0.0) + h["high"]
        middle = np.stack([rows[:, 3] + rows[:, 0] * rows[:, 16] / 2, rows[:, 11] + rows[:, 8] * rows[:, 16] / 2], -1)
        from shapely import points
        own = np.array([s.boundary.distance(p) < 0.01 for p in points(middle)])
        for y in (base + 0.5, base + h["high"] - 0.3, top + 0.3, base - h.get("deep", 0) - 0.2):
            here = own & (rows[:, 7] <= y) & (rows[:, 7] + rows[:, 17] * rows[:, 14] > y)
            assert abs(rows[here, 16].sum() - s.length) < 0.05, (name, "at", y, "walls of", rows[here, 16].sum(), "of", s.length)
        outside = [s.contains(p) for p in points(middle[own] + 0.05 * rows[own][:, [2, 10]])]
        assert not any(outside), (name, "walls that look into the house", sum(outside))
    said = lambda r: NAMES[min(int(r[19] * 3 % 1 * len(NAMES) * 0.9999), len(NAMES) - 1)]
    signs = [(k, said(r), (r[3], r[11])) for k, r in zip(kinds, rows) if k in ("shop", "way in")]
    assert all((k == "way in") == (s in NAMES[-2:]) for k, s, _ in signs), (name, signs)
    print("  ok   ", name, len(rows), "strips round", round(round_), "m,", len(signs), "names:", ", ".join(s for _, s, _ in signs))
    return kinds, rows, signs


if __name__ == "__main__":
    work = Path(sys.argv[1]); work.mkdir(parents=True, exist_ok=True)
    row = [[0, 0], [0, -12], [35, -12], [35, 0]]
    kinds, rows, signs = look("blocks-parade", [{"id": "a", "at": [17, -6], "yaw": 0, "use": "retail", "high": 3.4, "ring": row, "fronts": [[0, 0, 35, 0]]}, {"id": "b", "at": [40, -6], "yaw": 0, "use": "retail", "high": 3.6, "ring": [[35.05, 0], [35.05, -12], [45, -12], [45, 0]], "fronts": [[35.05, 0, 45, 0]]}], work)
    names = [s for _, s, _ in signs]
    assert len(names) >= 6 and all(a != b for a, b in zip(names, names[1:])), names
    assert len({int(r[13]) for r in rows}) == 2, "a parade of one colour"
    by, at = 1.05, (900, -400)
    ring, hole = turned([[0, 0], [0, -30], [48, -30], [48, 0]], by, at), turned([[12, -10], [36, -10], [36, -20], [12, -20]], by, at)
    kinds, rows, signs = look("blocks-hillside", [{"id": "c", "at": turned([[24, -15]], by, at)[0], "yaw": 0, "use": "office", "base": 61.0, "deep": 1.4, "high": 7.4, "ring": ring, "holes": [hole], "soil": [0.0, 2.4, 0.0, 0.0], "fronts": [[*ring[3], *ring[0]]]}], work)
    assert len(signs) == 1, signs
    # The wall half in the bank has no window on its ground floor, and has them above.
    a, b = np.array(ring[1]), np.array(ring[2])
    along = (b - a) / np.hypot(*(b - a))
    bank = np.array([abs((np.array([r[3], r[11]]) - a) @ [-along[1], along[0]]) < 0.01 for r in rows])
    assert not (bank & (kinds == "window") & (rows[:, 7] < 62)).any() and (bank & (kinds == "window") & (rows[:, 7] > 62)).any(), "a window in the bank"
    # Two roofs: the higher half is a block of its own, whose wall over the lower roof has windows above it and none in it.
    rows = made("blocks-two", [{"id": "d", "at": [9, -6], "yaw": 0, "use": "office", "high": 3.6, "ring": [[0, 0], [0, -12], [12, -12], [12, 0]], "fronts": [[0, 0, 12, 0]]},
                               {"id": "d", "at": [9, -6], "yaw": 0, "use": "office", "high": 7.2, "ring": [[12, 0], [12, -12], [24, -12], [24, 0]], "soil": [3.6, 0, 0, 0], "fronts": [[12, 0, 24, 0]]}], work)[0]
    kinds = np.array([KINDS[int(k)] for k in rows[:, 12]])
    over = (abs(rows[:, 3] - 12) < 0.01) & (abs(rows[:, 0]) < 0.01) & (rows[:, 2] < -0.9)
    assert (over & (kinds == "window") & (rows[:, 7] > 3.5)).any() and not (over & (kinds != "wall") & (rows[:, 7] < 3.5)).any(), "a window into the roof next door"
    if len(sys.argv) > 2:
        from tools.fronts.boards import rows as boards
        picture = boards(STYLES["signs"], sys.argv[2], 32)
        assert picture.size == (256, 32 * len(NAMES))
        a = np.asarray(picture.convert("L"), float)
        assert all(a[i * 32 + 4:i * 32 + 28, 70:186].std() > 8 and a[i * 32 + 4:i * 32 + 28, :50].std() < 1 for i in range(len(NAMES))), "a board without a name, or one that runs over"
        print("  ok    boards", picture.size)
    print("BLOCKS OK")
