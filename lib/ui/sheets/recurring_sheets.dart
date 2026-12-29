import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/calc.dart';
import '../widgets/common.dart';
import 'form_parts.dart';
import 'input_parts.dart';
import 'subs_sheet.dart';

const freqLabel = {
  Frequency.day: 'Setiap hari',
  Frequency.week: 'Setiap minggu',
  Frequency.month: 'Setiap bulan',
  Frequency.year: 'Setiap tahun',
};

const _unit = {
  Frequency.day: 'hari',
  Frequency.week: 'minggu',
  Frequency.month: 'bulan',
  Frequency.year: 'tahun',
};

/// Mis. "Setiap bulan" atau "Setiap 6 bulan".
String freqText(RecurringRule r) => r.every <= 1
    ? freqLabel[r.frequency]!
    : 'Setiap ${r.every} ${_unit[r.frequency]}';

/// Jadwal satu aturan dalam satu baris.
String ruleSchedule(RecurringRule r) => r.paused
    ? '${freqText(r)} · dijeda'
    : r.ended
    ? '${freqText(r)} · selesai ${fdate(r.until!)}'
    : '${freqText(r)} · ${fshort(r.nextDate)}, ${dueLabel(r.nextDate)}'
          '${r.until == null ? '' : ' · sampai ${fdate(r.until!)}'}'
          '${r.ask ? ' · jumlahnya ditanya' : ''}';

/// Yang masih berjalan dulu, lalu yang dijeda atau sudah selesai.
List<RecurringRule> sortedRules(Iterable<RecurringRule> l) => [
  ...l.where((x) => x.active),
  ...l.where((x) => !x.active),
];

class RecurringEditor extends StatefulWidget {
  const RecurringEditor({super.key, this.existing, this.kind = TxKind.expense});
  final RecurringRule? existing;

  /// Jenis awal untuk aturan baru.
  final TxKind kind;
  @override
  State<RecurringEditor> createState() => _RecurringEditorState();
}

class _RecurringEditorState extends State<RecurringEditor> {
  late RecurringRule x = widget.existing != null
      ? RecurringRule.fromJson(widget.existing!.toJson())
      : RecurringRule(
          id: newId(),
          bookId: context.repo.defaultBookId,
          kind: widget.kind,
          amount: 0,
          categoryId: context.repo.rootsOf(widget.kind).firstOrNull?.id,
          accountId: context.repo.mainAccount?.id,
          nextDate: () {
            final n = DateTime.now();
            return DateTime(n.year, n.month, n.day + 1);
          }(),
        );
  late final amount = TextEditingController(text: fmtInput(x.amount));
  late final memo = TextEditingController(text: x.memo);

