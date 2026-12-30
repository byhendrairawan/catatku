import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/presets.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/invest_ops.dart' show liveAccount;
import '../../data/models.dart';
import '../../domain/pocket.dart' show pocketsOf;
import '../../domain/reconcile.dart';
import '../widgets/common.dart';
import '../widgets/sum_row.dart';
import '../widgets/txn_list.dart';
import 'account_editor.dart' show AccountEditor;
import 'form_parts.dart' show choose, panelBody, parseAmount;
import 'input_parts.dart' show moneyField;
import 'pocket_sheet.dart' show openPockets;
import 'txn_editor.dart';

/// Riwayat satu dompet, saldonya tiap akhir hari, dan mencocokkannya.
Future<void> openWallet(BuildContext c, Account a) =>
    showPanel(c, (_) => WalletSheet(a.id));

Future<void> openReconcile(BuildContext c, Account a) =>
    showPanel(c, (_) => ReconcileSheet(a.id), maxWidth: 520);

/// Dari Semua fitur: pilih dompetnya dulu.
Future<void> openReconcilePick(BuildContext c) async {
  final r = c.repo;
  if (r.accounts.isEmpty) return toast(c, 'Tambahkan dompet dulu');
  final m = moneyOf(c);
  final id = r.accounts.length == 1
      ? r.accounts.single.id
      : await choose<String>(c, 'Cocokkan saldo dompet', [
          for (final a in r.accounts)
            (a.id, '${a.name}, ${m.tight(r.balanceToday(a))}'),
        ], '');
  final a = r.account(id);
  if (a != null && c.mounted) await openReconcile(c, a);
}

/// "Dicocokkan hari ini", "Dicocokkan 5 hari lalu".
String checkedText(Checked? c, {DateTime? now}) {
  if (c == null) return 'Belum pernah dicocokkan';
  final n = now ?? DateTime.now();
  final days = DateTime.utc(
    n.year,
    n.month,
    n.day,
  ).difference(DateTime.utc(c.at.year, c.at.month, c.at.day)).inDays;
  return switch (days) {
    <= 0 => 'Dicocokkan hari ini',
    1 => 'Dicocokkan kemarin',
    < 60 => 'Dicocokkan $days hari lalu',
    _ => 'Dicocokkan ${fdate(c.at)}',
  };
}

class WalletSheet extends StatefulWidget {
  const WalletSheet(this.id, {super.key});
  final String id;
  @override
  State<WalletSheet> createState() => _WalletSheetState();
}

