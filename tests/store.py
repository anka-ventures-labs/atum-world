"""Data that goes into a store and comes back, and everything that must not: python3 tests/store.py"""
import hashlib
import io
import json
import lzma
import os
import shutil
import sys
import tarfile
import tempfile
from contextlib import redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
from tools.play import store  # noqa: E402


def say(*words):
    with redirect_stdout(io.StringIO()) as out: code = store.main([str(w) for w in words])
    return code, out.getvalue()


def refused(words, *call):
    try: say(*call)
    except (store.Trouble, OSError, tarfile.TarError, lzma.LZMAError) as wrong: assert words in str(wrong), (words, str(wrong))
    else: raise AssertionError(f"{call[0]} was not refused: {words}")


def tree(at): return {p.relative_to(at).as_posix(): p.read_bytes() for p in sorted(at.rglob("*")) if p.is_file()}


def sums(rows): return hashlib.sha256("".join(f"{hashlib.sha256(body).hexdigest()}  {name}\n" for name, body, _ in sorted(rows)).encode()).hexdigest()


def forged(shelf, book, entries, **more):
    """A pack that says it is right, with whatever inside."""
    data = io.BytesIO()
    with lzma.open(data, "wb") as z, tarfile.open(fileobj=z, mode="w") as tar:
        for name, body, kind in entries:
            one = tarfile.TarInfo(name)
            one.type, one.size, one.linkname = kind, len(body) if kind == tarfile.REGTYPE else 0, body.decode() if kind != tarfile.REGTYPE else ""
            tar.addfile(one, io.BytesIO(body))
    raw = data.getvalue()
    sha = hashlib.sha256(raw).hexdigest()
    file = f"bad-{sha[:12]}.tar.xz"
    (shelf / file).write_bytes(raw)
    book.write_text(json.dumps({"version": 1, "packs": {"bad": {"file": file, "bytes": len(raw), "sha256": sha, "contents": sums(entries), "files": len(entries), "size": sum(len(e[1]) for e in entries), "holds": ["data/one"], "leave": [], **more}}}))


