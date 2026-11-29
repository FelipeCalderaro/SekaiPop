#!/usr/bin/env python3
"""Copy Wallpaper Engine workshop items out of Steam into the wallpaper folder.

    wallpaper-engine-extract.py                list installed items (id, type, title)
    wallpaper-engine-extract.py <id|url|dir>…  extract them to ~/Pictures/Wallpapers
    wallpaper-engine-extract.py --out DIR …    extract somewhere else
    wallpaper-engine-extract.py --selftest     run the built-in check

Video items are copied as-is (the shell plays them like any video). Scene items
are unpacked (scene.pkg) and their largest texture is saved as a picture, or an
mp4 if the texture is a video. Web/other items, and scenes whose texture can't be
read, get the item's preview (often an animated gif) instead. Needs ImageMagick
for DXT/raw textures. Existing files are never overwritten.
"""
import json, os, re, shutil, struct, subprocess, sys, tempfile
from pathlib import Path

APP = "431960"
HOME = Path.home()
STEAM_ROOTS = [HOME / ".local/share/Steam", HOME / ".steam/steam",
               HOME / ".var/app/com.valvesoftware.Steam/.local/share/Steam"]


def libraries():
    seen = []
    for root in STEAM_ROOTS:
        vdf = root / "steamapps/libraryfolders.vdf"
        paths = [root]
        if vdf.is_file():
            paths += [Path(p.replace("\\\\", "\\")) for p in re.findall(r'"path"\s+"([^"]+)"', vdf.read_text(errors="replace"))]
        for p in paths:
            if p.is_dir() and p.resolve() not in seen:
                seen.append(p.resolve())
    return seen


def items():
    """id -> item folder, for every workshop item and Wallpaper Engine project."""
    found = {}
    for lib in libraries():
        dirs = [lib / "steamapps/workshop/content" / APP]
        dirs += list((lib / "steamapps/common/wallpaper_engine/projects").glob("*"))
        for d in dirs:
            if d.is_dir():
                for it in d.iterdir():
                    if (it / "project.json").is_file():
                        found.setdefault(it.name, it)
    return found


def project(folder):
    try:
        return json.loads((folder / "project.json").read_text(encoding="utf-8-sig", errors="replace"))
    except ValueError:
        return {}


# ===== scene.pkg =====
def read_str(b, i):
    n = struct.unpack_from("<I", b, i)[0]
    return b[i + 4:i + 4 + n].decode("utf-8", "replace"), i + 4 + n


def unpack_pkg(data):
    """name -> bytes. Layout: str version, u32 count, count * (str name, u32 offset, u32 size), data."""
    _, i = read_str(data, 0)
    count = struct.unpack_from("<I", data, i)[0]; i += 4
    entries = []
    for _ in range(count):
        name, i = read_str(data, i)
        off, size = struct.unpack_from("<II", data, i); i += 8
        entries.append((name, off, size))
    return {name: data[i + off:i + off + size] for name, off, size in entries}


# ===== .tex =====
def lz4_block(src, size):
    dst = bytearray(); i = 0
    while i < len(src):
        tok = src[i]; i += 1
        n = tok >> 4
        if n == 15:
            while True:
                b = src[i]; i += 1; n += b
                if b != 255: break
        dst += src[i:i + n]; i += n
        if i >= len(src): break
        off = src[i] | src[i + 1] << 8; i += 2
        m = tok & 15
        if m == 15:
            while True:
                b = src[i]; i += 1; m += b
                if b != 255: break
        start = len(dst) - off
        for k in range(m + 4):
            dst.append(dst[start + k])
    return bytes(dst[:size])


def magic_ext(b):
    if b[:8] == b"\x89PNG\r\n\x1a\n": return "png"
    if b[:3] == b"\xff\xd8\xff": return "jpg"
    if b[:4] == b"GIF8": return "gif"
    if b[4:8] == b"ftyp": return "mp4"
    if b[:4] == b"RIFF" and b[8:12] == b"WEBP": return "webp"
    return None


def dds(fourcc, w, h, data):
    return struct.pack("<4s7I44x2I4s5I5I", b"DDS ", 124, 0x81007, h, w, len(data), 0, 0,
                       32, 4, fourcc, 0, 0, 0, 0, 0, 0x1000, 0, 0, 0, 0) + data


