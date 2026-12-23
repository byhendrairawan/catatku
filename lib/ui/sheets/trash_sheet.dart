import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/txn_links.dart';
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Tempat sampah',
          subtitle: 'Catatan terhapus disimpan $_keepDays hari',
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
          Row(
            children: [
              const SizedBox(width: 56),
              Expanded(
                child: Text(
                  'Dihapus ${fshort(t.updatedAt.toLocal())}, tersisa ${left < 1 ? 1 : left} hari',
                  style: TextStyle(fontSize: 12.5, color: context.c.mute),
                ),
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
    );
  }
}
