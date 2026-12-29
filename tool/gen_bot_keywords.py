#!/usr/bin/env python3
"""Menyalin tabel kata kunci catat cepat dari lib/domain/quick_entry.dart ke bot
Telegram (supabase/functions/telegram-bot/lib/keywords.ts)."""
import json
import os
import re

root = os.path.join(os.path.dirname(__file__), '..')
s = open(os.path.join(root, 'lib/domain/quick_entry.dart')).read()


def grab(name):
    m = re.search(r'const ' + name + r' = <String, List<String>>\{(.*?)\n\};', s, re.S)
    return [(k, re.findall(r"'([^']+)'", v))
            for k, v in re.findall(r"'([^']+)':\s*\[(.*?)\]", m.group(1), re.S)]


inc = re.findall(r"'([^']+)'", re.search(r'const _incomeHints = \[(.*?)\];', s, re.S).group(1))
exp = re.findall(r"'([^']+)'", re.search(r'const _expenseHints = \[(.*?)\];', s, re.S).group(1))
ts = ('// Dibuat dari lib/domain/quick_entry.dart (tabel kata kunci catat cepat).\n'
      '// Jalankan ulang tool/gen_bot_keywords.py bila tabel di Dart berubah.\n\n'
      'export const KEYWORDS: Record<string, string[]> = {\n')
for k, w in grab('_keywords'):
    ts += f'  {json.dumps(k)}: {json.dumps(w)},\n'
ts += '};\n\nexport const INCOME_HINTS: string[] = ' + json.dumps(inc) + ';\n'
ts += '\nexport const EXPENSE_HINTS: string[] = ' + json.dumps(exp) + ';\n'
open(os.path.join(root, 'supabase/functions/telegram-bot/lib/keywords.ts'), 'w').write(ts)
