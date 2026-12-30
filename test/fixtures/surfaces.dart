import 'dart:io';

import 'package:catatku/ui/screens/business_screen.dart';
import 'package:catatku/ui/screens/history_screen.dart';
import 'package:catatku/domain/pos.dart';
import 'package:catatku/ui/screens/invest_screen.dart';
import 'package:catatku/ui/sheets/invest_plan_sheets.dart';
import 'package:catatku/ui/sheets/invest_editor.dart';
import 'package:catatku/ui/sheets/invest_trade_sheet.dart';
import 'package:catatku/ui/sheets/invest_prices_sheet.dart';
import 'package:catatku/ui/sheets/invest_detail.dart';
import 'package:catatku/ui/screens/pos_screen.dart';
import 'package:catatku/ui/screens/recap_screen.dart';
import 'package:catatku/ui/sheets/theme_picker.dart';
import 'package:catatku/ui/sheets/product_editor.dart';
import 'package:catatku/ui/sheets/pos_sheets.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:catatku/platform/error_log.dart';
import 'package:catatku/ui/sheets/error_sheet.dart';
import 'package:catatku/ui/sheets/txn_sheets.dart';
import 'package:catatku/ui/sheets/quick_entry_sheet.dart';
import 'package:catatku/ui/sheets/csv_import_sheet.dart';
import 'package:catatku/ui/sheets/feature_hub.dart';
import 'package:catatku/ui/sheets/forecast_sheet.dart';
import 'package:catatku/ui/sheets/patungan_sheet.dart';
import 'package:catatku/ui/sheets/reimburse_sheet.dart';
import 'package:catatku/ui/sheets/cipi_sheet.dart';
import 'package:catatku/ui/sheets/device_sheet.dart';
import 'package:catatku/ui/sheets/duel_card.dart';
import 'package:catatku/ui/sheets/story_sheet.dart';
import 'package:catatku/ui/sheets/struk_sheet.dart';
import 'package:catatku/ui/sheets/shortcut_sheet.dart';
import 'package:catatku/ui/sheets/tax_sheet.dart';
import 'package:catatku/ui/screens/assets_screen.dart';
import 'package:catatku/ui/sheets/asset_sheets.dart';
import 'package:catatku/ui/sheets/wealth_sheet.dart';
import 'package:catatku/ui/sheets/wallet_sheet.dart';
import 'package:catatku/ui/sheets/wish_sheet.dart';
import 'package:catatku/ui/sheets/arisan_sheet.dart';
import 'package:catatku/ui/sheets/compare_sheet.dart';
import 'package:catatku/ui/sheets/event_sheet.dart';
import 'package:catatku/ui/sheets/future_sheet.dart';
import 'package:catatku/ui/sheets/kas_sheet.dart';
import 'package:catatku/ui/sheets/sedekah_sheet.dart';
import 'package:catatku/ui/sheets/shop_sheet.dart';
import 'package:catatku/ui/sheets/goal_extras.dart';
import 'package:catatku/ui/sheets/health_sheet.dart';
import 'package:catatku/ui/sheets/level_sheet.dart';
import 'package:catatku/ui/sheets/watch_sheet.dart';
import 'package:catatku/domain/spend_watch.dart';
import 'package:catatku/ui/sheets/loan_sheet.dart';
import 'package:catatku/ui/sheets/salary_sheet.dart';
import 'package:catatku/ui/sheets/zakat_sheet.dart';
import 'package:catatku/ui/sheets/book_sheets.dart';
import 'package:catatku/ui/sheets/category_sheets.dart';
import 'package:catatku/ui/sheets/account_editor.dart';
import 'package:catatku/ui/sheets/budget_sheets.dart';
import 'package:catatku/ui/sheets/recurring_sheets.dart';
import 'package:catatku/ui/sheets/goal_sheets.dart';
import 'package:catatku/ui/sheets/debt_sheets.dart';
import 'package:catatku/ui/sheets/shared_sheet.dart';
import 'package:catatku/ui/sheets/trash_sheet.dart';
import 'package:catatku/ui/sheets/txn_detail.dart';
import 'package:catatku/ui/sheets/txn_editor.dart';
import 'package:catatku/ui/sheets/user_profile_sheet.dart';
import 'package:catatku/ui/sheets/vehicles.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/statement_ops.dart';
import 'package:catatku/domain/statement.dart';
import 'package:catatku/ui/screens/statement_screen.dart';
import 'package:catatku/ui/sheets/statement_sheet.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Font asli supaya luapan tata letak sama dengan tampilan nyata.
Future<void> loadAppFonts() async {
  Future<void> load(String family, List<String> files) async {
    final l = FontLoader(family);
    for (final f in files) {
      final b = File('assets/fonts/$f').readAsBytesSync();
      l.addFont(Future.value(ByteData.sublistView(b)));
    }
    await l.load();
  }

  await load('Figtree', [
    for (final w in [400, 500, 600, 700]) 'Figtree-$w.ttf',
  ]);
  await load('StrukMono', ['StrukMono-400.ttf', 'StrukMono-600.ttf']);
  await load('JudulJepang', ['JudulJepang.ttf']);
  await load('JudulJawa', ['JudulJawa.ttf']);
  for (final f in ['Regular', 'Bold', 'Fill']) {
    await load('Phosphor$f', ['Phosphor$f.ttf']);
  }
}

