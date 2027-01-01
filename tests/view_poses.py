"""Match actual capture records. A matching filename and image size are insufficient."""
from pathlib import Path
import json
import sys
from tempfile import TemporaryDirectory

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.play.compare_views import match_camera


def scene(folder, change=None):
    folder.mkdir(exist_ok=True)
    records = {}
    for name, size in (("roof", [3, 6]), ("steps", [8, 5])):
        Image.new("RGB", tuple(size)).save(folder / (name + ".png"))
        lab = dict(pixels=size, forward=[0, 0, -1], up=[0, 1, 0], fov_degrees=50.0,
                   eye_m=[1012., 1.63, -2200.])
        records[name] = dict(lab=lab, hour=18)
    if change:
        change(records)
    (folder / "metrics.json").write_text(json.dumps(records))


with TemporaryDirectory() as working:
    a, b = [Path(working) / tag for tag in ("a", "b")]
    scene(a)
    scene(b, lambda v: v["steps"]["lab"].update(eye_m=[1012.00001, 1.63, -2200.]))
    match_camera(a, b, {"steps", "roof"})
    for change in (lambda v: v.pop("steps"),
                   lambda v: v["steps"].update(hour=12),
                   lambda v: v["roof"]["lab"].update(eye_m=[1012.004, 1.63, -2200.]),
                   lambda v: v["roof"]["lab"].update(up=[-1, 0, 0]),
                   lambda v: v["steps"]["lab"].update(fov_degrees=55.0),
                   lambda v: v["roof"]["lab"].update(pixels=[6, 3]),
                   lambda v: v["steps"]["lab"].update(forward=[0, 1, 0]),
                   lambda v: v["roof"]["lab"].update(forward=[0, 0, float("nan")])):
        scene(b, change)
        try:
            match_camera(a, b, {"steps", "roof"})
        except ValueError:
            continue
        raise AssertionError("Camera mismatch undetected")
print("PASS portrait and landscape camera pairs, eight faults seen")