  /// Tanggal awal yang sudah lewat: catat semuanya, atau mulai dari jadwal
  /// berikutnya? Tanpa bertanya, tanggal yang salah pilih bisa membuat ratusan
  /// catatan sekaligus. False bila batal.
  Future<bool> _confirmPast() async {
    final now = DateTime.now();
    final past = dueRecurring(RecurringRule.fromJson(x.toJson()), now);
    if (past.length < 2) return true;
    final more = past.length >= 400 ? 'Lebih dari ' : '';
    final all = await showPop<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Catat yang sudah lewat?'),
        content: Text(
          '$more${past.length} catatan dari ${fdate(past.first.occurredAt)} '
          'sampai ${fdate(past.last.occurredAt)} akan dibuat dan mengubah '
          'saldo dompet.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Catat semua'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Mulai berikutnya'),
          ),
        ],
      ),
    );
    if (all == false) skipMissed(x, now);
    return all != null;
  }

  late final every = TextEditingController(text: '${x.every}');
  bool get move => x.kind == TxKind.transfer;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          widget.existing == null ? 'Aturan berulang baru' : 'Ubah aturan',
        ),
        panelBody([
          Segmented<TxKind>(
            segments: const [
              ButtonSegment(value: TxKind.expense, label: Text('Pengeluaran')),
              ButtonSegment(value: TxKind.income, label: Text('Pemasukan')),
              ButtonSegment(value: TxKind.transfer, label: Text('Transfer')),
            ],
            selected: {x.kind},
            onSelectionChanged: (s) => setState(() {
              x.kind = s.first;
              x.categoryId = r.rootsOf(x.kind).firstOrNull?.id;
              x.toAccountId = move
                  ? r.accounts.where((a) => a.id != x.accountId).firstOrNull?.id
                  : null;
              if (move) x.ask = false;
            }),
          ),
          const SizedBox(height: 10),
          moneyField(context, amount, x.ask ? 'Perkiraan jumlah' : 'Jumlah'),
          const SizedBox(height: 10),
          if (!move)
            DropdownButtonFormField<String>(
              isExpanded: true,
              icon: const Icon(PhB.caretDown, size: 16),
              key: ValueKey(x.kind),
              // Bisa sudah dihapus di perangkat lain.
              initialValue: r.treeOf(x.kind).any((c) => c.id == x.categoryId)
                  ? x.categoryId
                  : null,
              decoration: const InputDecoration(labelText: 'Kategori'),
              items: [
                for (final c in r.treeOf(x.kind))
                  DropdownMenuItem(
                    value: c.id,
                    child: Text(c.parentId == null ? c.name : '    ${c.name}'),
                  ),
              ],
              onChanged: (v) => x.categoryId = v,
            ),
          if (!move) const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            isExpanded: true,
            icon: const Icon(PhB.caretDown, size: 16),
            initialValue: r.accounts.any((a) => a.id == x.accountId)
                ? x.accountId
                : null,
            decoration: InputDecoration(
              labelText: move ? 'Dari dompet' : 'Dompet',
            ),
            items: [
              for (final a in r.accounts)
                DropdownMenuItem(value: a.id, child: Text(a.name)),
            ],
            onChanged: (v) => x.accountId = v,
          ),
          if (move) ...[
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              isExpanded: true,
              icon: const Icon(PhB.caretDown, size: 16),
              initialValue: r.accounts.any((a) => a.id == x.toAccountId)
                  ? x.toAccountId
                  : null,
              decoration: const InputDecoration(labelText: 'Ke dompet'),
              items: [
                for (final a in r.accounts)
                  DropdownMenuItem(value: a.id, child: Text(a.name)),
              ],
              onChanged: (v) => x.toAccountId = v,
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(
                width: 96,
                child: TextField(
                  controller: every,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Setiap'),
                  onChanged: (v) =>
                      setState(() => x.every = parseAmount(v).clamp(1, 60)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<Frequency>(
                  isExpanded: true,
                  icon: const Icon(PhB.caretDown, size: 16),
                  initialValue: x.frequency,
                  decoration: const InputDecoration(labelText: 'Satuan'),
                  items: [
                    for (final f in Frequency.values)
                      DropdownMenuItem(value: f, child: Text(_unit[f]!)),
                  ],
                  onChanged: (v) => setState(() => x.frequency = v!),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (n, f, l) in [
                (1, Frequency.month, 'Bulanan'),
                (3, Frequency.month, '3 bulan'),
                (6, Frequency.month, 'Semester'),
                (1, Frequency.year, 'Tahunan'),
                (5, Frequency.year, '5 tahun'),
              ])
                ChoiceChip(
                  label: Text(l),
                  selected: x.every == n && x.frequency == f,
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() {
                    x.frequency = f;
                    x.every = n;
                    every.text = '$n';
                  }),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            freqText(x),
            style: TextStyle(fontSize: 13, color: context.c.mute),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                avatar: const Icon(PhR.calendarBlank, size: 18),
                label: Text('Mulai / berikutnya: ${fdate(x.nextDate)}'),
                onPressed: () async {
                  final p = await showDatePicker(
                    context: context,
                    initialDate: x.nextDate,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (p != null) {
                    setState(() {
                      x.nextDate = p;
                      x.anchorDay = p.day;
                    });
                  }
                },
              ),
              InputChip(
                avatar: const Icon(PhR.calendarBlank, size: 18),
                label: Text(
                  x.until == null
                      ? 'Sampai: tanpa batas'
                      : 'Sampai: ${fdate(x.until!)}',
                ),
                onPressed: () async {
                  final p = await showDatePicker(
                    context: context,
                    initialDate: x.until ?? x.nextDate,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (p != null) setState(() => x.until = p);
                },
                onDeleted: x.until == null
                    ? null
                    : () => setState(() => x.until = null),
                deleteIcon: const Icon(PhB.x, size: 14),
                deleteButtonTooltipMessage: 'Hapus batas tanggal',
              ),
            ],
          ),
          if (!move)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Tanya jumlahnya dulu'),
              subtitle: const Text(
                'Untuk yang berubah tiap bulan, seperti listrik dan air',
              ),
              value: x.ask,
              onChanged: (v) => setState(() => x.ask = v),
            ),
          if (widget.existing != null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Jeda sementara'),
              subtitle: const Text(
                'Tidak dicatat sampai dilanjutkan. Yang terlewat tidak ikut dicatat',
              ),
              value: x.paused,
              onChanged: (v) => setState(() => x.paused = v),
            ),
          const SizedBox(height: 10),
          TextField(
            controller: memo,
            maxLength: 80,
            decoration: InputDecoration(
              labelText: 'Catatan',
              hintText: move ? 'Contoh: Isi tabungan' : 'Contoh: Sewa kos',
              counterText: '',
            ),
          ),
          Text(
            x.ask ? 'Saat tanggalnya tiba, jumlahnya ditanyakan di Beranda.' : 'Saat tanggalnya tiba, catatan dibuat otomatis ketika aplikasi dibuka.',
            style: TextStyle(fontSize: 13, color: context.c.mute),
          ),
          saveRow(
            context,
            onSave: () async {
              x
                ..amount = parseAmount(amount.text)
                ..memo = memo.text.trim();
              if (x.amount <= 0) return toast(context, 'Isi jumlah');
              if (move) {
                bool live(String? id) => r.accounts.any((a) => a.id == id);
                if (!live(x.accountId) || !live(x.toAccountId)) {
                  return toast(context, 'Pilih dompet asal dan tujuan');
                }
                if (x.accountId == x.toAccountId) {
                  return toast(context, 'Dompet asal dan tujuan harus berbeda');
                }
                x.categoryId = null;
              }
              // Yang sudah lewat sebelum aturannya dibuat tidak ditagih.
              if (x.ask && widget.existing == null) {
                skipMissed(x, DateTime.now());
              }
              if (widget.existing?.paused == true && !x.paused) {
                skipMissed(x, DateTime.now());
              }
              // Pada aturan lama, berhentinya aturan tidak perlu ditahan.
              if (x.ended && widget.existing == null) {
                return toast(context, 'Batas tanggal harus setelah mulai');
              }
              if (!await _confirmPast()) return;
              await r.upsert(x);
              final n = r.runRecurring();
              if (context.mounted) {
                Navigator.pop(context);
                if (n > 0) toast(context, '$n transaksi berulang dicatat');
              }
            },
            onDelete: widget.existing == null
                ? null
                : () async {
                    await r.remove(widget.existing!);
                    if (context.mounted) Navigator.pop(context);
                  },
          ),
        ]),
      ],
    );
  }
}