def parse_tex(b):
    """-> (kind, payload, img_w, img_h, mip_w, mip_h); kind = file ext, 'dxt1/3/5' or 'rgba'."""
    if not b.startswith(b"TEXV"): return None
    i = 18  # "TEXV0005\0TEXI0001\0"
    fmt, _flags, _tw, _th, iw, ih, _ = struct.unpack_from("<7i", b, i); i += 28
    ver = int(b[i + 4:i + 8]); i += 9  # "TEXB000N\0"
    nimg = struct.unpack_from("<i", b, i)[0]; i += 4
    fif = -1
    if ver >= 3: fif = struct.unpack_from("<i", b, i)[0]; i += 4
    if ver >= 4: i += 4  # is-mp4 flag; the bytes' magic tells us anyway
    if nimg < 1: return None
    _mips, mw, mh = struct.unpack_from("<3i", b, i); i += 12  # first image, first (largest) mipmap
    lz4, raw = 0, 0
    if ver >= 2: lz4, raw = struct.unpack_from("<2i", b, i); i += 8
    n = struct.unpack_from("<i", b, i)[0]; i += 4
    data = b[i:i + n]
    if lz4: data = lz4_block(data, raw)
    if fif != -1 or magic_ext(data):
        ext = magic_ext(data)
        return (ext, data, iw, ih, mw, mh) if ext else None
    kind = {0: "rgba", 4: "dxt5", 6: "dxt3", 7: "dxt1"}.get(fmt)
    return (kind, data, iw, ih, mw, mh) if kind else None


def save_tex(tex, out_base):
    """Write a parsed texture; returns the file written or None."""
    kind, data, iw, ih, mw, mh = tex
    if kind not in ("rgba", "dxt1", "dxt3", "dxt5"):
        out = out_base.with_suffix("." + kind)
        out.write_bytes(data)
        return out
    tool = shutil.which("magick") or shutil.which("convert")
    if not tool: return None
    out = out_base.with_suffix(".png")
    with tempfile.NamedTemporaryFile(suffix=".dds" if kind != "rgba" else ".rgba") as t:
        t.write(dds(kind.upper().encode(), mw, mh, data) if kind != "rgba" else data); t.flush()
        src = [t.name] if kind != "rgba" else ["-size", f"{mw}x{mh}", "-depth", "8", "rgba:" + t.name]
        crop = ["-crop", f"{min(iw, mw)}x{min(ih, mh)}+0+0", "+repage"] if iw and ih else []
        ok = subprocess.run([tool, *src, *crop, str(out)], capture_output=True).returncode == 0
    return out if ok and out.is_file() else None


def scene_textures(folder):
    files = {}
    pkg = folder / "scene.pkg"
    if pkg.is_file():
        files.update(unpack_pkg(pkg.read_bytes()))
    for f in folder.rglob("*.tex"):
        files.setdefault(str(f.relative_to(folder)), f.read_bytes())
    texs = [t for name, b in files.items() if name.endswith(".tex") and (t := parse_tex(b))]
    # ponytail: largest texture = the background, usually true; a scene that layers small
    # sprites over a solid colour gets its biggest sprite. Upgrade: read scene.json objects.
    return sorted(texs, key=lambda t: (t[0] == "mp4", t[2] * t[3]), reverse=True)


# ===== main =====
def safe(name):
    return re.sub(r'[\s/\\:*?"<>|\x00-\x1f]+', " ", name).strip()[:120] or "wallpaper"


def extract(folder, outdir):
    p = project(folder)
    kind = str(p.get("type", "")).lower()
    base = outdir / safe(p.get("title") or folder.name)
    if any(outdir.glob(glob_escape(base.name) + ".*")):
        return f"skip (exists): {base.name}"
    if kind == "video" and (folder / str(p.get("file", ""))).is_file():
        src = folder / p["file"]
        dst = base.with_suffix(src.suffix.lower())
        shutil.copy2(src, dst)
        return f"video -> {dst}"
    if kind == "scene":
        for tex in scene_textures(folder):
            out = save_tex(tex, base)
            if out: return f"scene -> {out}"
    prev = next((folder / n for n in [p.get("preview", "")] + ["preview.gif", "preview.jpg", "preview.png"]
                 if n and (folder / n).is_file()), None)
    if prev:
        dst = base.with_suffix(prev.suffix.lower())
        shutil.copy2(prev, dst)
        return f"{kind or 'item'} (preview only) -> {dst}"
    return f"nothing usable in {folder}"