/// Lembar dan layar yang dibuka di atas tab, diuji dengan data terburuk.
final surfaces = <String, Future<void> Function(BuildContext, Repository)>{
  'editor': (c, _) => openTxnEditor(c),
  'tema': (c, _) => showPanel(c, (_) => const PalettePicker()),
  'detail': (c, r) => openTxnDetail(c, longestTxn(r)!),
  'semua': (c, _) => openTxnSheet(c, 'Semua transaksi', (r) => r.txns),
  'cepat': (c, _) => openQuickEntry(c),
  'target': (c, _) => openGoals(c),
  'utang': (c, _) => openDebts(c),
  'tagihan': (c, _) => openBills(c),
  'anggaran': (c, _) => openBudgets(c),
  'buku': (c, _) => openBooks(c),
  'bersama': (c, _) => openSharedBooks(c),
  'gabung': (c, _) => showPanel(c, (_) => const JoinBookSheet()),
  'kategori': (c, _) => openCategories(c),
  'reimburse': (c, _) => openReimburse(c),
  'reimbayar': (c, r) => openReimbursePay(c, r.txn('w1') ?? longestTxn(r)!),
  'penggantinya': (c, _) => askReimbursePayer(c, from: 'Kantor', active: true),
  'tag': (c, _) => openTags(c),
  'sedekah': (c, _) => openSedekah(c),
  'zakat': (c, _) => openZakat(c),
  'kendaraan': (c, r) => openVehicle(c, r.vehicles.first),
  'usaha': (c, _) => openBusiness(c),
  'kasir': (c, r) => openPos(c, r.businessBooks.first),
  'bayar': (c, r) => showPanel(
    c,
    (_) => PaySheet(book: r.businessBooks.first, cart: worstCart(r)),
  ),
  'keranjang': (c, r) => showPanel(
    c,
    (_) => CartView(
      cart: worstCart(r),
      shrink: true,
      onChanged: () {},
      onPay: () {},
      onHold: () {},
    ),
  ),
  'rekap': (c, r) =>
      showPanel(c, (_) => RecapSheet(book: r.businessBooks.first)),
  'produk': (c, r) =>
      showPanel(c, (_) => ProductEditor(book: r.businessBooks.first)),
  'neraca': (c, _) => openAssets(c),
  'barang': (c, r) => openAsset(c, r.assets.first),
  'barangbaru': (c, _) => openAssetEditor(c),
  'barangubah': (c, r) => openAssetEditor(c, existing: r.assets.first),
  'baranglepas': (c, r) => showPanel(c, (_) => ReleaseSheet(r.assets.first)),
  'level': (c, _) => openWealth(c),
  'investasi': (c, _) => openInvestments(c),
  'aset': (c, r) => openInvestment(c, r.investments.first),
  'asetbaru': (c, _) => openInvestmentEditor(c),
  'jual': (c, r) => openTrade(c, r.investments.last, kind: TradeKind.sell),
  'harga': (c, _) => openPrices(c),
  'asetsaham': (c, r) => openInvestment(c, _big(r)),
  'asetubah': (c, r) => openInvestmentEditor(c, existing: _big(r)),
  'belisaham': (c, r) => openTrade(c, _big(r), amount: 9876543210),
  'depositoubah': (c, r) =>
      openInvestmentEditor(c, existing: r.investments.last),
  'pecahsaham': (c, r) => openAdjust(c, _big(r)),
  'nabungaset': (c, r) => openAssetPlan(c, _big(r)),
  'susunan': (c, _) => openMix(c),
  'pembanding': (c, _) => openBench(c),
  'rekapinvestasi': (c, _) => openInvestReport(c),
  'dompetinvestasi': (c, r) => openPlace(c, _big(r).accountId!),
  'dompetinvestasiubah': (c, _) =>
      showPanel(c, (_) => const AccountEditor(kind: 'investment')),
  'dompet': (c, r) => openWallet(c, r.accounts.first),
  'kartu': (c, r) => openWallet(c, r.accounts.last),
  'csv': (c, _) => openCsvImport(
    c,
    initial:
        'Date,Type,Category,Account,To account,Amount,Note\n'
        '12/25/2026,Expense,Keperluan yang sangat panjang sekali > Sub yang juga panjang,Rekening Bersama Keluarga Besar,,-123456789012,Belanja\n'
        '12/05/2026,Transfer,,Rekening Bersama Keluarga Besar,Tabungan Haji Sekeluarga,50000,\n'
        'rusak,,,,,,',
  ),
  'pintasan': (c, _) => openShortcuts(c),
  'cocokkan': (c, r) => openReconcile(c, r.accounts.first),
  'mutasi': (c, _) => openStatementImport(c),
  'mutasikunci': (c, _) =>
      showPanel(c, (_) => StatementSheet(locked: Uint8List(0))),
  'tinjau': (c, r) => openStatementReview(c, worstStatement(r)),
  'baris': (c, r) {
    final i = planImport(r, worstStatement(r), r.accounts.first.id).first;
    return showPanel(
      c,
      (_) => ImportItemSheet(item: i, account: r.accounts.first),
    );
  },
  'fitur': (c, _) => openFeatures(c),
  'galat': (c, r) {
    ErrorLog(r).add(StateError('x' * 200), StackTrace.current);
    return openErrorLog(c);
  },
  'patungan': (c, _) => openPatungan(c),
  'keinginan': (c, _) => openWishes(c),
  'keinginanbaru': (c, _) => showPanel(c, (_) => const WishEditor()),
  'struk': (c, _) => openStruk(c),
  'spt': (c, _) => openTaxRecap(c),
  'sptpajak': (c, _) => showPanel(c, (_) => const TaxSheet(tab: 1)),
  'sptcek': (c, _) => showPanel(c, (_) => const TaxSheet(tab: 2)),
  'sptdompet': (c, r) => openTaxItem(c, r.accounts.first),
  'barangspt': (c, r) => openTaxItem(c, r.assets.first),
  'barangnilai': (c, r) =>
      showPanel(c, (_) => AppraiseSheet(r.assets.first.id)),
  'utangubah': (c, r) =>
      showPanel(c, (_) => DebtEditor(existing: r.debts.first)),
  'sehat': (c, _) => openHealth(c),
  'peringatan': (c, _) => openWatch(c),
  'peringatankos': (c, _) => openWatchLimit(c, WatchGroup.rent),
  'levelbelanja': (c, _) => openSpendLevel(c),
  'levellalu': (c, _) => openSpendLevel(c, offset: -1),
  'gaji': (c, _) => openSalarySplit(c),
  'simulasi': (c, _) => openLoan(c),
  'lunas': (c, _) => openPayoff(c),
  'arisan': (c, _) => openArisans(c),
  'arisanrinci': (c, r) =>
      showPanel(c, (_) => ArisanDetail(r.arisans.first.id)),
  'arisanubah': (c, r) =>
      showPanel(c, (_) => ArisanEditor(existing: r.arisans.first)),
  'belanja': (c, _) => openShopping(c),
  'belanjarinci': (c, r) =>
      showPanel(c, (_) => ShopDetail(r.shopLists.first.id)),
  'belanjabarang': (c, r) =>
      showPanel(c, (_) => ShopItemEditor(r.shopLists.first.id, 0)),
  'belanjaselesai': (c, r) =>
      showPanel(c, (_) => CheckoutSheet(r.shopLists.first.id)),
  'acara': (c, _) => openEvents(c),
  'acararinci': (c, r) => showPanel(c, (_) => EventDetail(r.events.first.id)),
  'acarapos': (c, r) => showPanel(
    c,
    (_) => EventItemSheet(r.events.first.id, r.events.first.items.first.id),
  ),
  'kas': (c, _) => openKas(c),
  'kasrinci': (c, r) => showPanel(c, (_) => KasDetail(r.kasList.first.id)),
  'kasubah': (c, r) =>
      showPanel(c, (_) => KasEditor(existing: r.kasList.first)),
  'kascatat': (c, r) => showPanel(
    c,
    (_) => KasEntryEditor(
      r.kasList.first.id,
      existing: r.kasList.first.entries.first,
    ),
  ),
  'bayar-utang': (c, r) => openDebtPay(
    c,
    r.debts.firstWhere((d) => d.kind == DebtKind.owe && !d.settled),
  ),
  'banding': (c, _) => openCompare(c),
  'masadepan': (c, _) => openFuture(c),
  'targetbaru': (c, _) => showPanel(c, (_) => const GoalEditor()),
  'nabung52': (c, _) => openWeekSave(c),
  'papan52': (c, r) => showPanel(
    c,
    (_) => GoalDetail(r.goals.firstWhere((g) => g.extra['weeks'] != null).id),
  ),
  'surat': (c, r) => showPanel(
    c,
    (_) => GoalDetail(
      r.goals.firstWhere((g) => g.done && g.extra['surat'] != null).id,
    ),
  ),
  'baju': (c, _) => openWardrobe(c),
  'ikon': (c, _) => openAppIcons(c),
  'duel': (c, _) => showPanel(c, (_) => const DuelSetup()),
  'cerita': (c, _) => openWeekStory(c),
  'riwayat': (c, _) => openHistory(c),
  'sampah': (c, _) => openTrash(c),
  'profil': (c, _) => openUserProfile(c),
  'perkiraan': (c, _) => openForecast(c),
  'kilas': (c, r) => openRecap(c, year: r.txns.first.occurredAt.year),
};

