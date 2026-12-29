import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show newId, tEvents;
import '../../data/seed.dart' show rootColors;
import '../../domain/event_plan.dart';
import '../../domain/subscriptions.dart' show daysBetween;
import '../widgets/common.dart';
import '../widgets/sum_row.dart';
import 'txn_sheets.dart' show chooseAccount, openTxnSheet;
import 'form_parts.dart' show panelBody, parseAmount, saveRow;
import 'goal_sheets.dart' show GoalEditor;
import 'input_parts.dart' show dateChip, fmtInput, moneyField;

/// Rencana acara: anggaran per pos dan yang sudah dibayar.
Future<void> openEvents(BuildContext c) =>
    showPanel(c, (_) => const EventList());

String _when(EventPlan e) {
  final d = e.date;
  if (d == null) return 'Tanggal belum ditentukan';
  final n = daysBetween(DateTime.now(), d);
  return switch (n) {
    0 => 'Hari ini',
    > 0 => '${fdate(d)}, $n hari lagi',
    _ => fdate(d),
  };
}

class EventList extends StatelessWidget {
  const EventList({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Rencana acara',
          subtitle: 'Nikah, mudik, syukuran, dan acara besar lain',
        ),
        panelBody([
          for (final e in r.events) ...[
            Builder(
              builder: (context) {
                final s = eventStatus(r, e);
                return AppCard(
                  padding: const EdgeInsets.all(16),
                  onTap: () => showPanel(context, (_) => EventDetail(e.id)),
                  child: Row(
                    children: [
                      IconTile(icon: e.icon, color: 0xFFAE3EC9, size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              _when(e),
                              style: TextStyle(
                                color: context.c.mute,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ProgressBar(
                              value: s.plan == 0 ? 0 : s.paid / s.plan,
                              color: s.paid > s.plan
                                  ? context.c.expense
                                  : context.c.income,
                              height: 6,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${m.tight(s.paid)} dari ${m.tight(s.plan)}',
                              style: TextStyle(
                                color: context.c.mute,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 12),
          ],
          Text(
            r.events.isEmpty ? 'Mulai dari contoh' : 'Acara baru',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              for (final t in eventTemplates)
                ActionChip(
                  avatar: IconTile(
                    icon: t.$2,
                    color: rootColors[t.$3] ?? 0xFFAE3EC9,
                    size: 24,
                  ),
                  label: Text(t.$1),
                  onPressed: () =>
                      showPanel(context, (_) => EventEditor(template: t)),
                ),
              ActionChip(
                avatar: const Icon(PhB.plus, size: 18),
                label: const Text('Acara lain'),
                onPressed: () => showPanel(context, (_) => const EventEditor()),
              ),
            ],
          ),
        ]),
      ],
    );
  }
}

class EventEditor extends StatefulWidget {
  const EventEditor({super.key, this.existing, this.template});
  final EventPlan? existing;
  final (String, String, String, List<String>)? template;
  @override
  State<EventEditor> createState() => _EventEditorState();
}

class _EventEditorState extends State<EventEditor> {
  late DateTime? date = widget.existing?.date;
  late final name = TextEditingController(
    text: widget.existing?.name ?? widget.template?.$1,
  );

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final n = name.text.trim();
    if (n.isEmpty) return toast(context, 'Isi nama acara');
    final r = context.repo;
    final t = widget.template;
    final old = widget.existing;
    final e =
        (old == null ? null : r.live(old)) ??
        EventPlan(
          id: newId(),
          name: n,
          icon: t?.$2 ?? 'party',
          categoryId: r.byPath(TxKind.expense, t?.$3 ?? 'Hajatan')?.id,
          items: [
            for (final (i, s) in (t?.$4 ?? const <String>[]).indexed)
              EventItem('$i', s, 0),
          ],
        );
    e
      ..name = n
      ..date = date;
    await r.upsert(e);
    if (!mounted) return;
    final nav = Navigator.of(context)..pop();
    if (old == null) {
      showPanel<void>(nav.context, (_) => EventDetail(e.id)).ignore();
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(widget.existing == null ? 'Acara baru' : 'Ubah acara'),
      panelBody([
        TextField(
          controller: name,
          maxLength: 60,
          decoration: const InputDecoration(
            labelText: 'Nama acara',
            hintText: 'Contoh: Nikahan Rani',
            counterText: '',
          ),
        ),
        const SizedBox(height: 8),
        dateChip(context, 'Tanggal', date, (d) => setState(() => date = d)),
        saveRow(
          context,
          onSave: save,
          onDelete: widget.existing == null
              ? null
              : () async {
                  await context.repo.remove(widget.existing!);
                  if (context.mounted) {
                    Navigator.of(context)
                      ..pop()
                      ..maybePop();
                  }
                },
        ),
      ]),
    ],
  );
}

class EventDetail extends StatelessWidget {
  const EventDetail(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final e = r.byId(tEvents, id) as EventPlan?;
    if (e == null || e.deleted) return const SizedBox(height: 80);
    final m = moneyOf(context);
    final c = context.c;
    final s = eventStatus(r, e);
    final need = eventMonthlyNeed(e, s.left, DateTime.now());
    final other = s.byItem[null] ?? 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          e.name,
          subtitle: _when(e),
          trailing: IconButton(
            tooltip: 'Ubah acara',
            onPressed: () =>
                showPanel(context, (_) => EventEditor(existing: e)),
            icon: Icon(PhR.pencilSimple, color: c.mute),
          ),
        ),
        panelBody([
          ResultBox(
            label: s.paid > s.plan && s.plan > 0
                ? 'Lebih dari rencana'
                : 'Masih perlu dibayar',
            value: m(s.paid > s.plan ? s.paid - s.plan : s.left),
            rows: [
              SumRow('Rencana', m(s.plan)),
              SumRow('Sudah dibayar', m(s.paid)),
              if (need != null) SumRow('Sisihkan per bulan', m(need)),
            ],
          ),
          const SizedBox(height: 16),
          Text('Pos biaya', style: Theme.of(context).textTheme.titleSmall),
          if (e.items.isEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Tambahkan pos seperti katering atau tiket.',
              style: TextStyle(color: c.mute),
            ),
          ],
          for (final i in e.items)
            InkWell(
              borderRadius: context.look.small,
              onTap: () => showPanel(context, (_) => EventItemSheet(id, i.id)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: _ItemLine(i, s.byItem[i.id] ?? 0),
              ),
            ),
          if (other > 0) SumRow('Di luar pos', m(other)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () =>
                showPanel(context, (_) => EventItemSheet(id, null)),
            icon: const Icon(PhB.plus, size: 18),
            label: const Text('Tambah pos'),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              if (s.paid > 0)
                LinkButton(
                  'Lihat pembayaran',
                  onPressed: () =>
                      openTxnSheet(context, e.name, (r) => eventTxns(r, id)),
                ),
              if (s.left > 0)
                LinkButton(
                  'Nabung untuk ini',
                  onPressed: () => showPanel(
                    context,
                    (_) => GoalEditor(name: e.name, target: s.left),
                  ),
                ),
            ],
          ),
        ]),
      ],
    );
  }
}

