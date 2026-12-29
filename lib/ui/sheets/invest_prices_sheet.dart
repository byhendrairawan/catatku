import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/invest.dart';
import '../../domain/rates.dart';
import '../../platform/rates.dart';
import '../widgets/common.dart';
import 'form_parts.dart';
import 'input_parts.dart';
import 'invest_parts.dart';

Future<void> openPrices(BuildContext c, {Investment? only}) =>
    showPanel(c, (_) => PricesSheet(only: only));

/// Mengisi harga hari ini untuk satu atau semua aset sekaligus.
class PricesSheet extends StatefulWidget {
  const PricesSheet({super.key, this.only});
  final Investment? only;
  @override
  State<PricesSheet> createState() => _PricesSheetState();
}

class _PricesSheetState extends State<PricesSheet> {
  final fields = <String, TextEditingController>{};

  /// Kurs per mata uang.
  final rates = <String, TextEditingController>{};
  DateTime at = dayOf(DateTime.now());
  bool busy = false;
  String note = '';

  /// Mengisi kolom emas dengan harga emas dunia; belum disimpan.
  Future<void> fetchGold(List<Investment> gold) async {
    setState(() {
      busy = true;
      note = '';
    });
    final q = await RateService.instance.quote(context.repo, goldCode);
    if (!mounted) return;
    setState(() {
      busy = false;
      if (q == null) {
        note = 'Harga emas belum bisa diambil. Periksa internet, atau isi sendiri.';
        return;
      }
      at = dayOf(DateTime.now());
      for (final i in gold) {
        fields[i.id]?.text = fmtInput(q.perGram.round());
      }
      note =
          'Harga emas dunia ${fdate(q.date)}. Harga jual dan harga beli kembali di toko bisa berbeda.';
    });
  }

  /// Mengisi kolom kripto dengan harga pasar; belum disimpan.
  Future<void> fetchCoins(List<Investment> coins) async {
    setState(() {
      busy = true;
      note = '';
    });
    final got = <String, double>{};
    for (final c in {for (final i in coins) i.code}) {
      if (await RateService.instance.coin(c) case final p?) got[c] = p;
    }
    if (!mounted) return;
    setState(() {
      busy = false;
      if (got.isEmpty) {
        note = 'Harga kripto belum bisa diambil. Periksa internet dan kode koinnya, atau isi sendiri.';
        return;
      }
      at = dayOf(DateTime.now());
      for (final i in coins) {
        if (got[i.code] case final p?) fields[i.id]?.text = priceInput(p);
      }
      final missing = [
        for (final i in coins)
          if (!got.containsKey(i.code)) i.code,
      ];
      note = missing.isEmpty
          ? 'Harga terakhir di Indodax. Harga di aplikasi lain bisa sedikit berbeda.'
          : 'Harga terakhir di Indodax. Tidak ditemukan: ${missing.toSet().join(', ')}.';
    });
  }

  /// Mengisi kurs semua mata uang; belum disimpan.
  Future<void> fetchRates() async {
    setState(() {
      busy = true;
      note = '';
    });
    final failed = <String>[];
    for (final e in rates.entries.toList()) {
      final q = await RateService.instance.quote(context.repo, e.key);
      if (!mounted) return;
      q == null ? failed.add(e.key) : e.value.text = priceInput(q.neat);
    }
    setState(() {
      busy = false;
      if (failed.isNotEmpty) {
        note =
            'Kurs ${failed.join(', ')} belum bisa diambil. Isi sendiri dulu.';
      }
    });
  }

