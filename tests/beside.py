# What stands out beside and over the strips of a front (tools/fronts/beside.py), on invented walls. Needs nothing but Python.
#   python3 tests/beside.py
import array
import json
import math
import struct
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from tools.fronts.beside import FIELDS, OVER_IT, STEP, main, word, words

KINDS = [{}, {"proud": 0.6}, {"band": 0.2, "band_out": 0.15}, {"cornice": 0.4, "cornice_out": 0.8}, {"proud": 0.3}]


def strip(along, kind, wide=3.0, foot=0.0, storeys=4, high=3.0, turn=0.0, off=0.0):
    """A record as bake.py writes it, `along` metres from the left end of a wall that is turned about the zero of the town."""
    c, s = math.cos(turn), math.sin(turn)
    right, out = (c, 0.0, -s), (s, 0.0, c)
    x, z = right[0] * along + out[0] * off, right[2] * along + out[2] * off
    return [right[0], 0, out[0], x, 0, 1, 0, foot, right[2], 0, out[2], z, kind, 0, storeys, 0, wide, high, 1, 0.5]


def asked(rows):
    return words(array.array("f", sum(rows, [])), [{"strips": [0, len(rows)]}], KINDS)


def sides(said):
    return (said & 15) * STEP, (said >> 4 & 15) * STEP, OVER_IT[said >> 8 & 7]


def near(a, b): return all(abs(x - y) < STEP * 0.51 for x, y in zip(a, b))


for turn in (0.0, 0.7, math.pi / 2, -2.1):
    for off in (0.0, 57.3):
        put = dict(turn=turn, off=off)
        # A bay between two piers, one of them lower than half of it, and a pier between two bays.
        got = asked([strip(0, 1, 0.6, **put), strip(0.6, 0, **put), strip(3.6, 1, 0.6, storeys=1, **put)])
        assert list(got) == [1] and near(sides(got[1]), (0.6, 0.0, 0.0)), (turn, off, got)
        got = asked([strip(0, 4, **put), strip(3, 1, **put), strip(6, 4, **put)])
        assert list(got) == [0, 2] and near(sides(got[0]), (0.0, 0.3, 0.0)) and near(sides(got[2]), (0.3, 0.0, 0.0)), got
        # A cornice over one strip and not over the one beside it. Another wall that looks the other way has no part in it.
        got = asked([strip(0, 0, **put), strip(3, 0, **put), strip(0, 3, storeys=1, foot=12.0, high=0.8, **put), strip(0, 1, turn=turn + math.pi, off=-off - 0.2)])
        assert list(got) == [0] and sides(got[0]) == (0.0, 0.0, 0.6), got
        # A storey with a band over one without.
        got = asked([strip(0, 0, storeys=1, **put), strip(0, 2, foot=3.0, **put)])
        assert list(got) == [0] and sides(got[0]) == (0.0, 0.0, 0.15), got
# It keeps within eleven bits, which is what the card keeps of the number, and what is less than nothing is nothing.
assert word(9.0, 9.0, 9.0) == 2047 and word(-1.0, -1.0, -1.0) == 0
with tempfile.TemporaryDirectory() as work:
    work = Path(work)
    rows = [strip(0, 1, 0.6), strip(0.6, 0)]
    (work / "records.bin").write_bytes(array.array("f", sum(rows, [])).tobytes())
    (work / "index.json").write_text(json.dumps({"kinds": [str(i) for i in range(len(KINDS))], "sections": [{"strips": [0, 2]}]}))
    (work / "styles.json").write_text(json.dumps({"kinds": {str(i): k for i, k in enumerate(KINDS)}}))
    (work / "over.json").write_text(json.dumps({"over": {"walls": {"kinds": {"1": {"proud": 0.3}}}}}))
    for over, deep in ((None, 0.6), (work / "over.json", 0.3)):
        main(work / "styles.json", work, work / "out.bin", over)
        told = (work / "out.bin").read_bytes()
        assert told[:4] == b"ATBS" and struct.unpack("<II", told[4:12]) == (2, 1) and len(told) == 12 + 6
        assert struct.unpack("<I", told[12:16]) == (1,) and near(sides(struct.unpack("<H", told[16:])[0]), (deep, 0.0, 0.0))
print("ok")
