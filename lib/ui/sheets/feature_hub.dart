import 'dart:async';

import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/feature_guide.dart' show guideFor;
import '../screens/assets_screen.dart';
import '../screens/business_screen.dart';
import '../screens/history_screen.dart';
import '../screens/invest_screen.dart';
import '../screens/recap_screen.dart';
import '../../platform/ocr.dart';
import '../../platform/voice.dart';
import '../widgets/common.dart';
import '../widgets/guard.dart';
import '../widgets/paper_folder.dart';
import 'arisan_sheet.dart';
import 'assistant_sheet.dart';
import 'compare_sheet.dart';
import 'event_sheet.dart';
import 'txn_sheets.dart';
import 'quick_entry_sheet.dart';
import 'report_sheet.dart';
import 'forecast_sheet.dart';
import 'future_sheet.dart';
import 'guard_sheet.dart';
import 'health_sheet.dart';
import 'kas_sheet.dart';
import 'level_sheet.dart';
import 'watch_sheet.dart';
import 'loan_sheet.dart';
import 'money_plan_sheets.dart';
import 'chart_sheets.dart';
import 'life_sheets.dart';
import 'plan_tool_sheets.dart';
import 'form_parts.dart';
import 'budget_sheets.dart';
import 'recurring_sheets.dart';
import 'patungan_sheet.dart';
import 'goal_extras.dart';
import 'goal_sheets.dart';
import 'guide_sheet.dart';
import 'debt_sheets.dart';
import 'rule_sheet.dart';
import 'salary_pay_sheet.dart';
import 'salary_sheet.dart';
import 'sedekah_sheet.dart';
import 'shared_sheet.dart';
import 'shop_sheet.dart';
import 'statement_sheet.dart';
import 'cipi_sheet.dart';
import 'story_sheet.dart';
import 'struk_sheet.dart';
import 'tax_sheet.dart';
import 'txn_editor.dart';
import 'voice_sheet.dart';
import 'wallet_sheet.dart';
import 'wealth_sheet.dart';
import 'wish_sheet.dart';
import 'zakat_sheet.dart';

/// Satu pintu ke semua alat, supaya tidak perlu dicari di Pengaturan.
Future<void> openFeatures(BuildContext c) =>
    showPanel(c, (_) => const FeatureHub());

/// Satu alat: nama, ikon, warna, dan cara membukanya.
typedef FeatureTool = (String, String, int, void Function(BuildContext));
typedef _Tool = FeatureTool;

/// Kata lain yang mungkin dicari untuk satu alat.
const _alias = {
  'Gaji dicicil': 'upah bertahap sisa belum dibayar cicil kantor payroll',
  'Catat cepat': 'kalimat tempel',
  'Catat suara': 'bicara mikrofon rekam ucap',
  'Aturan otomatis': 'kategori tag dompet kata indomaret alfamart gojek robot',
  'Transfer': 'pindah saldo top up tarik tunai',
  'Patungan': 'split bill bagi tagihan',
  'Daftar belanja': 'pasar warung',
  'Buku bersama': 'keluarga pasangan suami istri berbagi undang',
  'Kas bersama': 'iuran rt kelas komunitas',
  'Impor mutasi': 'bank e-statement rekening koran pdf csv',
  'Cocokkan saldo':
      'selisih rekonsiliasi beda uang dompet bank kas penyesuaian',
  'Bagi gaji': '50/30/20 alokasi',
  'Target': 'tabungan nabung',
  'Anggaran': 'budget batas belanja',
  'Keinginan': 'wishlist beli',
  'Tagihan': 'langganan rutin berulang listrik internet sewa streaming',
  'Acara': 'nikah mudik syukuran',
  'Simulasi cicilan': 'kpr kredit pinjaman bunga paylater',
  'Masa depan': 'pensiun dana sekolah',
  'Bebas finansial': 'fire pensiun dini financial freedom passive income',
  'Mampu cicil': 'kpr kredit rumah motor mobil dsr batas cicilan',
  'Bagi bonus & THR': 'thr bonus gaji ke-13 rezeki tambahan',
  'Bocor halus': 'kopi jajan latte pengeluaran kecil boros',
  'Biaya hidup': 'inflasi kenaikan harga tahun lalu',
  'Bertahan tanpa gaji':
      'resign berhenti kerja pindah kota dana darurat runway',
  'Tabel cicilan': 'amortisasi kpr pokok bunga pelunasan dipercepat',
  'Dana tagihan tahunan':
      'pajak kendaraan stnk asuransi iuran tahunan sinking fund',
  'Cicilan kartu': 'cicilan 0% kartu kredit paylater tenor',
  'Toko termurah': 'bandingkan harga toko struk hemat belanja',
  'Tonggak kekayaan': 'milestone kekayaan bersih net worth target',
  'Kalender arus kas': 'jadwal gaji tagihan saldo harian bulan depan',
  'Aliran uang': 'sankey diagram pemasukan pengeluaran ke mana uang',
  'Kalender belanja': 'heatmap setahun hari boros hari tanpa belanja',
  'Peta kategori': 'treemap kotak porsi kategori',
  'Cerita bulanan': 'story instagram slide rangkuman bulan bagikan',
  'Perjalanan': 'liburan mudik trip wisata anggaran jalan-jalan',
  'Proteksi': 'asuransi bpjs polis premi jiwa kesehatan',
  'Cek kesehatan': 'skor keuangan dana darurat',
  'Peringatan belanja':
      'boros jajan kopi ngopi kos mahal warning kurangi batas wajar',
  'Level belanja': 'boros hemat julukan laporan akhir bulan',
  'Kilas balik': 'rekap tahunan',
  'Perkiraan': 'saldo prediksi bagaimana kalau simulasi beli',
  'Penjaga catatan': 'salah ketik kembar ganda duplikat nol aneh janggal',
  'Riwayat': 'cari transaksi catatan',
  'Asisten': 'ai tanya chat',
  'Laporan PDF': 'cetak ekspor',
  'Aset & liabilitas': 'barang harta penyusutan hp laptop motor mobil rumah tanah neraca kekayaan bersih',
  'Level kekayaan': 'desil dessil kelas menengah miskin kaya juragan sultan crazy rich peringkat',
  'Investasi': 'emas saham reksa dana deposito kripto sbn obligasi portofolio dividen kupon bunga p2p dplk rebalancing alokasi nabung rutin',
  'Utang': 'hutang piutang pinjaman cicilan',
  'Rencana lunas': 'utang snowball',
  'Reimburse': 'kantor ganti uang',
  'Rekap SPT': 'pajak coretax pph ptkp npwp harta lapor',
  'Sedekah': 'infak wakaf amal donasi persen',
  'Zakat': 'mal penghasilan fitrah nisab',
  'Usaha': 'bisnis nota stok kasir laba',
};

