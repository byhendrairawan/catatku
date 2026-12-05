import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../sheets/managers.dart';
import '../sheets/txn_editor.dart';
import '../widgets/common.dart';
import '../widgets/txn_list.dart';

class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});
  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  String mode = 'total';

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final bal = {for (final a in r.accounts) a: r.balanceOf(a)};
    final assets = bal.entries.where((e) => e.key.type == AccountType.asset).toList();
    final liab = bal.entries.where((e) => e.key.type == AccountType.liability).toList();
    final at = assets.fold<int>(0, (s, e) => s + (e.value > 0 ? e.value : 0));
    final lt = liab.fold<int>(0, (s, e) => s + (e.value < 0 ? -e.value : 0));

    // Grafik 30 hari
    final now = DateTime.now();
    final days = [for (var k = 29; k >= 0; k--) DateTime(now.year, now.month, now.day - k)];
    List<int> values;
    if (mode == 'total') {
      final delta = <String, int>{};
      for (final t in r.allTxns.where((t) => t.kind != TxKind.transfer)) {
        delta.update(ymd(t.occurredAt), (x) => x + (t.kind == TxKind.income ? t.amount : -t.amount), ifAbsent: () => t.kind == TxKind.income ? t.amount : -t.amount);
      }
      var cur = bal.values.fold<int>(0, (a, b) => a + b);
      // abaikan transaksi bertanggal masa depan
      for (final t in r.allTxns.where((t) => t.kind != TxKind.transfer && t.occurredAt.isAfter(DateTime(now.year, now.month, now.day, 23, 59, 59)))) {
        cur -= t.kind == TxKind.income ? t.amount : -t.amount;
      }
      values = List.filled(days.length, 0);
      for (var k = days.length - 1; k >= 0; k--) {
        values[k] = cur;
        cur -= delta[ymd(days[k])] ?? 0;
      }
    } else {
      final kind = mode == 'exp' ? TxKind.expense : TxKind.income;
      final sm = <String, int>{};
      for (final t in r.allTxns.where((t) => t.kind == kind)) {
        sm.update(ymd(t.occurredAt), (x) => x + t.amount, ifAbsent: () => t.amount);
      }
      values = [for (final d in days) sm[ymd(d)] ?? 0];
    }

    Widget block(String title, List<MapEntry<Account, int>> list, bool neg) {
      final slices = [for (final e in list) Slice(e.key.name, neg ? (e.value < 0 ? -e.value : 0) : (e.value > 0 ? e.value : 0), e.key.color)];
      return SectionCard(
        title: title,
        trailing: Text(m(slices.fold(0, (s, x) => s + x.value)), style: const TextStyle(fontWeight: FontWeight.w900)),
        child: Row(children: [Donut(slices: slices, size: 140), const SizedBox(width: 16), Expanded(child: Legend(slices: slices))]),
      );
    }

    return ListView(padding: EdgeInsets.zero, children: [
      SummaryBand(
        left: BookChip(onManage: () => openBooks(context)),
        right: Chip2(icon: 'swap', color: 0xFFE3D3FB, label: 'Transfer', onTap: () => openTxnEditor(context, kind: TxKind.transfer)),
        label1: 'Liabilitas',
        value1: m(lt),
        label2: 'Aset',
        value2: m(at),
        sub: 'Bersih ${m(at - lt)}',
      ),
      Container(
        decoration: BoxDecoration(color: context.c.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
        transform: Matrix4.translationValues(0, -24, 0),
        padding: EdgeInsets.fromLTRB(context.wide ? 32 : 16, 20, context.wide ? 32 : 16, 100),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SectionCard(
                title: 'Perubahan aset 30 hari',
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SegmentedButton<String>(
                    segments: const [ButtonSegment(value: 'total', label: Text('Total')), ButtonSegment(value: 'exp', label: Text('Pengeluaran')), ButtonSegment(value: 'inc', label: Text('Pendapatan'))],
                    selected: {mode},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => setState(() => mode = s.first),
                  ),
                  const SizedBox(height: 8),
                  LineChart(
                      values: values,
                      labels: [for (final d in days) '${d.day} ${bulan[d.month - 1]}'],
                      color: mode == 'exp' ? context.c.expense : context.c.income,
                      zeroBased: mode != 'total',
                      format: m.short),
                ]),
              ),
              const SizedBox(height: 14),
              Wrap(spacing: 12, runSpacing: 12, children: [
                for (final e in bal.entries)
                  SizedBox(
                    width: context.wide ? 220 : (MediaQuery.sizeOf(context).width - 44) / 2,
                    child: Material(
                      color: Color(e.key.color),
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => showPanel(context, (_) => AccountEditor(existing: e.key)),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              IconTile(icon: e.key.icon, color: 0x99FFFFFF, size: 38),
                              const SizedBox(width: 8),
                              Expanded(child: Text(e.key.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, color: Palette.iconInk))),
                            ]),
                            const SizedBox(height: 4),
                            Text(e.key.type == AccountType.asset ? 'Aset' : 'Liabilitas', style: const TextStyle(fontSize: 13, color: Color(0xFF2F4A43), fontWeight: FontWeight.w700)),
                            const SizedBox(height: 8),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(e.key.type == AccountType.liability ? m(e.value < 0 ? -e.value : 0) : m(e.value),
                                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: Palette.iconInk)),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                SizedBox(
                  width: context.wide ? 220 : (MediaQuery.sizeOf(context).width - 44) / 2,
                  height: 110,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
                    onPressed: () => showPanel(context, (_) => const AccountEditor()),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Tambah akun'),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              if (context.wide)
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: block('Aset', assets, false)), const SizedBox(width: 16), Expanded(child: block('Liabilitas', liab, true))])
              else ...[block('Aset', assets, false), const SizedBox(height: 14), block('Liabilitas', liab, true)],
            ]),
          ),
        ),
      ),
    ]);
  }
}
