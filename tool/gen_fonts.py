# Membuat huruf isi (Figtree, empat ketebalan) dan huruf judul tiap tema (satu ketebalan),
# hanya huruf Latin, dari google/fonts (OFL).
# Perlu: `pip install fonttools`. Unduh berkas sumber (lihat SRC) ke satu folder, lalu:
#   python3 tool/gen_fonts.py <folder sumber>
import os, sys
from fontTools import subset
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# Nama keluarga di aplikasi: (berkas sumber, sumbu yang dikunci untuk huruf variabel)
SRC = {
    'JudulKrem': ('fraunces.ttf', {'wght': 650, 'opsz': 36, 'SOFT': 50, 'WONK': 0}),
    'JudulLaut': ('barlow.ttf', None),
    'JudulUngu': ('chakra.ttf', None),
    'JudulSenja': ('bricolage.ttf', {'wght': 750, 'opsz': 24, 'wdth': 100}),
    'JudulAnggrek': ('dmserif.ttf', None),
    'JudulToska': ('fredoka.ttf', {'wght': 600, 'wdth': 100}),
}
UNICODES = [*range(0x20, 0x7F), *range(0xA0, 0x180), 0x2013, 0x2014, 0x2018, 0x2019,
            0x201C, 0x201D, 0x2022, 0x2026, 0x20AC, 0x2212, 0xD7]



def add_currency(font, code, name, base, bars):
    """Menambah tanda mata uang dari huruf [base] dan garis [bars] (x0, y0, x1, y1)."""
    glyphs = font.getGlyphSet()
    rec = DecomposingRecordingPen(glyphs)
    glyphs[font.getBestCmap()[ord(base)]].draw(rec)
    pen = TTGlyphPen(None)
    rec.replay(pen)
    for x0, y0, x1, y1 in bars:
        pen.moveTo((x0, y0))
        pen.lineTo((x0, y1))
        pen.lineTo((x1, y1))
        pen.lineTo((x1, y0))
        pen.closePath()
    font.setGlyphOrder([*font.getGlyphOrder(), name])
    font['glyf'][name] = pen.glyph()
    font['hmtx'][name] = font['hmtx'][font.getBestCmap()[ord(base)]]
    for t in font['cmap'].tables:
        if t.isUnicode():
            t.cmap[code] = name


# Huruf isi. Figtree tampak lebih kecil dari huruf lain di ukuran yang sama, jadi
# diperbesar 5% lewat unitsPerEm: teks 12-13 px terbaca, tinggi barisnya 1,26.
SCALE = 1.05
for weight in (400, 500, 600, 700):
    # Satu berkas per ketebalan, dari fonts.googleapis.com/css2?family=Figtree:wght@400;500;600;700
    font = TTFont(os.path.join(sys.argv[1], f'figtree-{weight}.ttf'))
    # Angka selebar langsung jadi angka bawaan, supaya nominal sejajar di mana pun
    # (juga di PDF, yang tidak mengenal fitur huruf).
    tnum = {}
    gsub = font['GSUB'].table
    for r in gsub.FeatureList.FeatureRecord:
        if r.FeatureTag == 'tnum':
            for i in r.Feature.LookupListIndex:
                for st in gsub.LookupList.Lookup[i].SubTable:
                    tnum.update(getattr(st, 'ExtSubTable', st).mapping)
    assert len(tnum) >= 10
    for t in font['cmap'].tables:
        if t.isUnicode():
            t.cmap.update({c: tnum[g] for c, g in t.cmap.items()
                           if 0x30 <= c <= 0x39 and g in tnum})
    # Baht dan won tidak ada di Figtree, padahal ada di pilihan mata uang.
    stem, cap = round(40 + (weight - 400) * .11), font['OS/2'].sCapHeight
    b, w = (font['hmtx'][font.getBestCmap()[ord(x)]][0] for x in 'BW')
    mid = round(b * .46)
    add_currency(font, 0x0E3F, 'baht', 'B', [(mid - stem // 2, -90, mid + stem // 2, cap + 90)])
    y = round(cap * .5)
    add_currency(font, 0x20A9, 'won', 'W', [(10, y - stem // 2, w - 10, y + stem // 2)])
    o = subset.Options()
    o.hinting = False
    o.layout_features = ['kern', 'mark', 'mkmk', 'ccmp', 'locl']
    s = subset.Subsetter(o)
    s.populate(unicodes=font.getBestCmap())
    s.subset(font)
    font['head'].unitsPerEm = round(font['head'].unitsPerEm / SCALE)
    out = f'{repo}/assets/fonts/Figtree-{weight}.ttf'
    font.save(out)
    print('Figtree', weight, os.path.getsize(out))

for family, (src, axes) in SRC.items():
    font = TTFont(os.path.join(sys.argv[1], src))
    if axes:
        font = instancer.instantiateVariableFont(font, axes)
    o = subset.Options()
    o.hinting = False
    # Angka sejajar dan selebar (lnum, tnum) dipakai untuk nominal.
    o.layout_features = ['kern', 'mark', 'mkmk', 'ccmp', 'locl', 'lnum', 'tnum']
    s = subset.Subsetter(o)
    s.populate(unicodes=UNICODES)
    s.subset(font)
    out = f'{repo}/assets/fonts/{family}.ttf'
    font.save(out)
    feats = sorted({f.FeatureTag for f in font['GSUB'].table.FeatureList.FeatureRecord}) if 'GSUB' in font else []
    print(family, os.path.getsize(out), feats)
