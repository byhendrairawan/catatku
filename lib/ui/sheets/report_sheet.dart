import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/scope.dart';
import '../../domain/calc.dart';
import '../../domain/errors.dart';
import '../../platform/files.dart';
import '../../platform/report.dart' deferred as report;
import '../widgets/common.dart';
import 'form_parts.dart';

Future<void> openReport(BuildContext context) async {
  final r = context.repo;
  final now = DateTime.now();
  final s = r.settings;
  // Nama bulan mengikuti awal periodenya, sama seperti judul Beranda, supaya
  // tetap cocok bila bulan dimulai dari tanggal gajian.
  DateRange monthOf(int back) => periodRange(
    PeriodType.month,
    -back,
    now,
    monthStart: s.monthStart,
    weekStart: s.weekStart,
  );
  String monthName(DateRange x) =>
      '${bulanPanjang[x.start.month - 1]} ${x.start.year}';
  final options = <(int, String)>[
    for (var i = 0; i < 6; i++) (i, 'Bulan ${monthName(monthOf(i))}'),
    (100, 'Tahun ${now.year}'),
    (101, 'Tahun ${now.year - 1}'),
  ];
  final pick = await choose<int>(context, 'Laporan PDF', options, -1);
  if (pick == null || !context.mounted) return;
  final yearly = pick >= 100;
  final DateRange range;
  final String title;
  if (yearly) {
    final y = pick == 100 ? now.year : now.year - 1;
    range = DateRange(DateTime(y, 1, 1), DateTime(y, 12, 31));
    title = 'Laporan Tahun $y';
  } else {
    range = monthOf(pick);
    title = 'Laporan ${monthName(range)}';
  }
  toast(context, 'Menyiapkan laporan…');
  try {
    await report.loadLibrary();
    final bytes = await report.buildReport(
      r,
      range,
      title: title,
      yearly: yearly,
    );
    final name = '${title.toLowerCase().replaceAll(' ', '-')}.pdf';
    final ok = await saveFile(name, bytes, mime: 'application/pdf');
    if (ok && context.mounted) toast(context, 'Laporan disimpan: $name');
  } catch (e) {
    if (context.mounted) {
      toast(context, 'Gagal membuat laporan. ${friendlyError(e)}');
    }
  }
}