class _ItemLine extends StatelessWidget {
  const _ItemLine(this.item, this.paid);
  final EventItem item;
  final int paid;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final m = moneyOf(context);
    final over = item.plan > 0 && paid > item.plan;
    final full = item.plan > 0 && paid == item.plan;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                item.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 8),
            if (full) Pill('Lunas', color: c.income),
            if (over) Pill('Lebih', color: c.expense),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          item.plan == 0 && paid == 0
              ? 'Isi perkiraan biaya'
              : item.plan == 0
              ? 'Dibayar ${m.tight(paid)}'
              : '${m.tight(paid)} dari ${m.tight(item.plan)}',
          style: TextStyle(
            color: item.plan == 0 && paid == 0 ? c.brand : c.mute,
            fontSize: 13,
            fontFeatures: moneyFeatures,
          ),
        ),
        if (item.plan > 0) ...[
          const SizedBox(height: 8),
          ProgressBar(
            value: paid / item.plan,
            color: over ? c.expense : c.income,
            height: 6,
          ),
        ],
      ],
    );
  }
}

/// Ubah satu pos, atau catat pembayarannya (DP, pelunasan).
class EventItemSheet extends StatefulWidget {
  const EventItemSheet(this.eventId, this.itemId, {super.key});
  final String eventId;

