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
import '../../domain/invest_mix.dart' show investPlaces;
import '../../domain/month.dart' show goalMoneyByAccount;
import '../../domain/pocket.dart' show pocketsOf;
import '../sheets/statement_sheet.dart';
import '../sheets/money_cards.dart';
import '../sheets/invest_plan_sheets.dart' show openPlace;
import '../sheets/account_editor.dart';
import '../sheets/debt_sheets.dart' show openDebts;
import '../sheets/goal_sheets.dart' show openGoals;
import '../sheets/pocket_sheet.dart';
import '../sheets/txn_editor.dart';
import '../sheets/wallet_sheet.dart';
import '../sheets/wealth_sheet.dart';
import '../widgets/common.dart';
import '../widgets/grid.dart';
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
    // Berhenti di hari ini, sama seperti grafik kekayaan bersih. Kartu dompet
    // tetap menampilkan saldo dengan catatan bertanggal nanti.
    final settled = [for (final a in r.accounts) r.balanceToday(a)];
    final ahead = r.accounts.any((a) => r.balanceToday(a) != bal[a]);
    final (:assets, :debts) = netWorthParts([
      ...settled,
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
        if (t.kind == kind && t.personal) add(t, t.amount);
      }
      values = [for (final d in days) sum[d] ?? 0];
    }

    final parts = [
      for (final a in r.accounts)
        if (r.balanceToday(a) case final v when v > 0)
          Slice(a.name, v, a.color),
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
                Legend(slices: parts, max: context.cols == 3 ? 4 : 6),
              ],
            ),
          );

    final cards = r.accounts.any(
      (a) => a.kind == 'credit' || a.kind == 'paylater',
    );
    final pad = context.wide ? 28.0 : 16.0;
    final cols = context.twoCol
        ? walletCols(r.accounts.length, context.cols * 2)
        : (context.wide ? 3 : 2);
    final gap = context.twoCol ? gridGap : 12.0;

    final ordered = [
      for (final k in accountKinds)
        // Jenis dari versi yang lebih baru ikut ke "Lainnya", tidak hilang.
        ...bal.entries.where((e) => kindOf(e.key.kind).key == k.key),
    ];

    // Dompet investasi memperlihatkan nilai aset yang disimpan di dalamnya.
    final placed = {
      for (final p in investPlaces(
        r.investments,
        now,
        (id) => r.accounts.any((a) => a.id == id),
      ))
        ?p.accountId: p.value,
    };

    Widget accountCard(Account a, int v, int variant, double width) => SizedBox(
      width: width,
      child: MoneyCard(
        account: a,
        balance: v,
        variant: variant,
        note: placed[a.id] == null || a.kind != 'investment'
            ? ''
            : 'Aset ${m.short(placed[a.id]!)}',
        // Riwayat dompetnya. Yang saldonya dibagi menampilkan isi kantongnya.
        onTap: () => a.kind == 'investment' && placed[a.id] != null
            ? openPlace(context, a.id)
            : pocketsOf(a).isNotEmpty
            ? openPockets(context, a)
            : openWallet(context, a),
      ),
    );

    final hero = HeroCard(
      motif: Motif.megamendung,
      top: Row(
        children: [
          const Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                'Kekayaan bersih',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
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
      label: ahead
          ? 'Aset dikurangi utang sampai hari ini'
          : 'Aset dikurangi utang',
      amount: assets - debts,
      stats: [
        HeroStat(label: 'Total aset', value: m(assets), icon: 'vault'),
        HeroStat(label: 'Total utang', value: m(debts), icon: 'card'),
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

    final kept = goalMoneyByAccount(r.goals);
    final saved = [
      for (final e in ordered)
        if (kept[e.key.id] case final v?) (e.key.name, v),
    ];

    // Tujuan yang setara jadi satu kartu, bukan tumpukan kartu berisi satu
    // baris.
    final places = MenuCard(
      children: [
        const InvestRow(),
        const AssetsRow(),
        if (saved.isNotEmpty)
          MenuRow(
            icon: 'piggy',
            color: 0xFF0CA678,
            title: 'Disisihkan untuk target',
            line: [
              for (final (name, v) in saved.take(3)) '$name ${m.tight(v)}',
              if (saved.length > 3) '${saved.length - 3} dompet lain',
            ].join(' · '),
            onTap: () => openGoals(context),
          ),
        if (owe > 0 || lent > 0)
          MenuRow(
            icon: 'handcoins',
            color: 0xFFE8590C,
            title: 'Utang & piutang',
            line: [
              if (owe > 0) 'Utang ${m.tight(owe)}',
              if (lent > 0) 'Piutang ${m.tight(lent)}',
            ].join(' · '),
            onTap: () => openDebts(context),
          ),
      ],
    );
    final level = assets == 0 && debts == 0 ? null : const WealthCard();

    final title = PageTitle(
      'Dompet',
      actions: [
        LinkButton(
          'Tambah dompet',
          icon: PhB.plus,
          onPage: true,
          onPressed: () => showPanel(context, (_) => const AccountEditor()),
        ),
      ],
    );
    final import = LinkButton(
      'Impor mutasi',
      icon: PhB.arrowDownLeft,
      onPage: !context.twoCol,
      onPressed: () => openStatementImport(context),
    );
    final wallets = LayoutBuilder(
      builder: (context, box) => Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final (i, e) in ordered.indexed)
            accountCard(
              e.key,
              e.value,
              // Bergeser tiap baris supaya kartu yang bersusun juga berbeda.
              i + i ~/ cols,
              ((box.maxWidth - (cols - 1) * gap) / cols).floorToDouble(),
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
        context.wide ? 40 : 112,
      ),
      children: [
        PageBody(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              title,
              if (context.twoCol) ...[
                CardGrid.row(
                  cols: context.cols,
                  drop: coverRing,
                  spans: [1, 1, if (context.cols == 3) 1],
                  children: [
                    FadeIn(child: hero),
                    FadeIn(delay: 1, child: chart),
                    if (context.cols == 3)
                      FadeIn(delay: 1, child: mix ?? places),
                  ],
                ),
                const SizedBox(height: gridGap),
                SectionCard(
                  title: 'Semua dompet',
                  trailing: import,
                  child: FadeIn(delay: 2, child: wallets),
                ),
              ] else ...[
                FadeIn(child: hero),
                const SizedBox(height: 16),
                FadeIn(delay: 1, child: chart),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.only(left: 2, bottom: 10),
                  // Dengan huruf besar tombolnya turun ke baris berikutnya.
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('Semua dompet', style: context.heading),
                      import,
                    ],
                  ),
                ),
                FadeIn(delay: 2, child: wallets),
              ],
              if (r.accounts.any((a) => pocketsOf(a).isNotEmpty)) ...[
                const SizedBox(height: 16),
                const FadeIn(delay: 2, child: PocketCards()),
              ],
              const SizedBox(height: 16),
              if (context.wide)
                CardGrid(
                  cols: context.twoCol ? context.cols : 2,
                  children: [
                    if (context.cols < 3 || mix != null)
                      FadeIn(delay: 2, child: places),
                    ?level,
                    if (context.cols < 3) ?mix,
                    const NetWorthCard(),
                    if (cards) const CreditCards(),
                  ],
                )
              else
                _stack([
                  FadeIn(delay: 2, child: places),
                  ?level,
                  ?mix,
                  if (cards) const CreditCards(),
                  const NetWorthCard(),
                ]),
            ],
          ),
        ),
      ],
    );
  }

  /// Kartu bertumpuk dengan jarak yang sama.
  Widget _stack(List<Widget> l) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, w) in l.indexed) ...[
        if (i > 0) const SizedBox(height: 16),
        w,
      ],
    ],
  );
}

/// Kolom kartu dompet di layar lebar: sekitar [ideal], dipilih yang barisnya
/// paling penuh supaya tidak ada satu kartu tertinggal sendirian.
@visibleForTesting
int walletCols(int n, int ideal) {
  int blank(int c) => (c - n % c) % c;
  var best = ideal;
  for (final c in [ideal + 1, ideal - 1]) {
    if (blank(c) < blank(best)) best = c;
  }
  return best;
}
