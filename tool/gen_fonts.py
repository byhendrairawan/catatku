# Membuat huruf judul tiap tema: satu ketebalan, hanya huruf Latin, dari google/fonts (OFL).
# Perlu: `pip install fonttools`. Unduh berkas sumber (lihat SRC) ke satu folder, lalu:
#   python3 tool/gen_fonts.py <folder sumber>
import os, sys
from fontTools import subset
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
    'JudulLukisan': ('newsreader.ttf', {'wght': 650, 'opsz': 36}),
    'JudulToska': ('fredoka.ttf', {'wght': 600, 'wdth': 100}),
}
UNICODES = [*range(0x20, 0x7F), *range(0xA0, 0x180), 0x2013, 0x2014, 0x2018, 0x2019,
            0x201C, 0x201D, 0x2022, 0x2026, 0x20AC, 0x2212, 0xD7]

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