/// Semua alat per kelompok, sama dengan yang tampil di Semua fitur.
List<(String, List<FeatureTool>)> featureGroups({required bool simple}) => [
  (
    'Catat',
    [
      ('Catat cepat', 'quick', 0xFFF59F00, openQuickEntry),
      if (ocrSupported)
        (
          'Scan struk',
          'receipt',
          0xFF0F5C4D,
          (c) => openTxnEditor(c, kind: TxKind.expense, scan: true),
        ),
      if (Voice.supported) ('Catat suara', 'mic', 0xFFE5484D, openVoice),
      (
        'Transfer',
        'swap',
        0xFF6366F1,
        (c) => openTxnEditor(c, kind: TxKind.transfer),
      ),
      ('Patungan', 'split', 0xFFE64980, openPatungan),
      ('Daftar belanja', 'cart', 0xFFD6336C, openShopping),
      ('Kas bersama', 'people', 0xFF1C7ED6, openKas),
      ('Buku bersama', 'book', 0xFF0F5C4D, openSharedBooks),
      ('Impor mutasi', 'bank', 0xFF1C7ED6, openStatementImport),
      ('Cocokkan saldo', 'scales', 0xFF0CA678, openReconcilePick),
      ('Aturan otomatis', 'robot', 0xFF7048E8, openRules),
    ],
  ),
  (
    'Rencanakan',
    [
      ('Bagi gaji', 'brief', 0xFF7048E8, openSalarySplit),
      ('Gaji dicicil', 'coins', 0xFF0CA678, openSalaries),
      ('Target', 'piggy', 0xFF0CA678, openGoals),
      ('52 minggu', 'calcheck', 0xFF0CA678, openWeekSave),
      ('Anggaran', 'pie', 0xFF0F5C4D, openBudgets),
      ('Keinginan', 'bag', 0xFFE64980, openWishes),
      ('Tagihan', 'cal', 0xFF1C7ED6, openBills),
      ('Acara', 'party', 0xFFAE3EC9, openEvents),
      ('Arisan', 'arisan', 0xFFAE3EC9, openArisans),
      ('Simulasi cicilan', 'percent', 0xFFE8590C, openLoan),
      ('Masa depan', 'hourglass', 0xFFF59F00, (c) => openFuture(c)),
      ('Bebas finansial', 'rocket', 0xFF0CA678, openFreedom),
      ('Mampu cicil', 'credit', 0xFFE8590C, openAffordable),
      ('Bagi bonus & THR', 'amplop', 0xFF0CA678, openBonus),
      ('Perjalanan', 'plane', 0xFF1C7ED6, openTrips),
      ('Bertahan tanpa gaji', 'umbrella', 0xFF1C7ED6, openRunway),
      ('Tabel cicilan', 'list', 0xFFE8590C, openAmortization),
      ('Dana tagihan tahunan', 'cal', 0xFF1C7ED6, openYearlyBills),
    ],
  ),
  (
    'Lihat hasilnya',
    [
      ('Cek kesehatan', 'health', 0xFFE64980, openHealth),
      ('Peringatan belanja', 'warn', 0xFFE8590C, openWatch),
      ('Level belanja', 'medal', 0xFFF59F00, openSpendLevel),
      ('Struk bulanan', 'receipt', 0xFF0F5C4D, openStruk),
      ('Cerita mingguan', 'book', 0xFF0CA678, openWeekStory),
      ('Kilas balik', 'sparkle', 0xFF9C2A6E, openRecap),
      ('Bandingkan bulan', 'scales', 0xFF1C7ED6, openCompare),
      ('Perkiraan', 'trend', 0xFF0CA678, openForecast),
      ('Bocor halus', 'coin', 0xFFE8590C, openLeaks),
      ('Biaya hidup', 'trend', 0xFFD92D20, openLivingCost),
      ('Toko termurah', 'bag', 0xFF0CA678, openCheapest),
      ('Tonggak kekayaan', 'flag', 0xFFF59F00, openMilestones),
      ('Kalender arus kas', 'cal', 0xFF0CA678, openCashCalendar),
      ('Aliran uang', 'swap', 0xFF7048E8, openMoneyFlow),
      ('Kalender belanja', 'calcheck', 0xFFE8590C, openYearHeat),
      ('Peta kategori', 'grid', 0xFF1C7ED6, openTreemap),
      ('Cerita bulanan', 'book', 0xFF9C2A6E, openMonthStory),
      ('Riwayat', 'list', 0xFF1C7ED6, openHistory),
      ('Penjaga catatan', 'shield', 0xFF0CA678, openGuard),
      if (!simple) ('Asisten', 'asisten', 0xFF7048E8, openAssistant),
      ('Baju Cipi', 'shirt', 0xFF0CA678, openWardrobe),
      ('Tag', 'hash', 0xFF7048E8, openTags),
      (
        'Laporan PDF',
        'pdf',
        0xFFD92D20,
        (c) async {
          if (await confirmIdentity(c, 'Buat laporan PDF') && c.mounted) {
            unawaited(openReport(c));
          }
        },
      ),
      ('Level kekayaan', 'crown', 0xFFF59F00, openWealth),
    ],
  ),
  (
    'Harta dan kewajiban',
    [
      ('Aset & liabilitas', 'home', 0xFF7048E8, openAssets),
      ('Investasi', 'invest', 0xFF0CA678, openInvestments),
      ('Utang', 'handcoins', 0xFFE8590C, openDebts),
      ('Rencana lunas', 'target', 0xFF7048E8, openPayoff),
      ('Proteksi', 'shield', 0xFF0CA678, openPolicies),
      ('Cicilan kartu', 'credit', 0xFFE8590C, openCardInstallments),
      ('Reimburse', 'receipt', 0xFF1C7ED6, openReimburse),
      ('Rekap SPT', 'scales', 0xFFF59F00, openTaxRecap),
      ('Sedekah', 'charity', 0xFF7048E8, openSedekah),
      if (!simple) ('Zakat', 'mosque', 0xFF0CA678, openZakat),
      if (!simple) ('Usaha', 'shop', 0xFF0F5C4D, openBusiness),
    ],
  ),
];

