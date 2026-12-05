import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/calc.dart';
import '../sheets/managers.dart';
import '../widgets/common.dart';
import '../widgets/txn_list.dart';

class RecordsScreen extends StatelessWidget {
  const RecordsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final range = periodRange(PeriodType.month, 0, DateTime.now(), monthStart: r.settings.monthStart, weekStart: r.settings.weekStart);
    final list = r.txns.where((t) => range.contains(t.occurredAt));
    final e = sumKind(list, TxKind.expense), i = sumKind(list, TxKind.income);
    final mon = bulan[range.start.month - 1];
    final shortcuts = [
      ('Buku Besar', 'book', 0xFFFFD9A8, () => openBooks(context)),
      ('Berulang', 'repeat', 0xFFBFE1F6, () => openRecurring(context)),
      ('Kategori', 'tag', 0xFFFFC4BD, () => openCategories(context)),
      ('Reimburse', 'brief', 0xFFE3D3FB, () => openReimburse(context)),
      ('Bookmark', 'star', 0xFFFDE59A, () => openTxnSheet(context, 'Bookmark', (r) => r.allTxns.where((t) => t.bookmarked).toList())),
    ];
    final recent = Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SectionTitle('Catatan terbaru'),
      const SizedBox(height: 4),
      TxnList(r.txns, limit: 80),
    ])));
    final budgets = SectionCard(
      title: 'Anggaran',
      trailing: IconButton.filledTonal(tooltip: 'Tambah anggaran', onPressed: () => showPanel(context, (_) => const BudgetEditor()), icon: const Icon(Icons.add_rounded)),
      child: const BudgetList(),
    );
    return ListView(padding: EdgeInsets.zero, children: [
      SummaryBand(
        left: BookChip(onManage: () => openBooks(context)),
        right: Chip2(icon: 'target', color: 0xFFC8ECD9, label: 'Anggaran', onTap: () => openBudgets(context)),
        label1: '$mon · Pengeluaran',
        value1: m(e),
        label2: '$mon · Pendapatan',
        value2: m(i),
        sub: 'Sisa ${m(i - e)}',
      ),
      Container(
        decoration: BoxDecoration(color: context.c.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
        transform: Matrix4.translationValues(0, -24, 0),
        padding: EdgeInsets.fromLTRB(context.wide ? 32 : 16, 20, context.wide ? 32 : 16, 130),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (r.hasSamples)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(children: [
                      Expanded(child: Text('Berisi data contoh supaya alurnya bisa dicoba.', style: TextStyle(color: context.c.mute, fontWeight: FontWeight.w700, fontSize: 13))),
                      TextButton(onPressed: () => r.removeSamples(), child: const Text('Hapus data contoh')),
                    ]),
                  ),
                ),
              const SizedBox(height: 12),
              Row(children: [
                for (final s in shortcuts)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: s.$4,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Column(children: [
                          IconTile(icon: s.$2, color: s.$3, size: 54),
                          const SizedBox(height: 6),
                          Text(s.$1, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                        ]),
                      ),
                    ),
                  ),
              ]),
              const SizedBox(height: 12),
              if (context.twoCol)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 23, child: recent), const SizedBox(width: 16), Expanded(flex: 20, child: budgets)])
              else ...[recent, const SizedBox(height: 14), budgets],
            ]),
          ),
        ),
      ),
    ]);
  }
}