Future<void> openBills(BuildContext c) =>
    showPanel(c, (_) => const SubsSheet());

/// Satu aturan tagihan atau pemasukan rutin; diketuk untuk mengubahnya.
class RuleRow extends StatelessWidget {
  const RuleRow(this.x, {super.key, this.yearly = false});
  final RecurringRule x;

  /// Tampilkan biaya setahun, bukan nominal sekali bayar.
  final bool yearly;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final move = x.kind == TxKind.transfer;
    final cat = r.category(x.categoryId);
    final money = moneyOf(context)(
      yearly ? monthlyCost(x) * 12 : x.amount,
      sign: x.ask
          ? '±'
          : x.kind == TxKind.income
          ? '+'
          : '',
    );
    return InkWell(
      borderRadius: context.look.small,
      onTap: () => showPanel(context, (_) => RecurringEditor(existing: x)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        child: Row(
          children: [
            IconTile(
              icon: move ? 'swap' : cat?.icon ?? 'receipt',
              color: move ? 0xFF6366F1 : cat?.color ?? 0xFF1C7ED6,
              size: 42,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    x.memo.isNotEmpty
                        ? x.memo
                        : move
                        ? 'Transfer rutin'
                        : (cat?.name ?? 'Tagihan'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (move)
                    Text(
                      '${r.account(x.accountId)?.name ?? '?'} ke '
                      '${r.account(x.toAccountId)?.name ?? '?'}',
                      style: TextStyle(color: context.c.mute, fontSize: 13),
                    ),
                  Text(
                    ruleSchedule(x),
                    style: TextStyle(color: context.c.mute, fontSize: 13),
                  ),
                  if (isBigText(context))
                    Text(
                      money,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: !x.active
                            ? context.c.mute
                            : x.kind == TxKind.income
                            ? context.c.income
                            : context.c.ink,
                        fontFeatures: moneyFeatures,
                      ),
                    ),
                ],
              ),
            ),
            if (!isBigText(context)) ...[
              const SizedBox(width: 12),
              Text(
                money,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: !x.active
                      ? context.c.mute
                      : x.kind == TxKind.income
                      ? context.c.income
                      : context.c.ink,
                  fontFeatures: moneyFeatures,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