def glob_escape(s):
    return re.sub(r"([*?\[])", r"[\1]", s)


def resolve(arg, known):
    if Path(arg).is_dir(): return Path(arg)
    m = re.search(r"(\d{6,})", arg)
    return known.get(m.group(1)) if m else known.get(arg)


def selftest():
    def pstr(s): s = s.encode(); return struct.pack("<I", len(s)) + s
    def pkg(files):
        hdr = pstr("PKGV0001") + struct.pack("<I", len(files)); off = 0; body = b""
        for n, b in files.items():
            hdr += pstr(n) + struct.pack("<II", off, len(b)); off += len(b); body += b
        return hdr + body
    def tex(fmt, iw, ih, mw, mh, data, fif=-1, lz4=None):
        b = b"TEXV0005\0TEXI0001\0" + struct.pack("<7i", fmt, 0, mw, mh, iw, ih, 0)
        b += b"TEXB0003\0" + struct.pack("<ii", 1, fif) + struct.pack("<3i", 1, mw, mh)
        payload = lz4 if lz4 is not None else data
        return b + struct.pack("<2i", 1 if lz4 is not None else 0, len(data)) + struct.pack("<i", len(payload)) + payload

    # lz4: literals "abcd", then match off=4 len=8 -> "abcdabcdabcd", then last literal "!"
    assert lz4_block(bytes([0x44]) + b"abcd" + bytes([4, 0]) + bytes([0x10]) + b"!", 13) == b"abcdabcdabcd!"
    files = unpack_pkg(pkg({"a.tex": b"one", "b/c.json": b"two"}))
    assert files == {"a.tex": b"one", "b/c.json": b"two"}
    png = b"\x89PNG\r\n\x1a\n" + b"x" * 20
    t = parse_tex(tex(0, 3, 2, 4, 4, png, fif=13))
    assert t[:2] == ("png", png) and t[2:] == (3, 2, 4, 4)
    lit = b"\x89PNG\r\n\x1a\nzz"
    assert parse_tex(tex(0, 1, 1, 1, 1, lit, fif=13, lz4=bytes([0xA0]) + lit))[1] == lit
    with tempfile.TemporaryDirectory() as d:
        d = Path(d)
        if shutil.which("magick"):
            rgba = bytes([255, 0, 0, 255]) * 16  # 4x4 red, real image 3x2
            out = save_tex(parse_tex(tex(0, 3, 2, 4, 4, rgba)), d / "r")
            dims = subprocess.run(["magick", "identify", "-format", "%wx%h", str(out)], capture_output=True, text=True).stdout
            assert dims == "3x2", dims
            dxt1 = struct.pack("<HHI", 0xF800, 0xF800, 0)  # one 4x4 red block
            assert save_tex(parse_tex(tex(7, 4, 4, 4, 4, dxt1)), d / "x")
        item = d / "item"; item.mkdir()
        (item / "project.json").write_text(json.dumps({"type": "Scene", "title": "My: Scene"}))
        (item / "scene.pkg").write_bytes(pkg({"materials/bg.tex": tex(0, 8, 8, 8, 8, png, fif=13),
                                              "materials/s.tex": tex(0, 2, 2, 2, 2, png, fif=13)}))
        out = d / "out"; out.mkdir()
        assert extract(item, out).endswith("My Scene.png") and (out / "My Scene.png").read_bytes() == png
        assert extract(item, out).startswith("skip")
    print("selftest ok")


def main(argv):
    if argv[:1] == ["--selftest"]:
        return selftest()
    outdir = HOME / "Pictures/Wallpapers"
    if argv[:1] == ["--out"]:
        outdir, argv = Path(argv[1]).expanduser(), argv[2:]
    known = items()
    if not argv:
        if not known:
            print("No Wallpaper Engine items found. Install Wallpaper Engine in Steam and subscribe to some.")
        for i, f in sorted(known.items()):
            p = project(f)
            print(f"{i}\t{str(p.get('type', '?')).lower()}\t{p.get('title', '')}")
        return
    outdir.mkdir(parents=True, exist_ok=True)
    for a in argv:
        f = resolve(a, known)
        print(f"{a}: " + (extract(f, outdir) if f else "not found (not subscribed / not downloaded yet?)"))


if __name__ == "__main__":
    main(sys.argv[1:])
