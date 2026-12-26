import 'dart:math' show max, min;

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/icons.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show newId;
import '../../domain/extras.dart';
import '../../domain/health.dart' show monthlyAverage;
import '../../domain/invest.dart';
import '../widgets/common.dart';
import '../widgets/sum_row.dart';
import 'extras.dart' show chooseAccount;
import 'managers.dart' show panelBody, parseAmount;
import 'plans.dart' show fmtInput, moneyField;

/// Kalkulator zakat harta, penghasilan, dan fitrah.
Future<void> openZakat(BuildContext c) =>
    showPanel(c, (_) => const ZakatSheet());

enum ZakatKind { maal, income, fitrah }

class ZakatSheet extends StatefulWidget {
  const ZakatSheet({super.key});
  @override
  State<ZakatSheet> createState() => _ZakatSheetState();
}

class _ZakatSheetState extends State<ZakatSheet> {
  late final gold = TextEditingController(
    text: fmtInput(context.repo.settings.goldPrice),
  );
  final other = TextEditingController();
  final wage = TextEditingController();
  final nisab = TextEditingController();
  final people = TextEditingController(text: '1');
  final perHead = TextEditingController();
  ZakatKind kind = ZakatKind.maal;
  bool filled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (filled) return;
    filled = true;
    final r = context.repo;
    int saved(String key, int first) =>
        (r.settings.extra[key] as num?)?.toInt() ?? first;
    wage.text = fmtInput(monthlyAverage(r, DateTime.now()).income);
    nisab.text = fmtInput(saved('zakat_nisab', nisabPenghasilan2026));
    perHead.text = fmtInput(saved('zakat_fitrah', zakatFitrah2026));
  }

  @override
  void dispose() {
    for (final t in [gold, other, wage, nisab, people, perHead]) {
      t.dispose();
    }
    super.dispose();
  }

  Future<void> pay(int due, String memo, List<String> paths) async {
    final r = context.repo;
    final acc = await chooseAccount(
      context,
      'Bayar dari dompet',
      r.accounts.where((a) => a.type == AccountType.asset).toList(),
    );
    if (acc == null || !mounted) return;
    r.settings.goldPrice = parseAmount(gold.text);
    r.settings.extra['zakat_nisab'] = parseAmount(nisab.text);
    r.settings.extra['zakat_fitrah'] = parseAmount(perHead.text);
    await r.saveSettings();
    await r.upsert(
      Txn(
        id: newId(),
        bookId: r.defaultBookId,
        kind: TxKind.expense,
        amount: due,
        categoryId: [
          for (final p in paths) ?r.byPath(TxKind.expense, p),
          ?r.fallbackCategory(TxKind.expense),
        ].firstOrNull?.id,
        accountId: acc.id,
        occurredAt: DateTime.now(),
        memo: memo,
      ),
    );
    if (!mounted) return;
    toast(context, 'Pembayaran zakat dicatat');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final assets = r.accounts
        .where((a) => a.type == AccountType.asset)
        .fold<int>(0, (s, a) => s + max(0, r.balanceOf(a)));
    final liab = r.accounts
        .where((a) => a.type == AccountType.liability)
        .fold<int>(0, (s, a) => s - min(0, r.balanceOf(a)));
    final owe = r.debts
        .where((d) => d.kind == DebtKind.owe)
        .fold<int>(0, (s, d) => s + d.remaining);
    final invest = portfolio(r.investments, DateTime.now()).value;
    final z = zakatMaal(
      assets: assets + invest + parseAmount(other.text),
      debts: liab + owe,
      goldPricePerGram: parseAmount(gold.text),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Kalkulator zakat',
          subtitle: 'Harta, penghasilan, dan fitrah',
        ),
        panelBody([
          Segmented<ZakatKind>(
            segments: const [
              ButtonSegment(value: ZakatKind.maal, label: Text('Harta')),
              ButtonSegment(
                value: ZakatKind.income,
                label: Text('Penghasilan'),
              ),
              ButtonSegment(value: ZakatKind.fitrah, label: Text('Fitrah')),
            ],
            selected: {kind},
            onSelectionChanged: (v) => setState(() => kind = v.first),
          ),
          const SizedBox(height: 16),
          if (kind == ZakatKind.income)
            ..._income()
          else if (kind == ZakatKind.fitrah)
            ..._fitrah()
          else ...[
            Text(
              '2,5% dari harta bersih yang mencapai nisab 85 gram emas',
              style: TextStyle(color: context.c.mute, fontSize: 13),
            ),
            const SizedBox(height: 12),
            moneyField(context, gold, 'Harga emas per gram'),
            const SizedBox(height: 4),
            Text(
              'Cek harga emas hari ini (mis. Antam), lalu isi di sini.',
              style: TextStyle(color: context.c.faint, fontSize: 12),
            ),
            const SizedBox(height: 10),
            moneyField(
              context,
              other,
              'Harta lain di luar aplikasi (opsional)',
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.c.soft,
                borderRadius: context.look.card,
              ),
              child: Column(
                children: [
                  SumRow('Saldo dompet aset', m(assets)),
                  if (invest > 0) SumRow('Investasi', m(invest)),
                  if (parseAmount(other.text) > 0)
                    SumRow('Harta lain', m(parseAmount(other.text))),
                  SumRow('Utang & tagihan', '−${m(liab + owe)}'),
                  const Divider(height: 18),
                  SumRow('Harta bersih', m(z.wealth), bold: true),
                  SumRow('Nisab (85 g emas)', z.nisab == 0 ? '—' : m(z.nisab)),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: z.obligatory
                    ? LinearGradient(
                        colors: context.c.hero,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
                color: z.obligatory ? null : context.c.surface,
                border: z.obligatory ? null : Border.all(color: context.c.line),
                borderRadius: context.look.card,
              ),
              child: Row(
                children: [
                  ArtIcon(
                    'mosque',
                    size: 30,
                    color: z.obligatory ? Colors.white : context.c.brand,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          z.nisab == 0
                              ? 'Isi harga emas dulu'
                              : z.obligatory
                              ? 'Zakat yang perlu dibayar'
                              : 'Belum mencapai nisab',
                          style: TextStyle(
                            color: z.obligatory
                                ? Colors.white70
                                : context.c.mute,
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          m(z.due),
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w700,
                            color: z.obligatory ? Colors.white : context.c.ink,
                            fontFeatures: moneyFeatures,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Perhitungan ini perkiraan. Zakat maal wajib bila harta mencapai nisab dan sudah dimiliki satu tahun (haul).',
              style: TextStyle(color: context.c.faint, fontSize: 12),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => once(context, () async {
                      r.settings.goldPrice = parseAmount(gold.text);
                      await r.saveSettings();
                      if (context.mounted) {
                        toast(context, 'Harga emas disimpan');
                      }
                    }),
                    child: const Text('Simpan harga emas'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: z.due <= 0
                        ? null
                        : () => once(
                            this,
                            () => pay(z.due, 'Zakat maal', const [
                              'Zakat & sedekah/Zakat',
                            ]),
                          ),
                    child: const Text('Catat pembayaran'),
                  ),
                ),
              ],
            ),
          ],
        ]),
      ],
    );
  }

  Widget _hint(String s) =>
      Text(s, style: TextStyle(color: context.c.mute, fontSize: 13));

  List<Widget> _income() => [
    _hint('2,5% dari penghasilan sebulan yang mencapai nisab'),
    const SizedBox(height: 12),
    moneyField(context, wage, 'Penghasilan bulan ini'),
    const SizedBox(height: 12),
    moneyField(context, nisab, 'Nisab per bulan'),
    const SizedBox(height: 4),
    _hint('Angka awal dari BAZNAS untuk 2026. Ganti bila ada ketetapan baru.'),
    const SizedBox(height: 16),
    ListenableBuilder(
      listenable: Listenable.merge([wage, nisab]),
      builder: (context, _) {
        final m = moneyOf(context);
        final due = zakatIncome(
          parseAmount(wage.text),
          parseAmount(nisab.text),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ResultBox(
              label: due > 0
                  ? 'Zakat yang perlu dibayar'
                  : 'Belum mencapai nisab',
              value: m(due),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: due <= 0
                  ? null
                  : () => once(
                      this,
                      () => pay(due, 'Zakat penghasilan', const [
                        'Zakat & sedekah/Zakat',
                      ]),
                    ),
              child: const Text('Catat pembayaran'),
            ),
          ],
        );
      },
    ),
  ];

  List<Widget> _fitrah() => [
    _hint('Per jiwa setara 2,5 kg atau 3,5 liter beras, dibayar saat Ramadan'),
    const SizedBox(height: 12),
    TextField(
      controller: people,
      maxLength: 3,
      keyboardType: TextInputType.number,
      decoration: const InputDecoration(
        labelText: 'Jumlah jiwa',
        suffixText: 'orang',
        counterText: '',
      ),
    ),
    const SizedBox(height: 12),
    moneyField(context, perHead, 'Zakat per jiwa'),
    const SizedBox(height: 4),
    _hint(
      'Angka awal dari BAZNAS untuk 2026. Tiap daerah bisa berbeda, ikuti harga beras setempat.',
    ),
    const SizedBox(height: 16),
    ListenableBuilder(
      listenable: Listenable.merge([people, perHead]),
      builder: (context, _) {
        final m = moneyOf(context);
        final n = parseAmount(people.text);
        final due = n * parseAmount(perHead.text);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ResultBox(label: 'Zakat fitrah untuk $n jiwa', value: m(due)),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: due <= 0
                  ? null
                  : () => once(
                      this,
                      () => pay(due, 'Zakat fitrah $n jiwa', const [
                        'Zakat & sedekah/Zakat fitrah',
                      ]),
                    ),
              child: const Text('Catat pembayaran'),
            ),
          ],
        );
      },
    ),
  ];
}
