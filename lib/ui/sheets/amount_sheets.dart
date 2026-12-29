import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/presets.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/invest.dart';
import '../../platform/rates.dart';
import '../widgets/common.dart';
import 'form_parts.dart';
import 'input_parts.dart';

/// Dialog nominal asing → rupiah. Mengembalikan (kode, nominal asing, kurs).
/// Kode kosong berarti tanda mata uang asingnya dilepas.
Future<(String, double, double)?> askForeign(
  BuildContext context, {
  String? code,
  double? amount,
  double? rate,
}) {
  var cur = code ?? 'USD';
  final amt = TextEditingController(text: amount == null ? '' : _num(amount));
  final rt = TextEditingController(text: rate == null ? '' : _num(rate));
  final r = context.repo;
  var busy = false;
  var note = '';
  var first = true;
  return showPop<(String, double, double)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        // "16.250" adalah enam belas ribu, bukan enam belas koma dua.
        final a = parseUnits(amt.text) ?? 0;
        final k = parseUnits(rt.text) ?? 0;
        final m = moneyOf(ctx);
        Future<void> fetch() async {
          final asked = cur;
          set(() {
            busy = true;
            note = '';
          });
          final q = await RateService.instance.quote(r, asked);
          if (!ctx.mounted) return;
          set(() {
            busy = false;
            // Mata uangnya diganti selagi menunggu.
            if (asked != cur) return;
            if (q == null) {
              note = 'Kurs belum bisa diambil. Periksa internet, atau isi sendiri.';
            } else {
              rt.text = _num(q.neat);
              note =
                  'Kurs tengah ${fdate(q.date)}. Kurs bank atau kartu bisa sedikit berbeda.';
            }
          });
          if (asked != cur && r.settings.autoRate) await fetch();
        }

        if (first) {
          first = false;
          if (r.settings.autoRate && rate == null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (ctx.mounted) fetch();
            });
          }
        }
        return AlertDialog(
          title: const Text('Mata uang asing'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                isExpanded: true,
                icon: const Icon(PhB.caretDown, size: 16),
                initialValue: cur,
                decoration: const InputDecoration(labelText: 'Mata uang'),
                items: [
                  for (final e in currencies.entries)
                    DropdownMenuItem(
                      value: e.key,
                      child: Text('${e.key}  ${e.value}'),
                    ),
                ],
                onChanged: (v) {
                  if (v == null || v == cur) return;
                  // Kurs mata uang sebelumnya tidak berlaku lagi.
                  set(() {
                    cur = v;
                    rt.clear();
                    note = '';
                  });
                  if (r.settings.autoRate && !busy) fetch();
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amt,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Nominal',
                  prefixText: '${currencies[cur]} ',
                ),
                onChanged: (_) => set(() {}),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: rt,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Kurs: 1 $cur = ... rupiah',
                ),
                onChanged: (_) => set(() => note = ''),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: LinkButton(
                  busy ? 'Mengambil kurs...' : 'Ambil kurs hari ini',
                  icon: PhB.arrowsClockwise,
                  onPressed: () {
                    if (!busy) fetch();
                  },
                ),
              ),
              if (note.isNotEmpty)
                Text(note, style: TextStyle(color: ctx.c.mute, fontSize: 13)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: r.settings.autoRate,
                title: const Text('Ambil sendiri tiap kali'),
                subtitle: const Text('Hanya kode mata uangnya yang dikirim'),
                onChanged: (v) {
                  set(() => r.settings.autoRate = v);
                  r.saveSettings();
                  if (v && !busy && rt.text.isEmpty) fetch();
                },
              ),
              const SizedBox(height: 12),
              Text(
                '= ${m.tight((a * k).round())}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            if (code != null)
              TextButton(
                onPressed: () => Navigator.pop(ctx, ('', 0.0, 0.0)),
                child: const Text('Lepas'),
              ),
            FilledButton(
              onPressed: a > 0 && k > 0
                  ? () => Navigator.pop(ctx, (cur, a, k))
                  : null,
              child: const Text('Pakai'),
            ),
          ],
        );
      },
    ),
  );
}

String _num(double v) => v == v.roundToDouble()
    ? v.toInt().toString()
    : v.toString().replaceAll('.', ',');

/// Editor pecahan kategori. Mengembalikan daftar split (kosong = batal split).
Future<List<TxSplit>?> editSplits(
  BuildContext context, {
  required int total,
  required List<TxSplit> initial,
  String? fallbackCategory,
}) {
  final r = context.repo;
  final cats = r.treeOf(TxKind.expense);
  final items = initial.isNotEmpty
      ? [for (final s in initial) TxSplit(s.categoryId, s.amount)]
      : [
          TxSplit(fallbackCategory ?? cats.first.id, total),
          TxSplit(
            (cats
                        .where((c) => c.id != fallbackCategory)
                        .skip(fallbackCategory == null ? 1 : 0)
                        .firstOrNull ??
                    cats.first)
                .id,
            0,
          ),
        ];
  final ctrls = [
    for (final s in items) TextEditingController(text: fmtInput(s.amount)),
  ];
  return showPanel<List<TxSplit>>(
    context,
    (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final m = moneyOf(ctx);
        for (var i = 0; i < items.length; i++) {
          items[i].amount = parseAmount(ctrls[i].text);
        }
        final sum = items.fold(0, (a, s) => a + s.amount);
        final left = total - sum;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PanelHeader(
              'Bagi transaksi',
              subtitle: 'Total ${m.tight(total)} dibagi ke beberapa kategori',
            ),
            panelBody([
              for (var i = 0; i < items.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          icon: const Icon(PhB.caretDown, size: 16),
                          initialValue:
                              cats.any((c) => c.id == items[i].categoryId)
                              ? items[i].categoryId
                              : null,
                          decoration: const InputDecoration(isDense: true),
                          items: [
                            for (final c in cats)
                              DropdownMenuItem(
                                value: c.id,
                                child: Row(
                                  children: [
                                    if (c.parentId != null)
                                      const SizedBox(width: 16),
                                    Glyph(
                                      c.icon,
                                      size: 18,
                                      color: toneOf(c.color, dark: ctx.c.dark),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        c.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                          onChanged: (v) => set(
                            () =>
                                items[i].categoryId = v ?? items[i].categoryId,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(flex: 4, child: moneyField(ctx, ctrls[i], '')),
                      IconButton(
                        tooltip: 'Hapus baris',
                        onPressed: items.length <= 2
                            ? null
                            : () => set(() {
                                items.removeAt(i);
                                ctrls.removeAt(i);
                              }),
                        icon: const Icon(PhB.x),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () => set(() {
                      items.add(TxSplit(cats.first.id, left > 0 ? left : 0));
                      ctrls.add(
                        TextEditingController(
                          text: fmtInput(left > 0 ? left : 0),
                        ),
                      );
                    }),
                    icon: const Icon(PhB.plus),
                    label: const Text('Tambah bagian'),
                  ),
                  const Spacer(),
                  Text(
                    left == 0
                        ? 'Pas'
                        : left > 0
                        ? 'Sisa ${m.tight(left)}'
                        : 'Lebih ${m.tight(-left)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: left == 0 ? ctx.c.income : ctx.c.expense,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, <TxSplit>[]),
                      child: const Text('Hapus split'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: left != 0
                          ? null
                          : () => Navigator.pop(
                              ctx,
                              items.where((s) => s.amount > 0).toList(),
                            ),
                      child: const Text('Simpan'),
                    ),
                  ),
                ],
              ),
            ]),
          ],
        );
      },
    ),
  );
}