  /// Null = pos baru.
  final String? itemId;
  @override
  State<EventItemSheet> createState() => _EventItemSheetState();
}

class _EventItemSheetState extends State<EventItemSheet> {
  final name = TextEditingController(),
      plan = TextEditingController(),
      pay = TextEditingController();
  EventPlan? e;
  EventItem? item;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (e != null) return;
    final r = context.repo;
    e = r.byId(tEvents, widget.eventId)! as EventPlan;
    item = e!.items.where((i) => i.id == widget.itemId).firstOrNull;
    if (item == null) return;
    name.text = item!.name;
    plan.text = fmtInput(item!.plan);
    final left = item!.plan - (eventStatus(r, e!).byItem[item!.id] ?? 0);
    pay.text = fmtInput(left > 0 ? left : 0);
  }

  @override
  void dispose() {
    for (final t in [name, plan, pay]) {
      t.dispose();
    }
    super.dispose();
  }

  bool apply() {
    final n = name.text.trim();
    if (n.isEmpty) {
      toast(context, 'Isi nama pos');
      return false;
    }
    // Acara bisa berubah dari perangkat lain selama lembar ini terbuka.
    e = context.repo.live(e!);
    if (item != null) {
      final now = e!.items.where((i) => i.id == item!.id).firstOrNull;
      if (now == null) e!.items = [...e!.items, item!];
      item = now ?? item;
    }
    if (item == null) {
      item = EventItem(newId(), n, 0);
      e!.items = [...e!.items, item!];
    }
    item!
      ..name = n
      ..plan = parseAmount(plan.text);
    return true;
  }

  Future<void> save() async {
    if (!apply()) return;
    await context.repo.upsert(e!);
    if (mounted) Navigator.pop(context);
  }

  Future<void> record() async {
    final r = context.repo;
    final v = parseAmount(pay.text);
    if (v <= 0) return toast(context, 'Isi jumlah yang dibayar');
    final acc = await chooseAccount(context, 'Dibayar dari', r.accounts);
    if (acc == null || !mounted || !apply()) return;
    await r.upsert(e!, notify: false);
    await payEvent(r, e!, item!, v, acc.id);
    if (!mounted) return;
    toast(context, 'Pembayaran ${moneyOf(context)(v)} dicatat');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(widget.itemId == null ? 'Pos baru' : item!.name),
      panelBody([
        TextField(
          controller: name,
          autofocus: widget.itemId == null,
          maxLength: 60,
          decoration: const InputDecoration(
            labelText: 'Nama pos',
            counterText: '',
          ),
        ),
        const SizedBox(height: 12),
        moneyField(context, plan, 'Perkiraan biaya'),
        saveRow(
          context,
          onSave: save,
          onDelete: widget.itemId == null
              ? null
              : () async {
                  e = context.repo.live(e!);
                  e!.items = [
                    for (final i in e!.items)
                      if (i.id != item!.id) i,
                  ];
                  await context.repo.upsert(e!);
                  if (context.mounted) Navigator.pop(context);
                },
        ),
        if (widget.itemId != null) ...[
          const SizedBox(height: 24),
          Text(
            'Catat pembayaran',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          moneyField(context, pay, 'DP, cicilan, atau pelunasan'),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => once(this, record),
            icon: const Icon(PhB.arrowUpRight, size: 18),
            label: const Text('Catat pembayaran'),
          ),
        ],
      ]),
    ],
  );
}
