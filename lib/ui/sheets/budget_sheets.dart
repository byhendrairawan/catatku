import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../widgets/common.dart';
import 'auto_budget_sheet.dart';
import 'form_parts.dart';
import 'input_parts.dart' show ThousandsFormatter, fmtInput;

const cycleLabel = {
  Cycle.day: 'Harian',
  Cycle.week: 'Mingguan',
  Cycle.month: 'Bulanan',
  Cycle.year: 'Tahunan',
  Cycle.custom: 'Kustom',
};

class BudgetList extends StatelessWidget {
  const BudgetList({super.key, this.compact = false, this.card = false});
  final bool compact;

  /// Di dalam kartu tab: keadaan kosongnya cukup satu baris.
  final bool card;

  /// Nama dan nominal bersebelahan; bertumpuk bila huruf besar.
  static Widget _pair(BuildContext context, Widget name, Widget amount) =>
      isBigText(context)
      ? Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [name, amount],
        )
      : Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: name),
            const SizedBox(width: 12),
            amount,
          ],
        );

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    if (r.budgets.isEmpty) {
      if (card || compact) {
        const line = EmptyLine(
          icon: 'target',
          text: 'Tetapkan batas belanja supaya uang tidak habis di awal bulan',
        );
        return compact
            ? line
            : const Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [line, BudgetIdeasLink()],
              );
      }
      return const EmptyState(
        icon: 'target',
        title: 'Belum ada anggaran',
        subtitle: 'Tetapkan batas belanja harian, mingguan, atau bulanan',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, b) in r.budgets.indexed)
          Builder(
            builder: (context) {
              final u = r.usageOf(b, DateTime.now());
              final p = u.ratio(b.limit);
              final col = p >= 1
                  ? context.c.expense
                  // Hijau tetap, bukan warna tab: di Rencana warna tab merah
                  // dan terbaca seperti lewat batas.
                  : (p >= .8 ? context.c.gold : context.c.income);
              final left = u.cap(b.limit) - u.spent;
              return InkWell(
                borderRadius: context.look.small,
                onTap: () =>
                    showPanel(context, (_) => BudgetEditor(existing: b)),
                child: Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 10, bottom: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _pair(
                        context,
                        Text(
                          b.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          left >= 0
                              ? '${m.tight(left)} tersisa'
                              : '${m.tight(-left)} lewat',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: left >= 0
                                ? context.c.ink
                                : context.c.expense,
                            fontFeatures: moneyFeatures,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        children: [
                          Text(
                            '${cycleLabel[b.cycle]} · ${fshort(u.range.start)} – ${fshort(u.range.end)}',
                            style: TextStyle(
                              fontSize: 13,
                              color: context.c.mute,
                            ),
                          ),
                          Text(
                            u.shift != 0
                                ? '${m.tight(u.spent)} dari ${m.tight(u.cap(b.limit))} (${m.short(u.shift.abs())} ${u.shift > 0 ? 'digeser ke sini' : 'digeser keluar'})'
                                : u.carry > 0
                                ? '${m.tight(u.spent)} dari ${m.tight(u.cap(b.limit))} (+${m.short(u.carry)} bergulir)'
                                : '${m.tight(u.spent)} dari ${m.tight(b.limit)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: context.c.mute,
                              fontFeatures: moneyFeatures,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ProgressBar(value: p, color: col),
                      if (!compact && b.items.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Wrap(
                            spacing: 14,
                            runSpacing: 8,
                            children: [
                              for (final it in b.items)
                                if (r.category(it.categoryId) case final c?)
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconTile(
                                        icon: c.icon,
                                        color: c.color,
                                        size: 30,
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              c.name,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                                fontSize: 13,
                                              ),
                                            ),
                                            Text(
                                              '${m.short(u.items[it.categoryId] ?? 0)} / ${m.short(b.items.length == 1 ? u.cap(b.limit) : it.limit)}',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: context.c.mute,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        if (!compact) const ShiftHint(),
      ],
    );
  }
}

Future<void> openBudgets(BuildContext c) => showPanel(
  c,
  (ctx) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader('Anggaran'),
      panelBody([
        const BudgetList(),
        const SizedBox(height: 8),
        const BudgetIdeasLink(),
        const SizedBox(height: 8),
        SheetAction(
          label: 'Anggaran baru',
          onPressed: () => showPanel(ctx, (_) => const BudgetEditor()),
        ),
      ]),
    ],
  ),
);

class BudgetEditor extends StatefulWidget {
  const BudgetEditor({super.key, this.existing});
  final Budget? existing;
  @override
  State<BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<BudgetEditor> {
  late Budget b = widget.existing == null
      ? Budget(id: newId(), name: '', limit: 0)
      : Budget.fromJson(widget.existing!.toJson());
  late final name = TextEditingController(text: b.name);
  late final limit = TextEditingController(text: fmtInput(b.limit));
  late final Map<String, TextEditingController> itemLimits = {
    for (final it in b.items)
      it.categoryId: TextEditingController(text: fmtInput(it.limit)),
  };

  /// Mematikan lalu menyalakan lagi sebelum disimpan tidak menggeser hari
  /// mulai sisa dibawa.
  void _rollover(bool v) {
    final saved = widget.existing;
    setState(() => b.switchRollover(v, saved: saved));
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final now = DateTime.now();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          widget.existing == null ? 'Anggaran baru' : 'Ubah anggaran',
        ),
        panelBody([
          TextField(
            controller: name,
            maxLength: 40,
            decoration: const InputDecoration(
              labelText: 'Nama',
              hintText: 'Contoh: Makan bulanan',
              counterText: '',
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<Cycle>(
                  isExpanded: true,
                  icon: const Icon(PhB.caretDown, size: 16),
                  initialValue: b.cycle,
                  decoration: const InputDecoration(labelText: 'Siklus'),
                  items: [
                    for (final c in Cycle.values)
                      DropdownMenuItem(value: c, child: Text(cycleLabel[c]!)),
                  ],
                  onChanged: (v) => setState(() {
                    b.cycle = v!;
                    if (v == Cycle.custom) {
                      b.startDate ??= DateTime(now.year, now.month, now.day);
                      b.endDate ??= DateTime(now.year, now.month, now.day + 30);
                    }
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: limit,
                  keyboardType: TextInputType.number,
                  inputFormatters: [ThousandsFormatter()],
                  decoration: const InputDecoration(labelText: 'Batas total'),
                ),
              ),
            ],
          ),
          if (b.cycle == Cycle.custom)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                children: [
                  ActionChip(
                    label: Text('Mulai ${fdate(b.startDate!)}'),
                    onPressed: () async {
                      final p = await showDatePicker(
                        context: context,
                        initialDate: b.startDate!,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (p != null) setState(() => b.startDate = p);
                    },
                  ),
                  ActionChip(
                    label: Text('Selesai ${fdate(b.endDate!)}'),
                    onPressed: () async {
                      final p = await showDatePicker(
                        context: context,
                        initialDate: b.endDate!,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (p != null) setState(() => b.endDate = p);
                    },
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Text(
            'Kategori (kosong = semua pengeluaran) dan batas per kategori',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: context.c.mute,
              fontSize: 13,
            ),
          ),
          for (final c in r.treeOf(TxKind.expense))
            Padding(
              padding: EdgeInsets.only(
                top: 3,
                bottom: 3,
                left: c.parentId == null ? 0 : 28,
              ),
              child: Row(
                children: [
                  Checkbox(
                    value: itemLimits.containsKey(c.id),
                    onChanged: (v) => setState(
                      () => v!
                          ? itemLimits[c.id] = TextEditingController()
                          : itemLimits.remove(c.id),
                    ),
                  ),
                  IconTile(icon: c.icon, color: c.color, size: 34),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      c.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (itemLimits.containsKey(c.id))
                    SizedBox(
                      width: 120,
                      child: TextField(
                        controller: itemLimits[c.id],
                        keyboardType: TextInputType.number,
                        inputFormatters: [ThousandsFormatter()],
                        decoration: const InputDecoration(
                          hintText: 'Batas',
                          isDense: true,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          if (b.cycle != Cycle.custom)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Anggaran bergulir'),
              subtitle: const Text(
                'Sisa periode lalu ditambahkan ke periode ini',
              ),
              value: b.rollover,
              onChanged: _rollover,
            ),
          saveRow(
            context,
            onSave: () async {
              b
                ..name = name.text.trim()
                ..limit = parseAmount(limit.text)
                ..items = [
                  for (final e in itemLimits.entries)
                    BudgetItem(e.key, parseAmount(e.value.text)),
                ];
              if (b.name.isEmpty || b.limit <= 0) {
                return toast(context, 'Isi nama dan batas total');
              }
              if (b.cycle == Cycle.custom &&
                  b.endDate!.isBefore(b.startDate!)) {
                return toast(context, 'Tanggal selesai harus setelah mulai');
              }
              if (b.cycle != Cycle.custom) b.startDate = b.endDate = null;
              await r.upsert(b);
              if (context.mounted) Navigator.pop(context);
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
