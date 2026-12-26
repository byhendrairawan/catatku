import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../core/presets.dart';
import '../../domain/asset.dart';
import '../../domain/calc.dart';
import '../../domain/invest.dart';
import '../sheets/statement_sheet.dart';
import '../sheets/extras.dart';
import '../sheets/managers.dart';
import '../sheets/plans.dart' show openDebts;
import '../sheets/txn_editor.dart';
import '../sheets/wealth_sheet.dart';
import '../widgets/common.dart';
import '../widgets/money_card.dart';
import 'assets_screen.dart';
import 'invest_screen.dart';

class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});
  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  String mode = 'total';

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final bal = {for (final a in r.accounts) a: r.balanceOf(a)};
    // Semua akun dihitung: dompet yang minus mengurangi kekayaan, kartu
    // kredit yang lebih bayar menambahnya. Selisihnya selalu sama dengan
    // jumlah seluruh saldo.
    final invest = portfolio(r.investments, DateTime.now()).value;
    final goods = belongings(r.assets, DateTime.now());
    // Utang dan piutang yang dicatat di Rencana juga bagian dari kekayaan.
    final (:owe, :lent) = openDebtTotals(r.debts);
    final (:assets, :debts) = netWorthParts([
      ...bal.values,
      invest,
      goods,
      lent,
      -owe,
    ]);

    // Grafik 30 hari
    final now = DateTime.now();
    final days = [
      for (var k = 29; k >= 0; k--) DateTime(now.year, now.month, now.day - k),
    ];
    List<int> values;
    // Cukup melihat 30 hari ini, bukan seluruh catatan.
    final sum = <DateTime, int>{};
    void add(Txn t, int v) =>
        sum.update(dayOf(t.occurredAt), (x) => x + v, ifAbsent: () => v);
    final recent = r.allBetween(days.first, now);
    if (mode == 'total') {
      for (final t in recent) {
        add(t, cashDelta(t));
      }
      var cur = bal.values.fold<int>(0, (a, b) => a + b);
      // Abaikan transaksi bertanggal masa depan (allTxns urut terbaru dulu).
      final tomorrow = DateTime(now.year, now.month, now.day + 1);
      for (final t in r.allTxns.takeWhile(
        (t) => !t.occurredAt.isBefore(tomorrow),
      )) {
        cur -= cashDelta(t);
      }
      values = List.filled(days.length, 0);
      for (var k = days.length - 1; k >= 0; k--) {
        values[k] = cur;
        cur -= sum[days[k]] ?? 0;
      }
    } else {
      final kind = mode == 'exp' ? TxKind.expense : TxKind.income;
      for (final t in recent) {
        if (t.kind == kind) add(t, t.amount);
      }
      values = [for (final d in days) sum[d] ?? 0];
    }

    final parts = [
      for (final e in bal.entries)
        if (e.value > 0) Slice(e.key.name, e.value, e.key.color),
      if (invest > 0) Slice('Investasi', invest, 0xFF0CA678),
      if (goods > 0) Slice('Barang & properti', goods, 0xFF7048E8),
      if (lent > 0) Slice('Piutang', lent, 0xFFF08C1E),
    ]..sort((a, b) => b.value.compareTo(a.value));
    // Satu akun saja tidak punya komposisi untuk ditampilkan.
    final mix = parts.length < 2
        ? null
        : SectionCard(
            title: 'Komposisi aset',
            subtitle: 'Di mana kekayaanmu tersimpan',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StackedBar(slices: parts),
                const SizedBox(height: 12),
                Legend(slices: parts, max: 6),
              ],
            ),
          );

    final cards = r.accounts.any(
      (a) => a.kind == 'credit' || a.kind == 'paylater',
    );
    final pad = context.wide ? 28.0 : 16.0;
    final cols = context.twoCol ? 4 : (context.wide ? 3 : 2);

    Widget accountCard(Account a, int v, double width) => SizedBox(
      width: width,
      child: MoneyCard(
        account: a,
        balance: v,
        onTap: () => showPanel(context, (_) => AccountEditor(existing: a)),
      ),
    );

    final hero = HeroCard(
      motif: Motif.megamendung,
      top: Row(
        children: [
          const Expanded(
            child: Text(
              'Kekayaan bersih',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: 15,
              ),
            ),
          ),
          GlassButton(
            icon: PhB.arrowsLeftRight,
            label: 'Transfer',
            onTap: () => openTxnEditor(context, kind: TxKind.transfer),
          ),
        ],
      ),
      label: 'Aset dikurangi utang',
      amount: assets - debts,
      stats: [
        HeroStat(
          label: 'Total aset',
          value: m(assets),
          icon: 'vault',
          color: 0xFF0CA678,
        ),
        HeroStat(
          label: 'Total utang',
          value: m(debts),
          icon: 'card',
          color: 0xFFE5484D,
        ),
      ],
    );

    // Di HP sempit pilihan pindah ke bawah judul supaya judulnya tidak
    // terpotong tiga baris.
    final tight = MediaQuery.sizeOf(context).width < 360 || isBigText(context);
    final pick = Segmented<String>(
      segments: const [
        ButtonSegment(value: 'total', label: Text('Saldo')),
        ButtonSegment(value: 'exp', label: Text('Keluar')),
        ButtonSegment(value: 'inc', label: Text('Masuk')),
      ],
      selected: {mode},
      onSelectionChanged: (s) => setState(() => mode = s.first),
    );
    final chart = SectionCard(
      title: 'Arus 30 hari',
      trailing: tight ? null : pick,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (tight) ...[pick, const SizedBox(height: 12)],
          LineChart(
            values: values,
            labels: [for (final d in days) '${d.day} ${bulan[d.month - 1]}'],
            color: mode == 'exp'
                ? context.c.spend
                : (mode == 'inc' ? context.c.income : context.c.brand),
            format: m.short,
          ),
        ],
      ),
    );

    return ListView(
      key: const PageStorageKey('accounts'),
      padding: EdgeInsets.fromLTRB(
        pad,
        context.wide ? 24 : 12,
        pad,
        context.wide ? 40 : 150,
      ),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1144),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PageTitle(
                  'Dompet',
                  actions: [
                    LinkButton(
                      'Tambah dompet',
                      icon: PhB.plus,
                      onPressed: () =>
                          showPanel(context, (_) => const AccountEditor()),
                    ),
                  ],
                ),
                if (context.twoCol)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: FadeIn(child: hero)),
                      const SizedBox(width: 16),
                      Expanded(child: FadeIn(delay: 1, child: chart)),
                    ],
                  )
                else ...[
                  FadeIn(child: hero),
                  const SizedBox(height: 16),
                  FadeIn(delay: 1, child: chart),
                ],
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.only(left: 2, bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Semua dompet',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      LinkButton(
                        'Impor mutasi',
                        icon: PhB.arrowDownLeft,
                        onPressed: () => openStatementImport(context),
                      ),
                    ],
                  ),
                ),
                FadeIn(
                  delay: 2,
                  child: LayoutBuilder(
                    builder: (context, box) => Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        for (final k in accountKinds)
                          for (final e in bal.entries.where(
                            (e) => e.key.kind == k.key,
                          ))
                            accountCard(
                              e.key,
                              e.value,
                              ((box.maxWidth - (cols - 1) * 12) / cols)
                                  .floorToDouble(),
                            ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const FadeIn(delay: 2, child: InvestCard()),
                const SizedBox(height: 12),
                const FadeIn(delay: 2, child: AssetsCard()),
                const SizedBox(height: 12),
                const FadeIn(delay: 2, child: WealthCard()),
                if (owe > 0 || lent > 0) ...[
                  const SizedBox(height: 12),
                  FadeIn(
                    delay: 2,
                    child: _DebtCard(owe: owe, lent: lent),
                  ),
                ],
                const SizedBox(height: 16),
                if (context.wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(
                        child: FadeIn(delay: 2, child: NetWorthCard()),
                      ),
                      if (mix != null || cards) ...[
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ?mix,
                              if (mix != null && cards)
                                const SizedBox(height: 16),
                              if (cards) const CreditCards(),
                            ],
                          ),
                        ),
                      ],
                    ],
                  )
                else ...[
                  if (mix != null) ...[mix, const SizedBox(height: 16)],
                  if (cards) ...[
                    const CreditCards(),
                    const SizedBox(height: 16),
                  ],
                  const NetWorthCard(),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Rincian utang dan piutang yang ikut dihitung di kekayaan bersih.
class _DebtCard extends StatelessWidget {
  const _DebtCard({required this.owe, required this.lent});
  final int owe, lent;

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    return AppCard(
      padding: const EdgeInsets.all(16),
      onTap: () => openDebts(context),
      child: Row(
        children: [
          const IconTile(icon: 'handcoins', color: 0xFFE8590C, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Utang & piutang',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (owe > 0) 'Utang ${m(owe)}',
                    if (lent > 0) 'Piutang ${m(lent)}',
                  ].join(' · '),
                  style: TextStyle(
                    color: context.c.mute,
                    fontSize: 13,
                    fontFeatures: moneyFeatures,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(PhB.caretRight, size: 16, color: context.c.faint),
        ],
      ),
    );
  }
}
