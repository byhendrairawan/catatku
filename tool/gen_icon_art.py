#!/usr/bin/env python3
"""Membuat lib/core/icon_art.dart dari berkas SVG di assets/ikon, ikon-kertas,
ikon-jepang, dan ikon-jawa.

Ikon Celengin digambar sendiri pada bidang 48 x 48. SVG adalah sumbernya; bisa
dibuka dan diubah di Figma, Inkscape, atau editor teks. Setelah mengubah atau
menambah ikon, jalankan:

    python3 tool/gen_icon_art.py

Aturan gambar:
- Bentuk: rect, circle, ellipse, dan path; transform hanya rotate(a cx cy).
- Warna hanya dari COLORS di bawah. Dua di antaranya bukan warna tetap: "s"
  (bayangan) dan "d" (gelap) mengikuti warna kotak tempat ikon itu tampil.
- Isi dimulai dari putih; emas adalah aksen khas, seperti koin di logo.
- "#0F0F0F" (lipatan) adalah bayangan tipis di atas lapisan lain.
- assets/ikon memuat semua kunci. assets/ikon-kertas (origami),
  assets/ikon-jepang (benda Jepang), dan assets/ikon-jawa (benda Jawa) hanya memuat gambar yang berbeda di tema itu.
- Kunci baru juga perlu emoji di tool/gen_emoji.py.
"""
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
COLORS = {
    "#FFFFFF": "w", "#FFF": "w", "#D5DBEA": "s", "#454B7A": "d",
    "#FFC83D": "g", "#E9A319": "G", "#FF9A3C": "O", "#FF6B5C": "r",
    "#4CC48A": "l", "#7FD0FF": "k", "#A9643B": "b", "#FFB0C0": "p",
    "#2B3252": "n", "#0F0F0F": "h",
}
# Kunci lama yang gambarnya sama dengan ikon lain.
ALIAS = {"shop": "store", "quick": "bolt", "credit": "card", "camera2": "camera"}


def num(x):
    return f"{float(x):g}"


def ellipse(cx, cy, rx, ry):
    a = f"a{num(rx)} {num(ry)} 0 1 0"
    return f"M{num(cx - rx)} {num(cy)}{a} {num(2 * rx)} 0{a} {num(-2 * rx)} 0z"


def path_of(e, tag):
    f = lambda k: float(e.get(k, 0))
    if tag == "path":
        return " ".join(e.get("d").split())
    if tag == "circle":
        return ellipse(f("cx"), f("cy"), f("r"), f("r"))
    if tag == "ellipse":
        return ellipse(f("cx"), f("cy"), f("rx"), f("ry"))
    if tag == "rect":
        x, y, w, h = f("x"), f("y"), f("width"), f("height")
        r = min(f("rx"), w / 2, h / 2)
        if r == 0:
            return f"M{num(x)} {num(y)}h{num(w)}v{num(h)}h{num(-w)}z"
        a = f"a{num(r)} {num(r)} 0 0 1"
        n = num(r)
        return (f"M{num(x + r)} {num(y)}h{num(w - 2 * r)}{a} {n} {n}"
                f"v{num(h - 2 * r)}{a} -{n} {n}h{num(2 * r - w)}{a} -{n} -{n}"
                f"v{num(2 * r - h)}{a} {n} -{n}z")
    sys.exit(f"bentuk tidak didukung: {tag}")


def layers(file):
    out = []
    for e in ET.parse(file).getroot():
        tag = e.tag.split("}")[-1]
        stroke = e.get("stroke")
        color = (stroke or e.get("fill", "")).upper()
        if color not in COLORS:
            sys.exit(f"{file.name}: warna {color} tidak ada di palet ikon")
        rot = re.fullmatch(r"rotate\((\S+) (\S+) (\S+)\)", e.get("transform", ""))
        head = COLORS[color] + (num(e.get("stroke-width", 1)) if stroke else "")
        if rot:
            head += "@" + ",".join(num(v) for v in rot.groups())
        out.append(f"{head}|{path_of(e, tag)}")
    return ";".join(out)


def pack(folder):
    art = {f.stem: layers(f) for f in sorted((ROOT / "assets" / folder).glob("*.svg"))}
    for k, v in ALIAS.items():
        if v in art:
            art[k] = art[v]
    return art


def main():
    art = pack("ikon")
    out = ("// Dibuat otomatis oleh tool/gen_icon_art.py dari assets/ikon*/*.svg.\n"
           "// Jangan diedit manual.\n")
    for name, doc, icons in (
        ("appIcons",
         "/// Gambar tiap ikon: lapisan dipisah titik koma, masing-masing berisi\n"
         "/// warna, tebal garis (bila garis), putaran, lalu jalur SVG.", art),
        ("kertasIcons", "/// Gambar khas paket guntingan kertas: lipatan origami.",
         pack("ikon-kertas")),
        ("jepangIcons", "/// Gambar khas paket cetak kayu: benda-benda Jepang.",
         pack("ikon-jepang")),
        ("jawaIcons", "/// Gambar khas paket batik: benda-benda Jawa.",
         pack("ikon-jawa")),
    ):
        if extra := icons.keys() - art.keys():
            sys.exit(f"{name}: {extra} tidak ada di assets/ikon")
        out += f"\n{doc}\nconst {name} = <String, String>{{\n"
        out += "".join(f"  '{k}':\n      '{v}',\n" for k, v in sorted(icons.items()))
        out += "};\n"
        print(name, len(icons))
    (ROOT / "lib/core/icon_art.dart").write_text(out)


if __name__ == "__main__":
    main()
