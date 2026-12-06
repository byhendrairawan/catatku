# Membuat lib/core/ph.dart + font ikon Phosphor yang sudah dipangkas (hanya ikon terpakai).
# Perlu: `dart pub cache add phosphor_flutter --version 2.1.0` dan `pip install fonttools`.
# Jalankan: python3 tool/gen_icons.py
import re, glob, os, subprocess, sys
P=os.path.expanduser('~/.pub-cache/hosted/pub.dev/phosphor_flutter-2.1.0/lib')
repo=os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src=''.join(open(f).read() for f in glob.glob(repo+'/lib/**/*.dart',recursive=True) if not f.endswith('ph.dart'))
styles={'Regular':('phosphor_icons_regular.dart','Phosphor.ttf','PhR','PhosphorRegular'),
        'Bold':('phosphor_icons_bold.dart','Phosphor-Bold.ttf','PhB','PhosphorBold'),
        'Fill':('phosphor_icons_fill.dart','Phosphor-Fill.ttf','PhF','PhosphorFill'),
        'Duotone':('phosphor_icons_duotone.dart','Phosphor-Duotone.ttf','PhD','PhosphorDuotone')}
out=['// Dibuat otomatis dari set ikon Phosphor (MIT): hanya ikon yang dipakai aplikasi.','// Jangan diedit manual; jalankan ulang skrip generator.','','import \'package:flutter/widgets.dart\';','']
for st,(df,ttf,cls,fam) in styles.items():
    used=sorted(set(re.findall(r'(?:PhosphorIcons%s|%s)\.([a-zA-Z0-9]+)'%(st,cls), src)))
    text=open(f'{P}/src/{df}').read()
    cps=[]
    if st=='Duotone':
        out.append(f'class {cls} {{')
        for n in used:
            m=re.search(r'static const %s = PhosphorDuotoneIconData\(\s*(0x[0-9a-f]+),\s*PhosphorIconData\((0x[0-9a-f]+)'%n, text)
            a,b=m.group(1),m.group(2); cps+= [a,b]
            out.append(f"  static const {n} = Duo(IconData({a}, fontFamily: '{fam}'), IconData({b}, fontFamily: '{fam}'));")
        out.append('}\n')
        out.append('''/// Ikon duotone: lapisan belakang transparan + garis depan.
class Duo {
  const Duo(this.primary, this.secondary);
  final IconData primary, secondary;
}
''')
    else:
        out.append(f'class {cls} {{')
        for n in used:
            m=re.search(r'static const %s = PhosphorFlatIconData\(\s*(0x[0-9a-f]+)'%n, text) or re.search(r'static const %s = PhosphorIconData\(\s*(0x[0-9a-f]+)'%n, text)
            a=m.group(1); cps.append(a)
            out.append(f"  static const {n} = IconData({a}, fontFamily: '{fam}');")
        out.append('}\n')
    uni=','.join('U+'+c[2:].upper() for c in cps)
    subprocess.check_call(['pyftsubset', f'{P}/fonts/{ttf}', f'--unicodes={uni}', f'--output-file={repo}/assets/fonts/{fam}.ttf', '--no-hinting','--layout-features=*'])
    print(st, len(used))
open(repo+'/lib/core/ph.dart','w').write('\n'.join(out))
