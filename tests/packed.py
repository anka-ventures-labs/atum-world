"""tools/play/packed.py on an invented place: never packed, packed, a scan changed, somebody new, a file gone."""
import hashlib
import json
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from tools.play.packed import told

with tempfile.TemporaryDirectory() as where:
    game = Path(where)
    files = {"assets/people/cast/ann.page.bin": b"ann", "assets/finish/common/road.scan.bin": b"road"}
    for name, said in files.items():
        (game / name).parent.mkdir(parents=True, exist_ok=True)
        (game / name).write_bytes(said)
    assert "not packed" in told(game)
    (game / "data/pictures").mkdir(parents=True)
    (game / "data/pictures/packed.json").write_text(json.dumps({"from": {"res://" + k: hashlib.md5(v).hexdigest() for k, v in files.items()}}))
    assert told(game) is None
    (game / "assets/finish/common/road.scan.bin").write_bytes(b"another road")
    assert "road.scan.bin has changed" in told(game)
    (game / "assets/finish/common/road.scan.bin").write_bytes(b"road")
    (game / "assets/people/cast/bob.page.bin").write_bytes(b"bob")
    assert "bob.page.bin is new" in told(game)
    (game / "assets/people/cast/bob.page.bin").write_bytes(b"ann")
    assert told(game) is None, "the same picture under another name"
    (game / "assets/people/cast/bob.page.bin").unlink()
    (game / "assets/people/cast/ann.page.bin").unlink()
    assert "ann.page.bin is gone" in told(game)

with tempfile.TemporaryDirectory() as where:
    game = Path(where)
    mount = game / "places/slate_cove"
    (mount / "assets").mkdir(parents=True)
    (mount / "place.package.json").write_text(json.dumps({
        "format": 1, "id": "slate_cove", "holds": ["assets"],
        "engine": "0" * 40, "credits": "CREDITS.md",
        "pictures": {"rules": [
            {"match": "**/*_nor_gl.*", "normal_map": "enabled", "why": "normal map"},
            {"match": "**/light*.png", "mode": "lossless", "mipmaps": False, "why": "lightmap"},
        ]},
    }))
    (mount / "assets/wall.jpg").write_bytes(b"img")
    (mount / "assets/wall_nor_gl.jpg").write_bytes(b"img")
    (mount / "assets/light0.png").write_bytes(b"img")
    assert "has no .import" in told(game)
    (mount / "assets/wall.jpg.import").write_text("[params]\ncompress/mode=0\ncompress/high_quality=false\ncompress/normal_map=0\nmipmaps/generate=false\n")
    (mount / "assets/wall_nor_gl.jpg.import").write_text("[params]\ncompress/mode=2\ncompress/high_quality=false\ncompress/normal_map=1\nmipmaps/generate=true\n")
    (mount / "assets/light0.png.import").write_text("[params]\ncompress/mode=0\ncompress/high_quality=false\ncompress/normal_map=0\nmipmaps/generate=false\n")
    assert "compress/mode" in told(game)
    (mount / "assets/wall.jpg.import").write_text("[params]\ncompress/mode=2\ncompress/high_quality=false\ncompress/normal_map=0\nmipmaps/generate=true\n")
    assert told(game) is None
print("PASS packed pictures: never, still, changed, new, gone, and mounted places")
