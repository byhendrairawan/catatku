import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/invest_ops.dart';
import '../../data/models.dart';
import '../../data/txn_links.dart';
import '../../domain/invest.dart' show fmtUnits;
import '../../domain/errors.dart';
import '../../domain/pocket.dart' show withPocket;
import '../../domain/salary.dart';
import '../../platform/attach.dart';
import '../../platform/sync.dart';
import '../widgets/common.dart';
import '../widgets/paper.dart';
import '../widgets/sum_row.dart';
import 'proof_sheets.dart' show ProofAction, askProof, pickProof, showReceipt;
import 'items_sheet.dart' show itemLabel;
import 'reimburse_sheet.dart';
import 'salary_pay_sheet.dart';
import 'txn_editor.dart';

/// Detail satu transaksi, dengan tombol ubah, arsip, bookmark, dan hapus.
Future<void> openTxnDetail(BuildContext context, Txn t) =>
    showPanel(context, (_) => TxnDetail(id: t.id), maxWidth: 520);

/// Minta konfirmasi lalu hapus. Mengembalikan true bila jadi dihapus.
Future<bool> confirmDeleteTxn(BuildContext context, Txn t) async {
  final m = moneyOf(context);
  final r = context.repo;
  // Pasangan reimburse ikut berubah supaya saldo tetap seimbang.
  final incomes = t.kind == TxKind.expense
      ? r.reimbursementsOf(t.id)
      : const <Txn>[];
  final isRefund = t.reimburseOf != null;
  final ok = await showPop<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Hapus catatan ini?'),
      content: Text(
        '${t.kind == TxKind.transfer ? transferName(t) : (ctx.repo.category(t.categoryId)?.name ?? 'Catatan')} '
        '${m.tight(t.amount)} pada ${fdate(t.occurredAt)} akan dihapus dari semua perangkat.'
        '${incomes.isEmpty ? '' : ' Uang penggantian ${m.tight(incomes.fold(0, (a, x) => a + x.amount))} yang sudah dicatat masuk${incomes.length == 1 ? ' ke ${r.account(incomes.single.accountId)?.name ?? 'dompet'}' : ' dalam ${incomes.length} cicilan'} ikut dihapus.'}'
        '${t.investId == null ? '' : ' Catatan investasinya ikut dihapus.'}'
        '${salaryOf(r, t) == null ? '' : ' Sisa gaji yang belum dibayar bertambah lagi sebesar itu.'}'
        '${isRefund ? ' Reimburse-nya kembali menunggu diganti sebesar itu.' : ''}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Batal'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: ctx.c.expense),
          onPressed: () => Navigator.pop(ctx, true),
          child: const Text('Hapus'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  await deleteTxnWithUndo(context, t);
  return true;
}

/// Hapus dari baris yang digeser. Ditanya dulu hanya bila ada catatan lain
/// yang ikut berubah; selain itu cukup tombol Batalkan.
Future<void> swipeDeleteTxn(BuildContext context, Txn t) async {
  final linked =
      t.reimburseOf != null ||
      salaryOf(context.repo, t) != null ||
      t.investId != null ||
      t.invoiceId != null ||
      context.repo.reimbursementsOf(t.id).isNotEmpty;
  if (linked) {
    await confirmDeleteTxn(context, t);
  } else {
    await deleteTxnWithUndo(context, t);
  }
}

/// Menghapus [t] beserta pasangannya, dengan tombol Batalkan.
Future<void> deleteTxnWithUndo(BuildContext context, Txn t) async {
  final repo = context.repo;
  final messenger = ScaffoldMessenger.of(context);
  sfx(context, Sfx.pop);
  final snap = await deleteTxnLinked(repo, t);
  messenger.showSnackBar(
    SnackBar(
      content: Text(
        snap.length > 1 ? 'Catatan dan pasangannya dihapus' : 'Catatan dihapus',
      ),
      action: SnackBarAction(
        label: 'Batalkan',
        onPressed: () => restoreTxns(repo, snap),
      ),
    ),
  );
}

class TxnDetail extends StatelessWidget {
  const TxnDetail({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final t = r.txn(id);
    if (t == null || t.deleted) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Catatan tidak ditemukan atau sudah dihapus.'),
      );
    }
    final m = moneyOf(context);
    final isTr = t.kind == TxKind.transfer;
    final cat = r.category(t.categoryId);
    final parent = r.category(cat?.parentId);
    final catName = cat == null
        ? 'Tanpa kategori'
        : (parent == null ? cat.name : '${parent.name} › ${cat.name}');
    final paid = t.reimburse > 0 ? r.reimbursementsOf(t.id) : const <Txn>[];
    final salary = salaryOf(r, t);
    final rows = <(String, String)>[
      ('Tanggal', fday(t.occurredAt)),
      ('Waktu', ftime(t.occurredAt)),
      if (!isTr) ('Kategori', catName),
      if (t.foreign)
        ('Dicatat oleh', t.byName)
      else if (isTr)
        ('Dompet', transferRoute(r, t))
      else
        ('Dompet', withPocket(r.account(t.accountId), t.pocketId)),
      ('Buku', r.book(t.bookId)?.name ?? '—'),
      if (t.memo.isNotEmpty) ('Catatan', t.memo),
      if (t.loan)
        (
          'Pinjaman',
          t.kind == TxKind.income
              ? 'Tidak dihitung sebagai pemasukan'
              : 'Tidak dihitung sebagai belanja',
        ),
      if (t.reimburse == 1)
        ('Reimburse', paid.isEmpty ? 'Menunggu diganti' : 'Diganti sebagian'),
      if (t.reimburse == 2) ('Reimburse', 'Sudah diganti'),
      if (t.reimburse > 0 && t.reimburseFrom != null)
        ('Diganti oleh', t.reimburseFrom!),
      for (final x in paid.reversed)
        ('Masuk ${fshort(x.occurredAt)}', m(x.amount)),
      if (t.reimburse == 1 && paid.isNotEmpty) ('Sisa', m(r.reimburseLeft(t))),
      if (salary != null) ...[
        ('Bagian dari', salary.name),
        ('Belum dibayar', m(salaryStateOf(r, salary).left)),
      ],
      if (t.fxCurrency != null)
        ('Mata uang asing', '${t.fxCurrency} ${fmtUnits(t.fxAmount ?? 0)}'),
      if (r.vehicle(t.vehicleId) != null)
        ('Kendaraan', r.vehicle(t.vehicleId)!.name),
      for (final s in t.splits)
        ('Split · ${r.category(s.categoryId)?.name ?? '—'}', m(s.amount)),
      if (t.archived) ('Status', 'Diarsipkan'),
    ];
    final items = t.items;

    Future<void> toggle(void Function() f, String msg) async {
      f();
      await r.upsert(t);
      if (context.mounted) toast(context, msg);
    }

    Future<void> addProof() async {
      final a = await askProof(context, attached: false);
      if (a == null || !context.mounted) return;
      final ref = await pickProof(
        context,
        t.id,
        camera: a == ProofAction.camera,
      );
      if (ref == null) return;
      // Sinkron bisa mengganti barisnya selama pemilih gambar terbuka.
      final live = r.txn(t.id);
      if (live == null || live.deleted) return;
      live.attachment = ref;
      await r.upsert(live);
      if (context.mounted) toast(context, 'Bukti dilampirkan');
    }

    Future<void> fetchPhoto() => once(t, () async {
      var ok = false;
      try {
        ok = await SyncService.instance?.fetchPhoto(t) ?? false;
      } catch (e) {
        if (context.mounted) toast(context, friendlyError(e));
        return;
      }
      if (ok || !context.mounted) return;
      toast(
        context,
        SyncService.instance?.user == null
            ? 'Masuk ke Sinkronisasi dulu untuk mengambil fotonya'
            : 'Fotonya belum sampai di server. Buka Celengin di perangkat '
                  'yang membuatnya, lalu coba lagi.',
      );
    });

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Detail transaksi'),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: CustomPaint(
              painter: PaperPainter(
                color: context.c.surface,
                shadow: const Color(0x1F101828),
                line: context.c.dark ? context.c.line : null,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: IconTile(
                        icon: isTr
                            ? (t.investId == null ? 'swap' : 'invest')
                            : (cat?.icon ?? 'dots'),
                        color: isTr
                            ? (t.investId == null ? 0xFF6366F1 : 0xFF0CA678)
                            : (cat?.color ?? 0xFF94A3B8),
                        size: 56,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            isTr
                                ? transferName(t)
                                : (cat?.name ?? 'Tanpa kategori'),
                            maxLines: 2,
                            textAlign: TextAlign.center,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                              color: context.c.mute,
                            ),
                          ),
                        ),
                        if (t.bookmarked)
                          Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: Icon(
                              PhF.star,
                              size: 16,
                              color: context.c.gold,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    // Nominal di baris sendiri: nama kategori dan angka
                    // panjang tidak berebut tempat.
                    Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          isTr
                              ? m(t.amount)
                              : m(
                                  t.amount,
                                  sign: t.kind == TxKind.expense ? '-' : '+',
                                ),
                          style: TextStyle(
                            fontSize: 32,
                            letterSpacing: -.6,
                            fontWeight: FontWeight.w700,
                            color: t.kind == TxKind.income
                                ? context.c.income
                                : context.c.ink,
                            fontFeatures: moneyFeatures,
                          ),
                        ),
                      ),
                    ),
                    if (t.archived)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Center(
                          child: Pill('Arsip', color: context.c.mute),
                        ),
                      ),
                    const DashedRule(gap: 16),
                    for (final (k, v) in rows)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 96,
                              child: Text(
                                k,
                                style: TextStyle(color: context.c.mute),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                v,
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (items.isNotEmpty) ...[
                      const DashedRule(),
                      Text(
                        '${items.length} barang',
                        style: TextStyle(color: context.c.mute),
                      ),
                      const SizedBox(height: 4),
                      for (final i in items) SumRow(itemLabel(i), m(i.price)),
                    ],
                    if (t.reimburse == 1)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: FilledButton.tonalIcon(
                          onPressed: () => openReimbursePay(context, t),
                          icon: const Icon(PhB.check, size: 18),
                          label: const Text('Catat penggantian'),
                        ),
                      ),
                    if (salary != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: FilledButton.tonalIcon(
                          onPressed: () => openSalary(context, salary.id),
                          icon: const Icon(PhB.handCoins, size: 18),
                          label: const Text('Lihat cicilan gaji'),
                        ),
                      ),
                    if (t.attachment != null) ...[
                      const DashedRule(),
                      Center(
                        child: Semantics(
                          button: true,
                          label: 'Lihat bukti transaksi',
                          child: GestureDetector(
                            onTap: () => showReceipt(context, t.attachment!),
                            child: ClipRRect(
                              borderRadius: context.look.small,
                              child: SizedBox(
                                width: 96,
                                height: 96,
                                child: receiptImage(t.attachment!),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (t.attachment == null && t.photo != null) ...[
                      const DashedRule(),
                      Center(
                        child: TextButton.icon(
                          onPressed: fetchPhoto,
                          icon: const Icon(PhB.image, size: 18),
                          label: const Text('Ambil bukti dari perangkat lain'),
                        ),
                      ),
                    ],
                    if (!t.hasPhoto && !t.foreign) ...[
                      const DashedRule(),
                      Center(
                        child: TextButton.icon(
                          onPressed: addProof,
                          icon: const Icon(PhB.camera, size: 18),
                          label: const Text('Tambah bukti'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: t.foreign
                ? Text(
                    'Hanya ${t.byName} yang bisa mengubah atau menghapus '
                    'catatan ini.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: context.c.mute),
                  )
                : Row(
                    children: [
                      _Action(
                        icon: PhR.pencilSimple,
                        label: 'Ubah',
                        onTap: () {
                          Navigator.pop(context);
                          openTxnEditor(context, existing: t);
                        },
                      ),
                      _Action(
                        icon: PhR.archive,
                        label: t.archived ? 'Keluarkan' : 'Arsip',
                        active: t.archived,
                        onTap: () => toggle(
                          () => t.archived = !t.archived,
                          t.archived
                              ? 'Dikeluarkan dari arsip'
                              : 'Diarsipkan. Lihat di Pengaturan › Arsip',
                        ),
                      ),
                      _Action(
                        icon: t.bookmarked ? PhF.star : PhR.star,
                        label: 'Bookmark',
                        active: t.bookmarked,
                        onTap: () => toggle(
                          () => t.bookmarked = !t.bookmarked,
                          t.bookmarked
                              ? 'Bookmark dilepas'
                              : 'Ditandai bookmark',
                        ),
                      ),
                      _Action(
                        icon: PhR.trash,
                        label: 'Hapus',
                        danger: true,
                        onTap: () async {
                          final nav = Navigator.of(context);
                          if (await confirmDeleteTxn(context, t)) nav.pop();
                        },
                      ),
                    ],
                  ),
          ),
        ),
      ],
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.danger = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active, danger;
  @override
  Widget build(BuildContext context) {
    final fg = danger
        ? context.c.expense
        : (active ? context.c.onBrand : context.c.ink);
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Material(
          color: active ? context.c.brand : context.c.soft,
          borderRadius: context.look.small,
          child: InkWell(
            borderRadius: context.look.small,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                children: [
                  Icon(icon, size: 22, color: fg),
                  const SizedBox(height: 4),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: fg,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
