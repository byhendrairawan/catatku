import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../core/presets.dart';
import '../../domain/calc.dart';
import '../../domain/invest.dart';
import '../sheets/statement_sheet.dart';
import '../sheets/extras.dart';
import '../sheets/managers.dart';
import '../sheets/txn_editor.dart';
import '../widgets/common.dart';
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
    final (:assets, :debts) = netWorthParts([...bal.values, invest]);

    // Grafik 30 hari
    final now = DateTime.now();
    final days = [
      for (var k = 29; k >= 0; k--) DateTime(now.year, now.month, now.day - k),
    ];
    List<int> values;
    if (mode == 'total') {
      final delta = <String, int>{};
      for (final t in r.allTxns) {
        final d = cashDelta(t);
        if (d == 0) continue;
        delta.update(ymd(t.occurredAt), (x) => x + d, ifAbsent: () => d);
      }
      var cur = bal.values.fold<int>(0, (a, b) => a + b);
      // abaikan transaksi bertanggal masa depan
      for (final t in r.allTxns.where(
        (t) => t.occurredAt.isAfter(
          DateTime(now.year, now.month, now.day, 23, 59, 59),
        ),
      )) {
        cur -= cashDelta(t);
      }
      values = List.filled(days.length, 0);
      for (var k = days.length - 1; k >= 0; k--) {
        values[k] = cur;
        cur -= delta[ymd(days[k])] ?? 0;
      }
    } else {
      final kind = mode == 'exp' ? TxKind.expense : TxKind.income;
      final sm = <String, int>{};
      for (final t in r.allTxns.where((t) => t.kind == kind)) {
        sm.update(
          ymd(t.occurredAt),
          (x) => x + t.amount,
          ifAbsent: () => t.amount,
        );
      }
      values = [for (final d in days) sm[ymd(d)] ?? 0];
    }

    final parts = [
      for (final e in bal.entries)
        if (e.value > 0) Slice(e.key.name, e.value, e.key.color),
      if (invest > 0) Slice('Investasi', invest, 0xFF0CA678),
    ]..sort((a, b) => b.value.compareTo(a.value));
    // Satu akun saja tidak punya komposisi untuk ditampilkan.
    final mix = parts.length < 2
        ? null
        : SectionCard(
            title: 'Komposisi aset',
            subtitle: 'Di mana uangmu tersimpan',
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

    Widget accountCard(Account a, int v, double width) {
      final tone = toneOf(a.color, dark: context.c.dark);
      final liability = a.type == AccountType.liability;
      return SizedBox(
        width: width,
        child: AppCard(
          padding: const EdgeInsets.all(14),
          onTap: () => showPanel(context, (_) => AccountEditor(existing: a)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AccountBadge(a, size: 40),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Pill(
                        kindOf(a.kind).label,
                        color: liability ? context.c.expense : tone,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                a.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                  color: context.c.mute,
                ),
              ),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text.rich(
                  TextSpan(
                    text: liability ? m(v < 0 ? -v : 0) : m(v),
                    // Angka kartu kredit adalah utang, bukan uang yang ada.
                    children: [
                      if (liability)
                        TextSpan(
                          text: ' terpakai',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: context.c.mute,
                          ),
                        ),
                    ],
                  ),
                  strutStyle: const StrutStyle(
                    fontSize: 18,
                    forceStrutHeight: true,
                  ),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    fontFeatures: moneyFeatures,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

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
        HeroStat(label: 'Total aset', value: m(assets), icon: PhB.trendUp),
        HeroStat(label: 'Total utang', value: m(debts), icon: PhB.creditCard),
      ],
    );

    final chart = SectionCard(
      title: 'Arus 30 hari',
      trailing: Segmented<String>(
        segments: const [
          ButtonSegment(value: 'total', label: Text('Saldo')),
          ButtonSegment(value: 'exp', label: Text('Keluar')),
          ButtonSegment(value: 'inc', label: Text('Masuk')),
        ],
        selected: {mode},
        onSelectionChanged: (s) => setState(() => mode = s.first),
      ),
      child: LineChart(
        values: values,
        labels: [for (final d in days) '${d.day} ${bulan[d.month - 1]}'],
        color: mode == 'exp'
            ? context.c.expense
            : (mode == 'inc' ? context.c.income : context.c.brand),
        zeroBased: mode != 'total',
        format: m.short,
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
                      'Tambah akun',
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
                          'Akun',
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