with tempfile.TemporaryDirectory() as t:
    t = Path(t)
    here, there, shelf = t / "here", t / "there", t / "My Drive ü"
    for at in (here / "data/one/deep", here / "sources", there, shelf): at.mkdir(parents=True)
    dice = os.urandom(200_000)
    (here / "data/one/ground.bin").write_bytes(dice)
    (here / "data/one/deep/ö name.json").write_text("{}")
    (here / "data/one/empty").write_bytes(b"")
    (here / "data/one/big.npz").write_bytes(b"made again by a tool")
    (here / "data/one/.DS_Store").write_bytes(b"where a window stood")
    (here / "sources/map.osm").write_text("<osm/>" * 9000)
    book = here / "store.json"
    os.environ.pop("ATUM_STORE", None)
    refused("Which store", "put", book, "one", "data/one")
    refused("not there", "put", book, "one", "data/one", "--store", t / "unplugged")
    code, said = say("put", book, "one", "data/one", "sources/map.osm", "--leave", "data/one/*.npz", "--store", shelf)
    text = book.read_text()
    assert code == 0 and "4 files" in said and str(t) not in text and "Drive" not in text, (said, text)
    assert say("check", book) == (0, "one: there\n")
    # Once more is no work and no second file.
    assert "already" in say("put", book, "one", "data/one", "sources/map.osm", "--leave", "data/one/*.npz", "--store", shelf)[1] and len(list(shelf.iterdir())) == 1 and book.read_text() == text
    pack = json.loads(text)["packs"]["one"]
    assert pack["bytes"] < pack["size"] and pack["file"].startswith("one-")

    # Somebody else's copy of the place has the list only.
    other = there / "store.json"
    shutil.copy(book, other)
    assert say("check", other) == (1, "one: not here\n")
    os.environ["ATUM_STORE"] = str(shelf)
    assert say("get", other) == (0, "one: 4 files brought\n") and say("get", other) == (0, "one: there\n") and say("check", other)[0] == 0
    want = tree(here)
    for name in ("data/one/big.npz", "data/one/.DS_Store"): want.pop(name)
    assert tree(there) == want, "other bytes came back"
    # A part that is missing comes back, and what is in no pack stays.
    (there / "data/one/empty").unlink()
    (there / "sources/mine.txt").write_text("mine")
    assert say("get", other)[1] == "one: 1 files brought\n" and (there / "sources/mine.txt").read_text() == "mine"
    # The same in a folder that the pack holds: it stays, and nobody says that all is as in the list.
    (there / "data/one/mine.txt").write_text("mine")
    assert say("get", other) == (0, "one: there. 1 more here are in no pack\n") and (there / "data/one/mine.txt").exists() and say("check", other)[0] == 1
    (there / "data/one/mine.txt").unlink()
    refused("no list", "get", there / "sotre.json")
    refused("no list", "check", there / "sotre.json")
    # Work of one's own is not written over by chance.
    (there / "data/one/ground.bin").write_bytes(b"better")
    (there / "data/one/empty").unlink()
    assert say("check", other) == (1, "one: not as in the list, or there is more\n")
    refused("Keep yours", "get", other)
    assert (there / "data/one/ground.bin").read_bytes() == b"better" and not (there / "data/one/empty").exists(), "half of it was written"
    assert say("get", other, "--over")[1] == "one: 2 files brought\n" and (there / "data/one/ground.bin").read_bytes() == dice

    # A new state gets a file of its own. The older list still finds what it names.
    (here / "data/one/ground.bin").write_bytes(dice[::-1])
    say("put", book, "one", "data/one", "sources/map.osm", "--leave", "data/one/*.npz")
    assert len(list(shelf.iterdir())) == 2 and say("get", other)[0] == 0
    # A damaged one, one that is cut short, and one that is gone.
    now = shelf / json.loads(book.read_text())["packs"]["one"]["file"]
    good = now.read_bytes()
    shutil.copy(book, other)
    for bad in (good[:-1] + bytes([good[-1] ^ 1]), good[:1000], good + b"more"):
        now.write_bytes(bad)
        refused("not the file of the list", "get", other, "--over")
    assert (there / "data/one/ground.bin").read_bytes() == dice
    # And put lays it down whole again.
    assert "already" not in say("put", book, "one", "data/one", "sources/map.osm", "--leave", "data/one/*.npz")[1] and now.read_bytes() == good
    now.unlink()
    refused("has no one-", "get", other, "--over")
    refused("lists no two", "get", other, "two")
    refused("a folder", "put", book, "one", "data/one", "--store", "https://example.org/x")

    # Packs that lie: out of the place, beside what was named, links, too large, twice.
    file = tarfile.REGTYPE
    for entries in ([("../out", b"x", file)], [("/tmp/out", b"x", file)], [("data/two/x", b"x", file)], [("data/one/../../out", b"x", file)], [("data/one/x", b"/etc/passwd", tarfile.SYMTYPE)],
                    [("data/one/x", b"1", file), ("data/one/x", b"2", file)],
                    # A Mac has one place for both, and nothing lies in a file.
                    [("data/one/A", b"1", file), ("data/one/a", b"2", file)], [("data/one/D/x", b"1", file), ("data/one/d/y", b"2", file)], [("data/one/x", b"1", file), ("data/one/x/y", b"2", file)],
                    [("data/one/\u00f6", b"1", file), ("data/one/o\u0308", b"2", file)]):
        forged(shelf, other, entries)
        before = tree(there)
        try: say("get", other, "--over")
        except store.Trouble: pass
        else: raise AssertionError(f"{entries[0][0]} was taken")
        assert tree(there) == before and not (t / "out").exists(), entries[0][0]
    # What the list says and what is inside differ: left out, too many, too few, too large, too small, other bytes.
    two = [("data/one/x", b"xx", file), ("data/one/y.npz", b"yy", file)]
    for wrong in ({"leave": ["*.npz"]}, {"files": 1}, {"files": 3}, {"size": 3}, {"size": 5}, {"contents": "0"}):
        forged(shelf, other, two, **wrong)
        before = tree(there)
        try: say("get", other, "--over")
        except store.Trouble: pass
        else: raise AssertionError(f"{wrong} was taken")
        assert tree(there) == before, wrong
    for wrong in ({"file": "../../x.tar.xz"}, {"holds": ["../here"]}, {"holds": ["/"]}):
        forged(shelf, other, [("data/one/x", b"x", file)], **wrong)
        refused("no ", "get", other)
    # Somebody saves a file while the pack is on its way.
    forged(shelf, other, [("data/one/late", b"theirs", file)])
    real, late = os.link, there / "data/one/late"

    def saved(a, b, **more):
        late.write_text("mine")
        return real(a, b, **more)
    os.link = saved
    try: refused("meanwhile", "get", other)
    finally: os.link = real
    assert late.read_text() == "mine", "what somebody saved is gone"
    late.unlink()

    # A disk that knows no second name for a file.
    def none(a, b, **more): raise OSError("not supported")
    os.link = none
    try: assert say("get", other)[0] == 0 and late.read_bytes() == b"theirs"
    finally: os.link = real
    # It is full in the middle of a file: half of it goes again. What somebody has laid there meanwhile does not.
    copy = shutil.copyfileobj
    for theirs in (False, True):
        if late.exists(): late.unlink()

        def full(data, out, *more):
            # Only the last step writes into a file it has opened by number.
            if not isinstance(out.name, int): return copy(data, out, *more)
            out.write(data.read(1))
            if theirs:
                (there / "aside").write_text("mine")
                os.replace(there / "aside", late)
            raise OSError("the disk is full")
        os.link, shutil.copyfileobj = none, full
        try: refused("is full", "get", other)
        finally: os.link, shutil.copyfileobj = real, copy
        assert late.exists() == theirs and (not theirs or late.read_text() == "mine"), theirs
    late.unlink()
    # A link takes the place of a folder in the last moment.
    look = store.inside

    def swapped(home, path):
        shutil.rmtree(there / "data/one")
        (there / "data/one").symlink_to(t / "elsewhere")
        return look(home, path)
    (t / "elsewhere").mkdir()
    store.inside = swapped
    try: refused("is a link", "get", other)
    finally: store.inside = look
    assert not list((t / "elsewhere").iterdir()), "written through a link that came late"
    (there / "data/one").unlink()
    (there / "data/one").mkdir()
    (t / "list.json").symlink_to(other)
    refused("is a link", "get", t / "list.json")

    # What stays out: a folder with all that is in it. And the list has to be right although the files are.
    forged(shelf, other, [("data/one/ignored/note", b"x", file)], leave=["data/one/ignored"])
    refused("does not belong", "get", other)
    forged(shelf, other, [("data/one/x", b"x", file)])
    assert say("get", other)[0] == 0 and say("check", other)[0] == 0
    for wrong in ({"files": 2}, {"size": 2}):
        forged(shelf, other, [("data/one/x", b"x", file)], **wrong)
        assert say("check", other)[0] == 1
        refused("what the list says", "get", other)
    (there / "data/one/x").unlink()

    # A folder here that leads elsewhere, in the place or out of it.
    (there / "data/two").mkdir()
    shutil.rmtree(there / "data/one")
    (there / "data/one").symlink_to(there / "data/two")
    refused("link", "get", other, "--over")
    assert not list((there / "data/two").iterdir()), "written through a link"
    forged(shelf, other, [("data/one/x", b"x", file)])
    shutil.rmtree(there / "data")
    (t / "elsewhere/one").mkdir()
    (there / "data").symlink_to(t / "elsewhere")
    refused("link", "get", other)
    assert not (t / "elsewhere/one/x").exists() and not list(there.glob(".store*")), "something was left behind"
    (here / "data/one/way").symlink_to("/etc")
    refused("is a link", "put", book, "one", "data/one")
    (here / "data/one/way").unlink()
    (t / "elsewhere/one/secret").write_text("not of this place")
    (here / "way").symlink_to(t / "elsewhere")
    refused("is a link", "put", book, "one", "way/one")

    # Names that are free to guess lead nowhere.
    precious = t / "precious"
    precious.write_text("keep")
    (here / "store.json.new").symlink_to(precious)
    (here / "data/one/ground.bin").write_bytes(b"third")
    say("put", book, "one", "data/one")
    new = json.loads(book.read_text())["packs"]["one"]["file"]
    (shelf / new).unlink()
    (shelf / (new + ".part")).symlink_to(precious)
    say("put", book, "one", "data/one")
    assert precious.read_text() == "keep" and not book.is_symlink() and not (shelf / new).is_symlink(), "a link was followed"
    # A file that is another one for the moment in which it is packed, and then as before.
    ground, whole = here / "data/one/ground.bin", Path.read_bytes
    Path.read_bytes = lambda at: b"other" if at.resolve() == ground.resolve() else whole(at)
    before = book.read_text()
    (here / "data/one/ground.bin").write_bytes(b"fourth")
    try: refused("changed the files", "put", book, "one", "data/one")
    finally: Path.read_bytes = whole
    # And one that changes while a slow drive takes the pack.
    slow = store.publish

    def later(at, fill):
        slow(at, fill)
        ground.write_bytes(b"fifth")
    store.publish = later
    try: refused("changed the files", "put", book, "one", "data/one")
    finally: store.publish = slow
    (here / "data/one/a\\b").write_text("x")
    refused("no path", "put", book, "one", "data/one")
    assert book.read_text() == before and not list(shelf.glob(".coming*")) and not list(here.glob(".coming*")), "half a pack was listed"

    # --- Offline, local cache, and mirror (folder or https:// address) ---
    import urllib.error
    import urllib.request

    offline_src, offline_dst = t / "off_src", t / "off_dst"
    mirror_dir, empty_mirror, cache_dir, empty_store = t / "mirror_dir", t / "empty_mirror", t / "cache_dir", t / "empty_store"
    for d in (offline_src / "data/pack", offline_dst, mirror_dir, empty_mirror, cache_dir, empty_store):
        d.mkdir(parents=True)
    payload = b"offline-mirror-bytes-" * 1000
    (offline_src / "data/pack/a.bin").write_bytes(payload)
    off_book = offline_src / "store.json"
    os.environ.pop("ATUM_STORE", None)
    os.environ.pop("ATUM_STORE_MIRROR", None)
    os.environ.pop("ATUM_STORE_CACHE", None)
    os.environ.pop("ATUM_OFFLINE", None)
    assert say("put", off_book, "asset", "data/pack", "--store", mirror_dir)[0] == 0
    off_pack = json.loads(off_book.read_text())["packs"]["asset"]
    pack_bytes = (mirror_dir / off_pack["file"]).read_bytes()

    dst_book = offline_dst / "store.json"
    book_with_url = json.loads(off_book.read_text())
    book_with_url["store"] = "https://store.example.invalid/packs"
    dst_book.write_text(json.dumps(book_with_url, indent=1) + "\n")

    # 1. Offline works from a local mirror folder with no network access.
    real_urlopen = urllib.request.urlopen

    def no_network(*args, **kwargs):
        raise AssertionError("network was called in offline mode")

    urllib.request.urlopen = no_network
    try:
        assert say("get", dst_book, "--offline", "--mirror", mirror_dir, "--cache", cache_dir)[0] == 0
        assert (offline_dst / "data/pack/a.bin").read_bytes() == payload
        assert (cache_dir / off_pack["file"]).is_file(), "cache was not populated"
        # Already unpacked on the machine: --offline succeeds even with no mirror and empty cache.
        assert say("get", dst_book, "--offline", "--cache", t / "blank_cache") == (0, "asset: there\n")
        # Delete unpacked file -> --offline brings it back from local cache alone.
        (offline_dst / "data/pack/a.bin").unlink()
        assert say("get", dst_book, "--offline", "--cache", cache_dir)[1] == "asset: 1 files brought\n"
        assert (offline_dst / "data/pack/a.bin").read_bytes() == payload
        # Offline with file missing from cache and local mirror -> clear error naming what was checked.
        (offline_dst / "data/pack/a.bin").unlink()
        refused("not on this machine", "get", dst_book, "--offline", "--mirror", empty_mirror, "--cache", t / "blank_cache")
        refused("--offline forbids network", "get", dst_book, "--offline", "--mirror", empty_mirror, "--cache", t / "blank_cache")
        # Fault: wrong hash in local mirror folder MUST fail even when a valid store exists!
        bad_mirror = t / "bad_mirror"
        bad_mirror.mkdir()
        (bad_mirror / off_pack["file"]).write_bytes(pack_bytes[:-1] + bytes([pack_bytes[-1] ^ 0xFF]))
        refused("not the file of the list", "get", dst_book, "--mirror", bad_mirror, "--store", mirror_dir, "--cache", t / "blank_cache")
        assert not (offline_dst / "data/pack/a.bin").exists()
        # Fault: wrong hash in local cache MUST fail!
        bad_cache = t / "bad_cache"
        bad_cache.mkdir()
        (bad_cache / off_pack["file"]).write_bytes(pack_bytes[:-1] + bytes([pack_bytes[-1] ^ 0x55]))
        refused("not the file of the list", "get", dst_book, "--offline", "--cache", bad_cache)
    finally:
        urllib.request.urlopen = real_urlopen

    # 2. Mirror https:// address (and fallback + wrong hash + missing from both).
    class FakeReply(io.BytesIO):
        def __init__(self, url, data):
            super().__init__(data)
            self._url = url

        def geturl(self):
            return self._url

        def __enter__(self):
            return self

        def __exit__(self, *a):
            self.close()

    remote_files = {}

    def fake_urlopen(req, timeout=60):
        url = req.full_url if hasattr(req, "full_url") else str(req)
        if url in remote_files:
            return FakeReply(url, remote_files[url])
        raise urllib.error.HTTPError(url, 404, "Not Found", {}, None)

    urllib.request.urlopen = fake_urlopen
    try:
        mirror_url = "https://mirror.example.invalid/packs"
        store_url = "https://store.example.invalid/packs"
        # Plain http:// mirror is refused.
        refused("must use https://", "get", dst_book, "--mirror", "http://mirror.example.invalid/packs", "--cache", t / "blank_cache")
        # Missing from both mirror and store -> clear message naming both.
        try:
            say("get", dst_book, "--mirror", mirror_url, "--cache", t / "blank_cache")
        except store.Trouble as err:
            msg = str(err)
            assert "mirror.example.invalid" in msg and "store.example.invalid" in msg, msg
        else:
            raise AssertionError("missing from both mirror and store was not refused")
        # Fault: wrong hash on https:// mirror MUST fail even if origin store has good bytes!
        remote_files[f"{mirror_url}/{off_pack['file']}"] = pack_bytes[:-1] + bytes([pack_bytes[-1] ^ 0xAA])
        remote_files[f"{store_url}/{off_pack['file']}"] = pack_bytes
        refused("not the file of the list", "get", dst_book, "--mirror", mirror_url, "--cache", t / "blank_cache")
        # Valid https:// mirror serves pack and populates cache for later offline use.
        remote_files[f"{mirror_url}/{off_pack['file']}"] = pack_bytes
        del remote_files[f"{store_url}/{off_pack['file']}"]
        net_cache = t / "net_cache"
        assert say("get", dst_book, "--mirror", mirror_url, "--cache", net_cache)[1] == "asset: 1 files brought\n"
        assert (offline_dst / "data/pack/a.bin").read_bytes() == payload
        assert (net_cache / off_pack["file"]).is_file()
        # 404 on mirror falls back cleanly to store.
        (offline_dst / "data/pack/a.bin").unlink()
        del remote_files[f"{mirror_url}/{off_pack['file']}"]
        remote_files[f"{store_url}/{off_pack['file']}"] = pack_bytes
        assert say("get", dst_book, "--mirror", mirror_url, "--cache", t / "blank_cache2")[1] == "asset: 1 files brought\n"
        assert (offline_dst / "data/pack/a.bin").read_bytes() == payload
    finally:
        urllib.request.urlopen = real_urlopen

    # Now verify offline succeeds using net_cache populated by the https:// mirror run above.
    (offline_dst / "data/pack/a.bin").unlink()
    os.environ["ATUM_OFFLINE"] = "1"
    os.environ["ATUM_STORE_CACHE"] = str(net_cache)
    try:
        assert say("get", dst_book)[1] == "asset: 1 files brought\n"
        assert (offline_dst / "data/pack/a.bin").read_bytes() == payload
    finally:
        os.environ.pop("ATUM_OFFLINE", None)
        os.environ.pop("ATUM_STORE_CACHE", None)

print("PASS a store: there and back, other states, damage, lies, links, offline and mirrors")