class FeatureHub extends StatefulWidget {
  const FeatureHub({super.key});
  @override
  State<FeatureHub> createState() => _FeatureHubState();
}

class _FeatureHubState extends State<FeatureHub> {
  String q = '';

  /// Semua kata yang dicari ada di nama alat, kelompok, atau kata lainnya.
  bool _match(String group, String name) {
    final hay =
        '$name $group ${_alias[name] ?? ''} ${guideFor(name)?.what ?? ''}'
            .toLowerCase();
    return q
        .toLowerCase()
        .split(' ')
        .where((w) => w.isNotEmpty)
        .every(hay.contains);
  }

  List<(String, List<_Tool>)> _groups(bool simple) =>
      featureGroups(simple: simple);

  /// Nama map yang sedang terbuka.
  String? _open;
  final _contents = GlobalKey();

  void _toggle(String title) {
    setState(() => _open = _open == title ? null : title);
    if (_open == null) return;
    // Di layar pendek isinya bisa muncul di bawah tepi laci.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final at = _contents.currentContext;
      if (at == null || !at.mounted) return;
      // Map di atasnya yang menutup bisa menggeser isi ini ke atas tepi layar.
      final box = at.findRenderObject()!;
      final top = RenderAbstractViewport.of(box).getOffsetToReveal(box, 0);
      final pos = Scrollable.of(at).position;
      // Isi yang lebih tinggi dari layar ditampilkan dari awalnya, supaya
      // alat pertama tidak tersembunyi di atas.
      final tall =
          box is RenderBox && box.size.height > pos.viewportDimension * .8;
      Scrollable.ensureVisible(
        at,
        alignmentPolicy: pos.pixels > top.offset || tall
            ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
            : ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        duration: MediaQuery.disableAnimationsOf(at)
            ? Duration.zero
            : const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
      );
    });
  }

  /// Warna tiap map diambil dari tema: warna utamanya dan tiga warna tab.
  Color _color(BuildContext context, String title) {
    final p = paletteOf(context.repo.settings.palette);
    return switch (title) {
      'Rencanakan' => p.tabs[1],
      'Lihat hasilnya' => p.tabs[0],
      'Harta dan kewajiban' => p.tabs[2],
      _ => p.light.brand,
    };
  }

  @override
  Widget build(BuildContext context) {
    final all = _groups(context.repo.settings.simple);
    final found = [
      for (final (title, tools) in all)
        if ([
              for (final t in tools)
                if (_match(title, t.$1)) t,
            ]
            case final hits when hits.isNotEmpty)
          (title, hits),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          'Semua fitur',
          trailing: IconButton(
            tooltip: 'Panduan & glosarium',
            onPressed: () => openGuide(context),
            icon: Icon(PhR.notebook, color: context.c.mute),
          ),
        ),
        panelBody([
          TextField(
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              prefixIcon: Icon(PhR.magnifyingGlass),
              hintText: 'Cari alat, mis. "utang" atau "pajak"',
            ),
            onChanged: (v) => setState(() => q = v),
          ),
          const SizedBox(height: 16),
          if (q.trim().isEmpty)
            _folders(all)
          else if (found.isEmpty)
            const EmptyState(
              icon: 'scan',
              mood: Mood.think,
              title: 'Alat tidak ditemukan',
              subtitle: 'Coba kata lain yang lebih umum',
            )
          else
            // Hasil pencarian langsung terlihat, tanpa membuka map.
            for (final (i, g) in found.indexed) ...[
              if (i > 0) const SizedBox(height: 20),
              Text(g.$1, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 12),
              _ToolGrid(g.$2),
            ],
        ]),
      ],
    );
  }

  Widget _folders(List<(String, List<_Tool>)> groups) => LayoutBuilder(
    builder: (context, box) {
      const gap = 16.0;
      final big = isBigText(context);
      final n = box.maxWidth >= 480 && !big
          ? 4
          : big && box.maxWidth < 320
          ? 1
          : 2;
      final w = ((box.maxWidth - (n - 1) * gap) / n).floorToDouble();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap,
        children: [
          for (var i = 0; i < groups.length; i += n) ...[
            Row(
              spacing: gap,
              children: [
                for (final (title, tools) in groups.skip(i).take(n))
                  SizedBox(
                    width: w,
                    child: PaperFolder(
                      name: title,
                      note: '${tools.length} alat',
                      color: _color(context, title),
                      icons: [for (final t in tools) (t.$2, t.$3)],
                      open: title == _open,
                      onTap: () => _toggle(title),
                    ),
                  ),
              ],
            ),
            for (final (j, (title, tools)) in groups.skip(i).take(n).indexed)
              if (title == _open)
                FadeIn(
                  key: ValueKey(title),
                  child: FolderContents(
                    key: _contents,
                    color: _color(context, title),
                    pointer: j * (w + gap) + w / 2,
                    child: _ToolGrid(tools),
                  ),
                ),
          ],
        ],
      );
    },
  );
}

class _ToolGrid extends StatelessWidget {
  const _ToolGrid(this.tools);
  final List<_Tool> tools;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final n = isBigText(context) ? 3 : (box.maxWidth >= 480 ? 6 : 4);
      return Wrap(
        runSpacing: 16,
        children: [
          for (final (name, icon, color, open) in tools)
            SizedBox(
              width: (box.maxWidth / n).floorToDouble(),
              child: Semantics(
                button: true,
                child: Pressable(
                  onTap: () {
                    // Tutup laci dulu, lalu buka dari halaman di bawahnya
                    // supaya Kembali tidak bertumpuk.
                    final nav = Navigator.of(context);
                    final host = nav.context;
                    nav.pop();
                    open(host);
                  },
                  child: Column(
                    children: [
                      IconTile(icon: icon, color: color, size: 48),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          name,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.25,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}
