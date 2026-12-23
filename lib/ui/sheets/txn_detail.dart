import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/invest_ops.dart';
import '../../data/models.dart';
import '../../data/txn_links.dart';
import '../../platform/attach.dart';
import '../widgets/common.dart';
import 'extras.dart' show showReceipt;
import 'txn_editor.dart';

/// Detail satu transaksi, dengan tombol ubah, arsip, bookmark, dan hapus.
Future<void> openTxnDetail(BuildContext context, Txn t) =>
    showPanel(context, (_) => TxnDetail(id: t.id), maxWidth: 520);

/// Minta konfirmasi lalu hapus. Mengembalikan true bila jadi dihapus.
Future<bool> confirmDeleteTxn(BuildContext context, Txn t) async {
  final m = moneyOf(context);
  final r = context.repo;
  // Pasangan reimburse ikut berubah supaya saldo tetap seimbang.
  final income = t.kind == TxKind.expense ? reimburseIncomeOf(r, t.id) : null;
  final isRefund = t.reimburseOf != null;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Hapus catatan ini?'),
      content: Text(
        '${t.kind == TxKind.transfer ? transferName(t) : (ctx.repo.category(t.categoryId)?.name ?? 'Catatan')} '
        '${m(t.amount)} pada ${fdate(t.occurredAt)} akan dihapus dari semua perangkat.'
        '${income == null ? '' : ' Uang penggantian ${m(income.amount)} yang sudah dicatat masuk ke ${r.account(income.accountId)?.name ?? 'dompet'} ikut dihapus.'}'
        '${t.investId == null ? '' : ' Catatan investasinya ikut dihapus.'}'
        '${isRefund ? ' Pengeluaran reimburse-nya kembali berstatus menunggu diganti.' : ''}',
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
  return true;
}

class TxnDetail extends StatelessWidget {
  const TxnDetail({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final t = r.allTxns.where((x) => x.id == id).firstOrNull;
    if (t == null) {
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
    final rows = <(String, String)>[
      ('Tanggal', fday(t.occurredAt)),
      ('Waktu', ftime(t.occurredAt)),
      if (!isTr) ('Kategori', catName),
      if (isTr)
        ('Akun', transferRoute(r, t))
      else
        ('Dompet', r.account(t.accountId)?.name ?? '—'),
      ('Buku', r.book(t.bookId)?.name ?? '—'),
      if (t.memo.isNotEmpty) ('Catatan', t.memo),
      if (t.reimburse == 1) ('Reimburse', 'Menunggu diganti'),
      if (t.reimburse == 2) ('Reimburse', 'Sudah diganti'),
      if (t.fxCurrency != null)
        ('Mata uang asing', '${t.fxCurrency} ${t.fxAmount}'),
      if (r.vehicle(t.vehicleId) != null)
        ('Kendaraan', r.vehicle(t.vehicleId)!.name),
      for (final s in t.splits)
        ('Split · ${r.category(s.categoryId)?.name ?? '—'}', m(s.amount)),
      if (t.archived) ('Status', 'Diarsipkan'),
    ];

    Future<void> toggle(void Function() f, String msg) async {
      f();
      await r.upsert(t);
      if (context.mounted) toast(context, msg);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Detail transaksi'),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconTile(
                      icon: isTr
                          ? (t.investId == null ? 'swap' : 'invest')
                          : (cat?.icon ?? 'dots'),
                      color: isTr
                          ? (t.investId == null ? 0xFF6366F1 : 0xFF0CA678)
                          : (cat?.color ?? 0xFF94A3B8),
                      size: 56,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  isTr
                                      ? transferName(t)
                                      : (cat?.name ?? 'Tanpa kategori'),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 17,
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
                          if (t.archived)
                            Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Pill('Arsip', color: context.c.mute),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // Nominal di baris sendiri: nama kategori dan angka panjang
                // tidak berebut tempat.
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    isTr
                        ? m(t.amount)
                        : m(
                            t.amount,
                            sign: t.kind == TxKind.expense ? '-' : '+',
                          ),
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      color: t.kind == TxKind.income
                          ? context.c.income
                          : (t.kind == TxKind.expense
                                ? context.c.expense
                                : context.c.ink),
                      fontFeatures: moneyFeatures,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                for (final (k, v) in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 130,
                          child: Text(
                            k,
                            style: TextStyle(
                              color: context.c.mute,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            v,
                            textAlign: TextAlign.right,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (t.attachment != null) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: GestureDetector(
                      onTap: () => showReceipt(context, t.attachment!),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: SizedBox(
                          width: 72,
                          height: 72,
                          child: receiptImage(t.attachment!),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Row(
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
                    t.bookmarked ? 'Bookmark dilepas' : 'Ditandai bookmark',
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
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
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