class _WalletSheetState extends State<WalletSheet> {
  static const _page = 40;
  int _shown = _page;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final a = liveAccount(r, widget.id);
    if (a == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Dompet ini sudah dihapus.'),
      );
    }
    final m = moneyOf(context);
    final c = context.c;
    final checked = lastChecked(a);
    final drift = driftSince(r, a);
    final today = r.balanceToday(a), all = r.balanceOf(a);
    final days = walletDays(r, a);
    final total = days.fold(0, (n, d) => n + d.txns.length);
    final rows = <Widget>[];
    var left = _shown;
    for (final (i, d) in days.indexed) {
      if (left <= 0) break;
      final show = d.txns.take(left).toList();
      left -= show.length;
      rows
        ..add(
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 16, bottom: 4),
            child: DayHeader(
              day: d.day,
              count: d.txns.length,
              totals: Text(
                'Saldo ${m.tight(d.close)}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: d.close < 0 && a.type == AccountType.asset
                      ? c.expense
                      : c.mute,
                  fontFeatures: moneyFeatures,
                ),
              ),
            ),
          ),
        )
        ..addAll([
          for (final t in show)
            SwipeTxn(
              t,
              key: ValueKey(t.id),
              child: TxnTile(t, wallet: a.id),
            ),
        ]);
    }
    final number = a.maskedNumber;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          a.name,
          subtitle: [
            kindOf(a.kind).label,
            if (number.isNotEmpty) number,
          ].join(' · '),
          trailing: IconButton(
            tooltip: 'Ubah dompet',
            icon: Icon(PhR.pencilSimple, color: c.mute),
            onPressed: () =>
                showPanel(context, (_) => AccountEditor(existing: a)),
          ),
        ),
        panelBody([
          ResultBox(
            label: 'Saldo hari ini',
            value: m(today),
            rows: [
              if (all != today)
                SumRow('Setelah catatan bertanggal nanti', m(all)),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Icon(
                      drift != 0
                          ? PhF.warningCircle
                          : checked == null
                          ? PhB.info
                          : PhB.check,
                      size: 16,
                      color: drift != 0 ? c.expense : c.mute,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        drift == 0
                            ? checkedText(checked)
                            : 'Catatan lama berubah sejak dicocokkan, selisihnya ${m.tight(drift.abs())}',
                        style: TextStyle(
                          fontSize: 13,
                          color: drift != 0 ? c.expense : c.mute,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SheetAction(
            label: 'Cocokkan saldo',
            icon: PhB.scales,
            onPressed: () => openReconcile(context, a),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => openTxnEditor(
                  context,
                  preset: Txn(
                    id: '',
                    bookId: r.defaultBookId,
                    kind: TxKind.expense,
                    amount: 0,
                    accountId: a.id,
                    occurredAt: DateTime.now(),
                  ),
                ),
                icon: const Icon(PhB.plus, size: 18),
                label: const Text('Catat'),
              ),
              OutlinedButton.icon(
                onPressed: () => openTxnEditor(
                  context,
                  kind: TxKind.transfer,
                  toAccountId: a.id,
                ),
                icon: const Icon(PhB.arrowsLeftRight, size: 18),
                label: const Text('Isi saldo'),
              ),
              if (pocketsOf(a).isNotEmpty)
                OutlinedButton.icon(
                  onPressed: () => openPockets(context, a),
                  icon: const Icon(PhR.arrowsSplit, size: 18),
                  label: const Text('Kantong'),
                ),
            ],
          ),
          const SizedBox(height: 20),
          const SectionTitle('Riwayat dompet'),
          const SizedBox(height: 8),
          if (days.isEmpty)
            const EmptyLine(
              icon: 'list',
              text: 'Belum ada catatan di dompet ini.',
            ),
          ...rows,
          if (total > _shown)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Center(
                child: OutlinedButton.icon(
                  onPressed: () => setState(() => _shown += _page * 2),
                  icon: const Icon(PhB.caretDown, size: 16),
                  label: Text(
                    'Tampilkan lagi (${math.max(0, total - _shown)} transaksi)',
                  ),
                ),
              ),
            ),
        ]),
      ],
    );
  }
}

class ReconcileSheet extends StatefulWidget {
  const ReconcileSheet(this.id, {super.key});
  final String id;
  @override
  State<ReconcileSheet> createState() => _ReconcileSheetState();
}

class _ReconcileSheetState extends State<ReconcileSheet> {
  late final text = TextEditingController()..addListener(() => setState(() {}));

