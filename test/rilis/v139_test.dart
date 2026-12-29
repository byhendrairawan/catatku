// v1.39: Beranda ringkas, layar Catat lebih lega, Pengaturan pendek, dan warna
// anggaran yang tidak menyesatkan.
import 'package:catatku/core/theme.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/main.dart';
import 'package:catatku/ui/shell.dart';
import 'package:catatku/ui/sheets/budget_sheets.dart';
import 'package:catatku/ui/sheets/txn_editor.dart';
import 'package:catatku/ui/widgets/common.dart';
import 'package:catatku/ui/widgets/txn_list.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

import '../fixtures/surfaces.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  late Repository r;
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
  }

  Future<void> open(WidgetTester t, {double height = 844, int tab = 0}) async {
    t.view.physicalSize = Size(390, height);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    r = (await t.runAsync(
      () => Repository.open(
        () => newDatabaseFactoryMemory().openDatabase('t.db'),
      ),
    ))!;
    r.settings.onboarded = true;
    await t.pumpWidget(CatatkuApp(repo: r));
    t.state<ShellState>(find.byType(Shell)).go(tab);
    await settle(t);
  }

  testWidgets('Beranda: transaksi terbaru mulai terlihat di layar pertama', (
    t,
  ) async {
    await open(t);
    expect(t.getSize(find.byType(HeroCard)).height, lessThan(290));
    // Sebelumnya sekitar 1.045 px; di sini masih ada ajakan data contoh.
    expect(t.getTopLeft(find.byType(TxnList)).dy, lessThan(770));
    // Data contoh dan kilas balik tidak tampil bersamaan.
    expect(find.textContaining('Ini data contoh'), findsOneWidget);
    expect(find.textContaining('Kilas balik 20'), findsNothing);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Beranda: "Perlu diurus" bisa dibuka semua', (t) async {
    await open(t, height: 2000);
    final more = find.textContaining(RegExp(r'^\d+ lainnya$'));
    expect(more, findsOneWidget);
    final n = int.parse(t.widget<Text>(more).data!.split(' ').first);
    final before = t.getTopLeft(find.byType(TxnList)).dy;
    await t.tap(more);
    await t.pump();
    expect(find.text('Ringkas'), findsOneWidget);
    expect(
      t.getTopLeft(find.byType(TxnList)).dy - before,
      greaterThan(40.0 * n),
    );
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Catat: dua baris kategori terlihat, cari lewat tombol', (
    t,
  ) async {
    await open(t);
    openTxnEditor(t.element(find.byType(Shell))).ignore();
    await settle(t);
    final grid = t.getRect(
      find.descendant(
        of: find.byType(TxnEditor),
        matching: find.byType(GridView),
      ),
    );
    final view = t.getRect(
      find
          .ancestor(
            of: find.byType(GridView),
            matching: find.byType(SingleChildScrollView),
          )
          .first,
    );
    // Satu baris 96 px, jarak 8 px.
    expect(view.bottom - grid.top, greaterThanOrEqualTo(200));

    // Sebelum memilih: yang sering dipakai. Sesudah memilih: subkategorinya.
    expect(find.text('Subkategori'), findsNothing);
    final root = r.rootsOf(TxKind.expense)[1];
    await t.tap(
      find
          .descendant(of: find.byType(GridView), matching: find.text(root.name))
          .first,
    );
    await t.pump();
    expect(find.text('${root.name} (umum)'), findsOneWidget);

    expect(find.byTooltip('Tutup pencarian'), findsNothing);
    await t.tap(find.byTooltip('Cari kategori'));
    await t.pump();
    expect(find.byTooltip('Tutup pencarian'), findsOneWidget);
    await t.tap(find.byTooltip('Tutup pencarian'));
    await t.pump();
    expect(find.byTooltip('Tutup pencarian'), findsNothing);
    Navigator.of(t.element(find.byType(TxnEditor))).pop();
    await settle(t);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Pengaturan: alat hanya muncul saat dicari', (t) async {
    await open(t, height: 6000, tab: 4);
    const tools = [
      'Reimburse', 'Patungan', 'Daftar keinginan', //
      'Cek kesehatan keuangan', 'Bagi gaji', 'Arisan', 'Daftar belanja',
      'Rencana acara', 'Kas bersama', 'Bandingkan bulan',
      'Simulasi masa depan', 'Simulasi cicilan', 'Rencana lunas utang', 'Tag',
      'Riwayat', 'Struk bulanan', 'Kilas balik', 'Laporan PDF',
      'Rekap SPT Tahunan', 'Hitung sedekah', 'Kalkulator zakat',
      'Mode usaha', 'Target',
      'Anggaran', 'Utang & piutang', 'Investasi', 'Perkiraan saldo',
    ];
    // Baris yang jarang dipakai dilipat sejak v1.42.
    await t.tap(find.text('Bookmark, arsip, dan profil awal'));
    await t.pump();
    for (final x in [
      'Semua fitur', 'Kategori', 'Buku', 'Bookmark', 'Arsip', //
      'Tempat sampah',
      'Tagihan & langganan',
      'Cadangkan ke berkas',
      'Impor mutasi bank',
    ]) {
      expect(find.text(x), findsOneWidget, reason: x);
    }
    for (final x in tools) {
      expect(find.text(x), findsNothing, reason: x);
    }
    for (final x in tools) {
      await t.enterText(find.byType(TextField).last, x);
      await t.pump();
      expect(
        find.descendant(of: find.byType(ListTile), matching: find.text(x)),
        findsOneWidget,
        reason: x,
      );
    }
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Anggaran di Rencana: hijau, kuning, merah', (t) async {
    await open(t, height: 3000, tab: 2);
    await t.tap(find.text('Anggaran'));
    await settle(t);
    final c = t.element(find.byType(BudgetList)).c;
    final want = <Color>[
      for (final b in r.budgets)
        switch (r.usageOf(b, DateTime.now()).ratio(b.limit)) {
          >= 1 => c.expense,
          >= .8 => c.gold,
          _ => c.income,
        },
    ];
    final got = [
      for (final p in t.widgetList<ProgressBar>(
        find.descendant(
          of: find.byType(BudgetList),
          matching: find.byType(ProgressBar),
        ),
      ))
        p.color,
    ];
    expect(got, want);
    expect(want, contains(c.income));
    await t.pump(const Duration(seconds: 6));
  });
}
