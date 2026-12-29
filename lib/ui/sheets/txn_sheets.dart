import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../widgets/common.dart';
import '../widgets/txn_list.dart';
import 'form_parts.dart';
import 'reimburse_sheet.dart';

Future<void> openTxnSheet(
  BuildContext c,
  String title,
  List<Txn> Function(Repository) query, {
  Widget? header,
}) => showPanel(c, (ctx) {
  final list = query(ctx.repo);
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(title),
      panelBody([?header, TxnList(list)]),
    ],
  );
});

Future<void> openReimburse(BuildContext c) => showPanel(c, (ctx) {
  final r = ctx.repo;
  final m = moneyOf(ctx);
  final pending = r.allTxns.where((t) => t.reimburse == 1).toList();
  final done = r.allTxns.where((t) => t.reimburse == 2).toList();
  final byPayer = reimburseByPayer(pending);
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader('Reimburse'),
      panelBody([
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Menunggu diganti',
                  style: TextStyle(
                    color: ctx.c.mute,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  m(pending.fold(0, (s, t) => s + r.reimburseLeft(t))),
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: ctx.c.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (pending.isEmpty)
          Text(
            'Tidak ada yang menunggu. Tandai pengeluaran sebagai Reimburse saat mencatat.',
            style: TextStyle(color: ctx.c.mute),
          ),
        for (final (name, list) in byPayer) ...[
          // Tanpa satu pun nama, daftarnya tetap polos seperti biasa.
          if (byPayer.length > 1 || name != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      name ?? 'Belum ada nama',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ctx.heading,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    m(list.fold(0, (s, t) => s + r.reimburseLeft(t))),
                    style: TextStyle(
                      color: ctx.c.mute,
                      fontWeight: FontWeight.w700,
                      fontFeatures: moneyFeatures,
                    ),
                  ),
                ],
              ),
            ),
          for (final t in list) ...[
            TxnTile(t),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => openReimbursePay(ctx, t),
                icon: const Icon(PhB.check),
                label: const Text('Catat penggantian'),
              ),
            ),
          ],
        ],
        if (done.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Sudah diganti', style: ctx.heading),
          for (final t in done) TxnTile(t),
        ],
      ]),
    ],
  );
});

Future<Account?> chooseAccount(
  BuildContext c,
  String title,
  List<Account> list,
) => showPanel<Account>(
  c,
  (ctx) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(title),
      panelBody([
        for (final a in list)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: AccountBadge(a, size: 40),
            title: Text(
              a.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            trailing: Text(
              moneyOf(ctx)(ctx.repo.balanceOf(a)),
              style: TextStyle(color: ctx.c.mute),
            ),
            onTap: () => Navigator.pop(ctx, a),
          ),
      ]),
    ],
  ),
);

class ReimburseView extends StatelessWidget {
  const ReimburseView({super.key, this.max = 4});
  final int max;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final pending = r.txns.where((t) => t.reimburse == 1).toList();
    final doneMonth = r.txns.where((t) {
      final n = DateTime.now();
      return t.reimburse == 2 &&
          t.occurredAt.year == n.year &&
          t.occurredAt.month == n.month;
    });
    final total = pending.fold(0, (s, t) => s + r.reimburseLeft(t));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.c.soft,
            borderRadius: context.look.small,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Menunggu diganti',
                      style: TextStyle(
                        color: context.c.mute,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      m(total),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        fontFeatures: moneyFeatures,
                      ),
                    ),
                  ],
                ),
              ),
              Pill('${pending.length} catatan'),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Tidak dihitung ke statistik dan anggaran pribadi. ${doneMonth.isEmpty ? '' : '${doneMonth.length} sudah diganti bulan ini.'}',
          style: TextStyle(color: context.c.faint, fontSize: 12),
        ),
        if (pending.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Saat mencatat pengeluaran kantor, aktifkan "Reimburse".',
              style: TextStyle(color: context.c.mute, fontSize: 13),
            ),
          ),
        for (final t in pending.take(max))
          Row(
            children: [
              Expanded(child: TxnTile(t)),
              TextButton(
                onPressed: () => openReimbursePay(context, t),
                child: const Text('Dibayar'),
              ),
            ],
          ),
        if (pending.length > max)
          LinkRow(
            child: LinkButton(
              'Lihat semua (${pending.length})',
              onPressed: () => openReimburse(context),
            ),
          ),
      ],
    );
  }
}

Future<void> openTags(BuildContext c) => showPanel(c, (ctx) {
  final r = ctx.repo;
  final m = moneyOf(ctx);
  final per = <String, (int, int)>{};
  for (final t in r.txns) {
    for (final tag in t.tags) {
      final v = per[tag] ?? (0, 0);
      per[tag] = (v.$1 + 1, v.$2 + (t.kind == TxKind.expense ? t.amount : 0));
    }
  }
  final list = per.entries.toList()
    ..sort((a, b) => b.value.$2.compareTo(a.value.$2));
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader(
        'Tag',
        subtitle:
            'Tulis #label di catatan transaksi, mis. #kantor atau #liburan',
      ),
      panelBody([
        if (list.isEmpty)
          const EmptyState(
            icon: 'hash',
            title: 'Belum ada tag',
            subtitle:
                'Tambahkan #tag di kolom catatan saat mencatat transaksi.',
          ),
        for (final e in list)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const IconTile(icon: 'hash', color: 0xFF7048E8, size: 40),
            title: Text(
              '#${e.key}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text('${e.value.$1} transaksi'),
            trailing: Text(
              m(e.value.$2),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontFeatures: moneyFeatures,
              ),
            ),
            onTap: () => openTxnSheet(
              ctx,
              '#${e.key}',
              (r) => r.txns.where((t) => t.tags.contains(e.key)).toList(),
            ),
          ),
      ]),
    ],
  );
});