  /// Kartu kredit yang sedang lebih bayar.
  bool over = false;

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _done(Account a, int real, GapFix fix) async {
    final r = context.repo;
    final ms = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final undo = await reconcile(r, a, real, fix: fix);
    nav.pop();
    ms
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('Saldo ${a.name} sudah cocok'),
          action: SnackBarAction(label: 'Batalkan', onPressed: undo),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final a = liveAccount(r, widget.id);
    if (a == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Dompet ini sudah dihapus.'),
      );
    }
    final m = moneyOf(context);
    final c = context.c;
    final debt = a.type == AccountType.liability;
    final mine = r.balanceToday(a);
    String shown(int v) => !debt
        ? m(v)
        : v > 0
        ? '${m(v)} (lebih bayar)'
        : m(-v);
    final typed = text.text.trim().isNotEmpty;
    final v = parseAmount(text.text);
    final real = debt && !over ? -v : v;
    final gap = real - mine;
    final hints = typed ? gapHints(r, a, gap, DateTime.now()) : <GapHint>[];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader('Cocokkan saldo', subtitle: a.name),
        panelBody([
          SumRow(
            debt ? 'Tagihan di Celengin' : 'Saldo di Celengin',
            shown(mine),
          ),
          const SizedBox(height: 12),
          moneyField(
            context,
            text,
            debt ? 'Tagihan sebenarnya' : 'Saldo sebenarnya',
            autofocus: true,
            helper: a.kind == 'cash'
                ? 'Hitung uang tunaimu, lalu tulis jumlahnya.'
                : 'Lihat angkanya di aplikasi ${a.name}, lalu tulis di sini.',
          ),
          if (debt)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Sedang lebih bayar'),
              value: over,
              onChanged: (x) => setState(() => over = x),
            ),
          const SizedBox(height: 16),
          if (typed && gap == 0)
            FilledButton.icon(
              onPressed: () => once(this, () => _done(a, real, GapFix.note)),
              icon: const Icon(PhB.check, size: 18),
              label: const Text('Sudah sama, tandai cocok'),
            ),
          if (typed && gap != 0) ...[
            Text(
              'Selisih ${m(gap.abs())}',
              style: context.heading.copyWith(fontFeatures: moneyFeatures),
            ),
            const SizedBox(height: 4),
            Text(
              gap < 0
                  ? 'Uang aslinya lebih sedikit. Biasanya ada pengeluaran yang belum dicatat.'
                  : 'Uang aslinya lebih banyak. Biasanya ada pemasukan yang belum dicatat.',
              style: TextStyle(color: c.mute),
            ),
            if (hints.isNotEmpty) ...[
              const SizedBox(height: 16),
              const SectionTitle('Mungkin ini sebabnya'),
              for (final h in hints)
                Column(
                  key: ValueKey('${h.kind.name}:${h.txn.id}'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TxnTile(h.txn, showDate: true),
                    Padding(
                      padding: const EdgeInsets.only(left: 56, bottom: 8),
                      child: Text(switch (h.kind) {
                        HintKind.extra => 'Tanpa catatan ini saldonya cocok. Mungkin tercatat dua kali atau batal.',
                        HintKind.flipped =>
                          'Mungkin pemasukan dan pengeluarannya tertukar.',
                        HintKind.zeroShort =>
                          'Mungkin nolnya kurang satu, seharusnya ${m.tight(h.txn.amount * 10)}.',
                        HintKind.zeroOver =>
                          'Mungkin nolnya kelebihan satu, seharusnya ${m.tight(h.txn.amount ~/ 10)}.',
                        HintKind.elsewhere =>
                          'Tercatat di dompet lain. Mungkin seharusnya di ${a.name}.',
                      }, style: TextStyle(color: c.mute, fontSize: 13)),
                    ),
                  ],
                ),
              Text(
                'Ketuk catatannya untuk membetulkan. Selisihnya dihitung ulang sendiri.',
                style: TextStyle(color: c.mute, fontSize: 13),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => once(this, () => _done(a, real, GapFix.note)),
              icon: const Icon(PhB.check, size: 18),
              label: Text(
                gap < 0
                    ? 'Catat sebagai pengeluaran'
                    : 'Catat sebagai pemasukan',
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => once(this, () => _done(a, real, GapFix.shift)),
              child: const Text('Betulkan saldonya saja'),
            ),
            const SizedBox(height: 8),
            Text(
              'Yang pertama masuk laporan bulan ini. Yang kedua hanya menggeser saldo awal, jadi laporan tidak berubah.',
              style: TextStyle(color: c.mute, fontSize: 13),
            ),
          ],
        ]),
      ],
    );
  }
}