  Future<void> follow(Investment i, bool on) async {
    final r = context.repo;
    final x = Investment.fromJson(r.live(i).toJson());
    x.kind == 'crypto' ? x.followCoin = on : x.followGold = on;
    await r.upsert(x);
    if (on) await RateService.instance.updateFollowed(r);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in fields.values.followedBy(rates.values)) {
      c.dispose();
    }
    super.dispose();
  }

  double _rate(Investment i) => parseUnits(rates[i.currency]?.text ?? '') ?? 0;

  Future<void> save(List<Investment> list) => once(this, () => _save(list));

  Future<void> _save(List<Investment> list) async {
    if (at.isAfter(DateTime.now())) {
      return toast(context, 'Tanggal belum terjadi');
    }
    final r = context.repo;
    final nav = Navigator.of(context);
    final out = <Investment>[];
    // Diperiksa dulu semuanya: gagal di tengah tidak boleh mengubah sebagian.
    for (final i in list) {
      if (i.currency != null &&
          (parseUnits(fields[i.id]?.text ?? '') ?? 0) > 0 &&
          _rate(i) <= 0) {
        return toast(context, 'Isi kurs ${i.currency}');
      }
    }
    for (final i in list) {
      final v = parseUnits(fields[i.id]?.text ?? '') ?? 0;
      final fx = i.currency == null ? null : _rate(i);
      if (v <= 0) {
        // Harganya tetap, kursnya saja yang diperbarui.
        final q = quoteAt(i, at);
        if (fx == null || fx <= 0 || q?.fx == null || q!.fx == fx) continue;
        setPrice(i, at, q.price / q.fx! * fx, fx: fx);
        out.add(i);
        continue;
      }
      final held = investStat(i, at).qty;
      if (investKindOf(i.kind).byValue && held <= 0) continue;
      setPrice(
        i,
        at,
        investKindOf(i.kind).byValue ? v / held : v * (fx ?? 1),
        fx: fx,
      );
      out.add(i);
    }
    if (out.isEmpty) return toast(context, 'Isi paling sedikit satu harga');
    await r.upsertAll(out);
    if (!mounted) return;
    toast(context, '${out.length} harga diperbarui');
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final now = DateTime.now();
    final list = widget.only != null
        ? [context.repo.live(widget.only!)]
        : [
            for (final i in context.repo.investments)
              if (investStat(i, now).held) i,
          ];
    final gold = [
      for (final i in list)
        if (i.kind == 'gold') i,
    ];
    final coins = [
      for (final i in list)
        if (i.kind == 'crypto' && coinPair(i.code) != null) i,
    ];
    for (final i in list) {
      if (i.currency case final c?) {
        rates.putIfAbsent(c, () {
          final fx = quoteAt(i, now)?.fx;
          return TextEditingController(text: fx == null ? '' : priceInput(fx));
        });
      }
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Perbarui harga',
          subtitle: 'Lihat harga terbaru di aplikasi investasimu',
        ),
        panelBody([
          Align(
            alignment: Alignment.centerLeft,
            child: dateChip(
              context,
              'Harga per tanggal',
              at,
              (d) => setState(() => at = d ?? at),
              clearable: false,
            ),
          ),
          for (final (show, label, run)
              in <(bool, String, Future<void> Function())>[
                (
                  gold.isNotEmpty,
                  'Ambil harga emas dunia',
                  () => fetchGold(gold),
                ),
                (
                  coins.isNotEmpty,
                  'Ambil harga kripto',
                  () => fetchCoins(coins),
                ),
                (rates.isNotEmpty, 'Ambil kurs hari ini', fetchRates),
              ])
            if (show)
              LinkRow(
                child: LinkButton(
                  busy ? 'Mengambil harga...' : label,
                  icon: PhB.arrowsClockwise,
                  onPressed: () => once(this, run),
                ),
              ),
          if (note.isNotEmpty)
            Text(note, style: TextStyle(color: context.c.mute, fontSize: 13)),
          for (final e in rates.entries) ...[
            const SizedBox(height: 12),
            decimalField(e.value, 'Kurs 1 ${e.key} dalam rupiah'),
          ],
          for (final i in list)
            Builder(
              builder: (context) {
                final k = investKindOf(i.kind);
                final q = quoteAt(i, at);
                final p = q?.price;
                final s = investStat(i, at);
                final own = q?.fx == null || i.currency == null
                    ? null
                    : q!.price / q.fx!;
                return Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (list.length > 1)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            i.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      decimalField(
                        fields.putIfAbsent(i.id, TextEditingController.new),
                        k.byValue
                            ? 'Nilai seluruhnya sekarang'
                            : 'Harga per ${k.unit}',
                        suffix: i.currency,
                        autofocus: list.length == 1,
                        hint: p == null
                            ? null
                            : k.byValue
                            ? fmtInput(s.value)
                            : i.currency != null
                            ? (own == null ? null : priceInput(own))
                            : priceInput(p),
                      ),
                      if (p != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'Terakhir ${k.byValue
                                ? m(s.value)
                                : own != null
                                ? foreignPrice(m, i.currency!, own)
                                : priceText(m, p)}, ${fdate(pricedOn(i) ?? now)}',
                            style: TextStyle(
                              color: context.c.mute,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      if (i.kind == 'gold')
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: i.followGold,
                          title: const Text('Ikuti harga emas dunia'),
                          subtitle: const Text(
                            'Diisi sendiri sekali sehari. Cocok untuk emas 24 karat.',
                          ),
                          onChanged: (v) => once(i.id, () => follow(i, v)),
                        ),
                      if (i.kind == 'crypto' && coinPair(i.code) != null)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: i.followCoin,
                          title: const Text('Ikuti harga pasar'),
                          subtitle: const Text(
                            'Diisi sendiri sekali sehari dari Indodax.',
                          ),
                          onChanged: (v) => once(i.id, () => follow(i, v)),
                        ),
                    ],
                  ),
                );
              },
            ),
          const SizedBox(height: 4),
          saveRow(context, onSave: () => save(list)),
        ]),
      ],
    );
  }
}
