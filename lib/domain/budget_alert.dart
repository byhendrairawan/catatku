import 'budget_forecast.dart' show forecastOne;
import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'month.dart';

/// Anggaran yang pemakaiannya baru melewati 80% atau 100%.
typedef BudgetAlert = ({String key, String title, String body});

/// Batas yang sudah dilewati tiap anggaran pada periode berjalan.
List<BudgetAlert> budgetAlerts(
  Repository r,
  DateTime now,
  String Function(int) money,
) {
  final out = <BudgetAlert>[];
  for (final b in r.budgets) {
    final u = r.usageOf(b, now);
    if (u.cap(b.limit) <= 0 || !u.range.contains(now)) continue;
    final p = u.ratio(b.limit) * 100;
    if (p < 80) {
      // Peringatan dini: belum 80%, tapi dengan kecepatan sekarang habis
      // sebelum periodenya selesai. Dikirim sekali per periode.
      final f = forecastOne(b, u.cap(b.limit), u.spent, u.range, now);
      final d = f?.runOut;
      if (d != null && p >= 50) {
        out.add((
          key: 'budget:${b.id}:${ymd(u.range.start)}:soon',
          title:
              'Anggaran ${clipText(b.name, 40)} kemungkinan habis ${fshort(d)}',
          body:
              'Sudah ${p.floor()}% terpakai, periodenya sampai '
              '${fshort(u.range.end)}.',
        ));
      }
      continue;
    }
    final over = p >= 100;
    final left = u.cap(b.limit) - u.spent;
    final name = clipText(b.name, 40);
    out.add((
      key: 'budget:${b.id}:${ymd(u.range.start)}:${over ? 100 : 80}',
      title: over
          ? (left < 0 ? 'Anggaran $name terlampaui' : 'Anggaran $name habis')
          : 'Anggaran $name sudah ${p.floor()}%',
      body: over
          ? (left < 0
                ? 'Lebih ${money(-left)} dari batas ${money(u.cap(b.limit))}.'
                : 'Batas ${money(u.cap(b.limit))} sudah terpakai semua.')
          : 'Sisa ${money(left)} sampai ${fshort(u.range.end)}.',
    ));
  }
  return out;
}

/// Pesan setelah [t] disimpan bila anggarannya hampir atau sudah habis. Null
/// bila masih longgar atau [t] bukan belanja pribadi.
String? budgetWarning(Repository r, Txn t, DateTime now) {
  if (t.kind != TxKind.expense || !t.personal) return null;
  final cats = {for (final (c, _) in t.parts) ?c};
  // Belanja buku usaha tidak ikut anggaran semua buku (lihat usageOf).
  final biz = businessOnly(r).contains(t.bookId);
  for (final b in r.budgets) {
    // Anggaran buku lain tidak terpengaruh catatan ini.
    if (b.bookId != null && b.bookId != t.bookId) continue;
    if (b.bookId == null && biz) continue;
    final ids = b.items.map((e) => e.categoryId).toSet();
    if (ids.isNotEmpty &&
        !cats.any((c) => ids.contains(c) || ids.contains(r.parentMap[c]))) {
      continue;
    }
    final u = r.usageOf(b, now);
    final cap = u.cap(b.limit);
    if (cap <= 0 || !u.range.contains(t.occurredAt)) continue;
    // Dibulatkan ke bawah: 99,6% belum terlampaui.
    final p = (u.ratio(b.limit) * 100).floor();
    if (u.spent > cap) return 'Anggaran "${b.name}" terlampaui ($p%)';
    if (u.spent == cap) return 'Anggaran "${b.name}" habis';
    if (p >= 80) return 'Anggaran "${b.name}" sudah $p%';
  }
  return null;
}

/// Yang belum pernah diberitahukan. Pemeriksaan pertama hanya mencatat keadaan
/// sekarang, supaya anggaran yang sudah lama lewat batas tidak muncul
/// bersamaan. Mengembalikan daftar kunci baru untuk disimpan, null bila sama.
(List<BudgetAlert>, List<String>?) newBudgetAlerts(
  List<BudgetAlert> all,
  Object? shown,
) {
  final old = shown is List ? [...shown.whereType<String>()] : null;
  final seen = {...?old};
  final fresh = [
    for (final a in all)
      if (!seen.contains(a.key)) a,
  ];
  if (old != null && fresh.isEmpty) return (const [], null);
  for (final a in all) {
    seen
      ..add(a.key)
      // Yang sudah habis lalu turun ke 90% tidak perlu diingatkan lagi.
      ..add(a.key.replaceFirst(RegExp(r':100$'), ':80'));
  }
  final keep = seen.toList();
  return (
    old == null ? const [] : fresh,
    keep.length > 200 ? keep.sublist(keep.length - 200) : keep,
  );
}