Investment _big(Repository r) =>
    r.investments.firstWhere((i) => i.currency != null);

/// Lembar yang perlu datanya ada lebih dulu.
bool surfaceReady(String k, Repository r) => switch (k) {
  'detail' || 'kilas' || 'reimbayar' => r.allTxns.isNotEmpty,
  'kendaraan' => r.vehicles.isNotEmpty,
  'bayar-utang' => r.debts.any((d) => d.kind == DebtKind.owe && !d.settled),
  'baris' || 'dompet' || 'kartu' || 'cocokkan' => r.accounts.isNotEmpty,
  'arisanrinci' || 'arisanubah' => r.arisans.isNotEmpty,
  'belanjarinci' ||
  'belanjabarang' ||
  'belanjaselesai' => r.shopLists.isNotEmpty,
  'acararinci' || 'acarapos' => r.events.isNotEmpty,
  'kasrinci' || 'kasubah' || 'kascatat' => r.kasList.isNotEmpty,
  'barang' ||
  'barangubah' ||
  'baranglepas' ||
  'barangspt' ||
  'barangnilai' => r.assets.isNotEmpty,
  'utangubah' => r.debts.isNotEmpty,
  'sptdompet' => r.accounts.isNotEmpty,
  'aset' || 'jual' || 'depositoubah' => r.investments.isNotEmpty,
  'asetsaham' ||
  'asetubah' ||
  'belisaham' ||
  'pecahsaham' ||
  'nabungaset' ||
  'dompetinvestasi' => r.investments.any((i) => i.currency != null),
  'usaha' ||
  'kasir' ||
  'bayar' ||
  'keranjang' ||
  'rekap' ||
  'produk' => r.businessBooks.isNotEmpty,
  'surat' => r.goals.any((g) => g.done && g.extra['surat'] != null),
  'papan52' => r.goals.any((g) => g.extra['weeks'] != null),
  _ => true,
};

