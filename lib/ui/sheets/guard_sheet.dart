import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/anomaly.dart';
import '../../domain/data_health.dart';
import '../widgets/common.dart';
import '../widgets/txn_list.dart';
import 'form_parts.dart' show panelBody;
import 'txn_detail.dart' show deleteTxnWithUndo;

/// Catatan yang tampak salah ketik. Dihitung sekali sampai datanya berubah.
List<Odd> oddNotes(Repository r) {
  final now = DateTime.now();
  return r.memo('odd:${ymd(now)}', () => findOdd(r, now));
}

/// Kalimat peringatan untuk [t] yang baru disimpan. Null bila wajar.
/// Peringatan setelah menyimpan catatan yang sama persis dengan yang sudah ada.
const twinWarning = 'Catatan yang sama sudah ada';

String? oddWarning(BuildContext context, Repository r, Txn t) {
  final x = oddNotes(r).where((x) => x.txns.any((y) => y.id == t.id));
  final m = moneyOf(context);
  return switch (x.firstOrNull) {
    null => null,
    final o when o.kind == OddKind.twin => twinWarning,
    final o when o.kind == OddKind.zeros =>
      '${m.tight(t.amount)}? Biasanya sekitar ${m.tight(o.usual)}',
    _ => '${m.tight(t.amount)} jauh di atas biasanya',
  };
}

Future<void> openGuard(BuildContext c) =>
    showPanel(c, (_) => const GuardSheet());

class GuardSheet extends StatefulWidget {
  const GuardSheet({super.key});
  @override
  State<GuardSheet> createState() => _GuardSheetState();
}

class _GuardSheetState extends State<GuardSheet> {
  int shown = 20;

  Future<void> _fix(Odd x) => once(this, () async {
    final messenger = ScaffoldMessenger.of(context);
    final text = 'Diubah jadi ${moneyOf(context)(x.fix)}';
    final undo = await fixZeros(context.repo, x);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          action: SnackBarAction(label: 'Batalkan', onPressed: undo),
        ),
      );
  });

  Widget _card(BuildContext context, Odd x) {
    final c = context.c;
    final m = moneyOf(context);
    final (title, why) = switch (x.kind) {
      OddKind.twin => (
        'Mungkin tercatat ${x.txns.length} kali',
        'Jumlah, dompet, dan hari yang sama persis.',
      ),
      OddKind.zeros => (
        x.first.amount > x.usual
            ? 'Mungkin kelebihan nol'
            : 'Mungkin kurang nol',
        'Biasanya sekitar ${m.tight(x.usual)}.',
      ),
      OddKind.high => (
        'Jauh di atas kebiasaan',
        'Belanja di kategori ini biasanya sekitar ${m.tight(x.usual)}.',
      ),
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: context.look.small,
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(why, style: TextStyle(color: c.mute, fontSize: 13)),
          for (final t in x.txns)
            TxnTile(t, key: ValueKey(t.id), showDate: true),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              TextButton(
                onPressed: () => once(this, () => markFine(context.repo, x)),
                child: const Text('Sudah benar'),
              ),
              if (x.kind == OddKind.twin)
                FilledButton.tonal(
                  onPressed: () =>
                      once(this, () => deleteTxnWithUndo(context, x.first)),
                  child: const Text('Hapus satu'),
                ),
              if (x.kind == OddKind.zeros)
                FilledButton.tonal(
                  onPressed: () => _fix(x),
                  child: Text('Jadikan ${m.tight(x.fix)}'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _repair(BrokenRefs b, String accountId) => once(this, () async {
    final r = context.repo;
    final messenger = ScaffoldMessenger.of(context);
    final before = await repairBroken(r, b, accountId: accountId);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${before.length} catatan diperbaiki'),
          action: SnackBarAction(
            label: 'Batalkan',
            onPressed: () => r.upsertAll(before),
          ),
        ),
      );
  });

  Widget _broken(BuildContext context, BrokenRefs b) {
    final r = context.repo;
    final to = r.mainAccount;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: context.c.surface,
        borderRadius: context.look.small,
        border: Border.all(color: context.c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${b.count} catatan menunjuk data yang sudah dihapus',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            [
              if (b.noAccount.isNotEmpty)
                '${b.noAccount.length} dengan dompet yang sudah tidak ada, '
                    'jadi tidak terhitung di saldo mana pun',
              if (b.noCategory.isNotEmpty)
                '${b.noCategory.length} dengan kategori yang sudah dihapus',
              if (b.noBook.isNotEmpty)
                '${b.noBook.length} di buku yang sudah tidak ada',
            ].join('. '),
            style: TextStyle(color: context.c.mute),
          ),
          const SizedBox(height: 4),
          Text(
            'Biasanya terjadi bila dihapus di perangkat lain saat perangkat ini '
            'mencatat. Jumlah dan tanggalnya tidak diubah.',
            style: TextStyle(color: context.c.mute, fontSize: 13),
          ),
          for (final t in {
            ...b.noAccount,
            ...b.noCategory,
            ...b.noBook,
          }.take(5))
            TxnTile(t, key: ValueKey(t.id), showDate: true),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              if (to != null || b.noAccount.isEmpty)
                FilledButton.tonal(
                  onPressed: () => _repair(b, to?.id ?? ''),
                  child: Text(
                    b.noAccount.isEmpty
                        ? 'Perbaiki'
                        : 'Pindahkan ke ${to!.name}',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final broken = findBroken(context.repo);
    final list = oddNotes(context.repo);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          'Penjaga catatan',
          subtitle: list.isEmpty && broken.isEmpty
              ? 'Mencari yang kembar, salah nol, atau tidak biasa'
              : '${list.length + (broken.isEmpty ? 0 : 1)} hal perlu dicek',
        ),
        panelBody([
          if (!broken.isEmpty) ...[
            _broken(context, broken),
            const SizedBox(height: 12),
          ],
          if (list.isEmpty && broken.isEmpty)
            const EmptyState(
              icon: 'shield',
              title: 'Semua tampak wajar',
              subtitle: 'Kalau ada catatan kembar atau angka yang aneh, muncul di sini',
            ),
          for (final x in list.take(shown)) _card(context, x),
          if (list.length > shown)
            OutlinedButton(
              onPressed: () => setState(() => shown += 20),
              child: Text('Tampilkan ${list.length - shown} lagi'),
            ),
        ]),
      ],
    );
  }
}
