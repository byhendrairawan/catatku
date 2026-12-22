import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../core/presets.dart';
import '../sheets/extras.dart';
import '../sheets/managers.dart';
import '../sheets/txn_editor.dart';
import '../widgets/common.dart';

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
    final assets = bal.entries
        .where((e) => e.key.type == AccountType.asset)
        .toList();
    final liab = bal.entries
        .where((e) => e.key.type == AccountType.liability)
        .toList();
    final at = assets.fold<int>(0, (s, e) => s + (e.value > 0 ? e.value : 0));
    final lt = liab.fold<int>(0, (s, e) => s + (e.value < 0 ? -e.value : 0));

    // Grafik 30 hari
    final now = DateTime.now();
    final days = [
      for (var k = 29; k >= 0; k--) DateTime(now.year, now.month, now.day - k),
    ];
    List<int> values;
    if (mode == 'total') {
      final delta = <String, int>{};
      for (final t in r.allTxns.where((t) => t.kind != TxKind.transfer)) {
        delta.update(
          ymd(t.occurredAt),
          (x) => x + (t.kind == TxKind.income ? t.amount : -t.amount),
          ifAbsent: () => t.kind == TxKind.income ? t.amount : -t.amount,
        );
      }
      var cur = bal.values.fold<int>(0, (a, b) => a + b);
      // abaikan transaksi bertanggal masa depan
      for (final t in r.allTxns.where(
        (t) =>
            t.kind != TxKind.transfer &&
            t.occurredAt.isAfter(
              DateTime(now.year, now.month, now.day, 23, 59, 59),
            ),
      )) {
        cur -= t.kind == TxKind.income ? t.amount : -t.amount;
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

    Widget block(String title, List<MapEntry<Account, int>> list, bool neg) {
      final slices = [
        for (final e in list)
          Slice(
            e.key.name,
            neg ? (e.value < 0 ? -e.value : 0) : (e.value > 0 ? e.value : 0),
            e.key.color,
          ),
      ];
      final total = slices.fold(0, (s, x) => s + x.value);
      return SectionCard(
        title: title,
        trailing: Text(
          m(total),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontFeatures: moneyFeatures,
          ),
        ),
        child: Row(
          children: [
            Donut(
              slices: slices,
              size: 128,
              center: Text(
                '${slices.where((x) => x.value > 0).length}\nakun',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: context.c.mute,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
            ),
            const SizedBox(width: 18),
            Expanded(child: Legend(slices: slices)),
          ],
        ),
      );
    }

    final pad = context.wide ? 28.0 : 16.0;
    final w = MediaQuery.sizeOf(context).width;
    final cols = context.twoCol ? 4 : (context.wide ? 3 : 2);
    final contentW =
        (context.wide ? (w - (context.rail ? 92 : 250)) : w).clamp(0, 1144) -
        pad * 2;
    final cardW = (contentW - (cols - 1) * 12) / cols;

    Widget accountCard(Account a, int v) {
      final tone = toneOf(a.color, dark: context.c.dark);
      final liability = a.type == AccountType.liability;
      return SizedBox(
        width: cardW,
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
                child: Text(
                  liability ? m(v < 0 ? -v : 0) : m(v),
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
      label: 'Aset dikurangi liabilitas',
      amount: at - lt,
      stats: [
        HeroStat(label: 'Total aset', value: m(at), icon: PhB.trendUp),
        HeroStat(label: 'Total liabilitas', value: m(lt), icon: PhB.creditCard),
      ],
    );

    final chart = SectionCard(
      title: 'Arus 30 hari',
      trailing: SegmentedButton<String>(
        style: const ButtonStyle(
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        segments: const [
          ButtonSegment(value: 'total', label: Text('Saldo')),
          ButtonSegment(value: 'exp', label: Text('Keluar')),
          ButtonSegment(value: 'inc', label: Text('Masuk')),
        ],
        selected: {mode},
        showSelectedIcon: false,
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
                Padding(
                  padding: const EdgeInsets.only(bottom: 14, top: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Dompet',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      LinkButton(
                        'Tambah akun',
                        icon: PhB.plus,
                        onPressed: () =>
                            showPanel(context, (_) => const AccountEditor()),
                      ),
                    ],
                  ),
                ),
                if (context.twoCol)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: FadeIn(child: hero)),
                      const SizedBox(width: 18),
                      Expanded(child: FadeIn(delay: 1, child: chart)),
                    ],
                  )
                else ...[
                  FadeIn(child: hero),
                  const SizedBox(height: 16),
                  FadeIn(delay: 1, child: chart),
                ],
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.only(left: 2, bottom: 10),
                  child: Text(
                    'Akun',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                FadeIn(
                  delay: 2,
                  child: Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      for (final k in accountKinds)
                        for (final e in bal.entries.where(
                          (e) => e.key.kind == k.key,
                        ))
                          accountCard(e.key, e.value),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                if (context.wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(
                        child: FadeIn(delay: 2, child: NetWorthCard()),
                      ),
                      if (r.accounts.any(
                        (a) => a.kind == 'credit' || a.kind == 'paylater',
                      )) ...[
                        const SizedBox(width: 18),
                        const Expanded(
                          child: FadeIn(delay: 2, child: CreditCards()),
                        ),
                      ],
                    ],
                  )
                else ...[
                  const NetWorthCard(),
                  const SizedBox(height: 16),
                  const CreditCards(),
                  if (r.accounts.any(
                    (a) => a.kind == 'credit' || a.kind == 'paylater',
                  ))
                    const SizedBox(height: 16),
                ],
                const SizedBox(height: 18),
                if (context.wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: block('Aset', assets, false)),
                      const SizedBox(width: 18),
                      Expanded(child: block('Liabilitas', liab, true)),
                    ],
                  )
                else ...[
                  block('Aset', assets, false),
                  const SizedBox(height: 16),
                  block('Liabilitas', liab, true),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