/// Keranjang berisi semua produk usaha dalam jumlah besar.
Cart worstCart(Repository r) {
  final c = Cart(discount: 1);
  for (final p in r.productsOf(r.businessBooks.first.id)) {
    c.add(p);
    c.lines.last.qty = 12345.75;
  }
  return c;
}

/// Mutasi dengan nominal belasan digit dan keterangan panjang.
Statement worstStatement(Repository r) => Statement(
  account: '1234567890123456',
  bank: 'BCA',
  guessedSigns: 3,
  rows: [
    for (var i = 1; i <= 6; i++)
      StatementRow(
        date: DateTime(2026, 11, i, 23, 59),
        hasTime: true,
        amount: (i.isEven ? 1 : -1) * 123456789012345,
        balance: 987654321098765,
        raw:
            'TRSF E-BANKING DB 0212/FTSCY/WS95051 PEMBAYARAN SEWA RUKO TAHUNAN PT MAJU TERUS PANTANG MUNDUR SEJAHTERA $i',
      ),
    // Baris yang sudah tercatat.
    for (final t in r.txns.where((t) => t.accountId != null).take(2))
      StatementRow(
        date: t.occurredAt,
        amount: accountDelta(t, r.accounts.first.id),
        raw: t.memo.isEmpty ? 'Tanpa catatan' : t.memo,
      ),
  ],
);

/// Transaksi terpanjang, untuk rincian.
Txn? longestTxn(Repository r) => r.allTxns.isEmpty
    ? null
    : r.allTxns.reduce((a, b) => b.memo.length > a.memo.length ? b : a);
