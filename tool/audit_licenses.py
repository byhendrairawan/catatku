#!/usr/bin/env python3
"""Audit lisensi paket Dart/Flutter.

Membaca .dart_tool/package_config.json dan pubspec.lock (jalankan
`flutter pub get` dulu), menebak jenis lisensi dari berkas LICENSE tiap paket,
lalu menulis docs/lisensi-dependensi.md. Keluar dengan kode 1 bila ada paket
berlisensi copyleft kuat (GPL/AGPL/LGPL) atau tanpa berkas lisensi, supaya bisa
dipakai di CI.

Pemakaian: python3 tool/audit_licenses.py [--check]
  --check  hanya memeriksa, tidak menulis berkas.
"""
import json
import os
import re
import sys
from urllib.parse import unquote, urlparse

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "docs", "lisensi-dependensi.md")
# Paket SDK Flutter tanpa berkas LICENSE sendiri (tercakup lisensi Flutter, BSD-3).
SDK = {"flutter", "flutter_test", "flutter_localizations", "flutter_web_plugins",
       "sky_engine", "flutter_driver", "integration_test"}
ALLOWED = {"MIT", "BSD-2-Clause", "BSD-3-Clause", "Apache-2.0", "MPL-2.0",
           "Zlib", "ISC", "Unlicense"}


def classify(text):
    head = text[:4000]
    up = head.upper()
    # MPL menyebut lisensi GNU di bagian "Secondary License", jadi diperiksa dulu.
    if "MOZILLA PUBLIC LICENSE" in up:
        return "MPL-2.0"
    if "GNU AFFERO" in up:
        return "AGPL-3.0"
    if "GNU LESSER" in up:
        return "LGPL"
    if "GNU GENERAL PUBLIC" in up:
        return "GPL"
    if "APACHE LICENSE" in up:
        return "Apache-2.0"
    if "REDISTRIBUTION AND USE" in up:
        return "BSD-3-Clause" if re.search(r"NEITHER THE NAME|NAMES OF ITS", up) else "BSD-2-Clause"
    if "PERMISSION IS HEREBY GRANTED" in up:
        return "MIT"
    if "PERMISSION TO USE, COPY, MODIFY, AND/OR DISTRIBUTE" in up:
        return "ISC"
    if "THIS SOFTWARE IS PROVIDED 'AS-IS'" in up:
        return "Zlib"
    if "UNLICENSE" in up or "PUBLIC DOMAIN" in up:
        return "Unlicense"
    return "Lainnya"


def lock_info():
    deps = {}
    name = None
    for line in open(os.path.join(ROOT, "pubspec.lock"), encoding="utf-8"):
        m = re.match(r"^  ([a-z0-9_]+):$", line)
        if m:
            name = m.group(1)
            deps[name] = {}
            continue
        m = re.match(r"^    (dependency|version): \"?([^\"]+)\"?$", line.rstrip())
        if m and name:
            deps[name][m.group(1)] = m.group(2)
    return deps


def main():
    check = "--check" in sys.argv
    cfg = json.load(open(os.path.join(ROOT, ".dart_tool", "package_config.json")))
    lock = lock_info()
    rows, bad = [], []
    for p in cfg["packages"]:
        name = p["name"]
        if name == "catatku":
            continue
        uri = p["rootUri"]
        root = unquote(urlparse(uri).path) if uri.startswith("file:") else os.path.join(ROOT, ".dart_tool", uri)
        lic = None
        for f in ("LICENSE", "LICENSE.md", "LICENSE.txt", "COPYING"):
            fp = os.path.join(root, f)
            if os.path.exists(fp):
                lic = classify(open(fp, encoding="utf-8", errors="ignore").read())
                break
        if lic is None:
            lic = "BSD-3-Clause (SDK Flutter)" if name in SDK else "TIDAK ADA"
        info = lock.get(name, {})
        kind = info.get("dependency", "sdk").replace('"', "")
        rows.append((kind, name, info.get("version", "-"), lic))
        if lic.split(" ")[0] not in ALLOWED:
            bad.append(f"{name}: {lic}")

    order = {"direct main": 0, "direct dev": 1, "transitive": 2}
    rows.sort(key=lambda r: (order.get(r[0], 3), r[1]))
    counts = {}
    for r in rows:
        k = r[3].split(" ")[0]
        counts[k] = counts.get(k, 0) + 1

    if not check:
        with open(OUT, "w", encoding="utf-8") as f:
            f.write("# Lisensi dependensi\n\n")
            f.write("Dibuat otomatis oleh `python3 tool/audit_licenses.py` dari `pubspec.lock`. "
                    "Jangan diubah manual.\n\n")
            f.write("Ringkasan: " + ", ".join(f"{k} {v}" for k, v in sorted(counts.items())) + ".\n\n")
            f.write("| Jenis | Paket | Versi | Lisensi |\n|---|---|---|---|\n")
            for kind, name, ver, lic in rows:
                f.write(f"| {kind} | [{name}](https://pub.dev/packages/{name}) | {ver} | {lic} |\n")
        print(f"Ditulis: {os.path.relpath(OUT, ROOT)} ({len(rows)} paket)")
    print("Ringkasan:", counts)
    if bad:
        print("::error::Lisensi perlu ditinjau:\n  " + "\n  ".join(bad))
        sys.exit(1)


if __name__ == "__main__":
    main()
