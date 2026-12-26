import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/txn_links.dart';
import '../../platform/services.dart';
import '../widgets/common.dart';
import '../widgets/txn_list.dart';

/// Lama catatan disimpan di Tempat sampah sebelum dibersihkan permanen.
const _keepDays = 90;

/// Tempat sampah: catatan yang dihapus dan masih bisa dikembalikan.
Future<void> openTrash(BuildContext c) =>
    showPanel(c, (_) => const TrashSheet());

class TrashSheet extends StatelessWidget {
  const TrashSheet({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final now = DateTime.now();
    final list = trashedTxns(r, now: now);
    final empty = list.isEmpty
        ? null
        : LinkButton(
            'Kosongkan',
            color: context.c.expense,
            onPressed: () => _purge(context, list, all: true),
          );
    // Huruf besar: tombolnya pindah ke bawah supaya judul tidak terpotong.
    final below = isBigText(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          'Tempat sampah',
          subtitle: 'Catatan terhapus disimpan $_keepDays hari',
          trailing: below ? null : empty,
        ),
        if (below && empty != null)
          Padding(
            padding: const EdgeInsets.only(left: 10),
            child: Align(alignment: Alignment.centerLeft, child: empty),
          ),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: EmptyState(
              icon: 'trash',
              title: 'Tempat sampah kosong',
              subtitle: 'Catatan yang kamu hapus muncul di sini',
              mood: Mood.sleep,
            ),
          )
        else
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              itemCount: list.length,
              separatorBuilder: (_, _) =>
                  Divider(height: 1, color: context.c.line),
              itemBuilder: (context, i) => _row(context, list[i], now),
            ),
          ),
      ],
    );
  }

  Widget _row(BuildContext context, Txn t, DateTime now) {
    final r = context.repo;
    final left = _keepDays - now.difference(t.updatedAt.toLocal()).inDays;
    Future<void> restore() async {
      await restoreFromTrash(r, t);
      if (context.mounted) toast(context, 'Catatan dikembalikan');
    }

    return Padding(
      key: ValueKey(t.id),
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TxnTile(t, showDate: true, onTap: restore),
          Padding(
            padding: const EdgeInsets.only(left: 46),
            // Di layar sempit atau huruf besar tombolnya turun ke baris baru.
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 10),
                  child: Text(
                    'Dihapus ${fshort(t.updatedAt.toLocal())}, tersisa ${left < 1 ? 1 : left} hari',
                    style: TextStyle(fontSize: 13, color: context.c.mute),
                  ),
                ),
                Wrap(
                  children: [
                    LinkButton(
                      'Hapus permanen',
                      icon: PhB.trash,
                      color: context.c.expense,
                      onPressed: () => _purge(context, [t]),
                    ),
                    LinkButton(
                      'Kembalikan',
                      icon: PhB.arrowsClockwise,
                      onPressed: restore,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Bertanya dulu, lalu menghapus [list] permanen. [all] = seluruh isinya.
  Future<void> _purge(
    BuildContext context,
    List<Txn> list, {
    bool all = false,
  }) async {
    final r = context.repo;
    final gone = withTrashedPair(r, list);
    final what = all ? '${gone.length} catatan' : 'Catatan ini';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(all ? 'Kosongkan tempat sampah?' : 'Hapus permanen?'),
        content: Text(
          [
            '$what dihapus selamanya dan tidak bisa dikembalikan.',
            if (!all && gone.length > 1)
              'Pasangan reimburse-nya ikut terhapus.',
            if (gone.any((t) => t.attachment != null))
              'Foto struknya di perangkat ini ikut terhapus.',
            if (r.settings.extra['vault_key'] != null)
              'Perangkat lain yang tersinkron ikut menghapusnya.',
            'Cadangan yang sudah dibuat tidak berubah.',
          ].join(' '),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: ctx.c.expense),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(all ? 'Kosongkan' : 'Hapus permanen'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    sfx(context, Sfx.pop);
    final n = await purgeTxns(r, list);
    unawaited(cleanPurgedReceipts(r));
    if (context.mounted) toast(context, '$n catatan dihapus permanen');
  }
}
