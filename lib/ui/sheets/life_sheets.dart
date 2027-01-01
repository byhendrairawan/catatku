import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show newId;
import '../../domain/health.dart';
import '../../domain/policies.dart';
import '../../domain/trips.dart';
import '../../domain/txn_filter.dart';
import '../screens/history_screen.dart' show openHistory;
import '../widgets/common.dart';
import '../widgets/sum_row.dart';
import 'form_parts.dart' show panelBody, parseAmount;
import 'input_parts.dart' show fmtInput, moneyField;
import 'money_plan_sheets.dart' show sheetGap, sheetNote;

Future<void> openTrips(BuildContext c) =>
    showPanel(c, (_) => const TripSheet());
Future<void> openPolicies(BuildContext c) =>
    showPanel(c, (_) => const PolicySheet());

Future<DateTime?> _date(BuildContext context, DateTime at) => showDatePicker(
  context: context,
  initialDate: at,
  firstDate: DateTime(2000),
  lastDate: DateTime(2100),
);

Widget _dateButton(
  BuildContext context,
  String label,
  DateTime at,
  ValueChanged<DateTime> onPicked,
) => OutlinedButton(
  onPressed: () async {
    final d = await _date(context, at);
    if (d != null) onPicked(d);
  },
  child: Column(
    children: [
      Text(label, style: TextStyle(fontSize: 12, color: context.c.mute)),
      Text(fdate(at)),
    ],
  ),
);

// ----------------------------------------------------------------- perjalanan

class TripSheet extends StatefulWidget {
  const TripSheet({super.key});
  @override
  State<TripSheet> createState() => _TripSheetState();
}

class _TripSheetState extends State<TripSheet> {
  Future<void> _edit([Trip? t]) async {
    final r = context.repo;
    final now = dayOf(DateTime.now());
    final trip =
        t ??
        Trip(
          id: newId(),
          name: '',
          start: now,
          end: now.add(const Duration(days: 3)),
        );
    final saved = await showPanel<Trip>(
      context,
      (_) => _TripEditor(trip: trip),
    );
    if (saved == null || !mounted) return;
    final l = tripsOf(r.settings)..removeWhere((x) => x.id == saved.id);
    if (saved.name.isNotEmpty) l.add(saved);
    saveTrips(r.settings, l);
    await r.saveSettings();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final now = DateTime.now();
    final list = tripsOf(r.settings);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Perjalanan',
          subtitle: 'Anggaran liburan atau mudik, dan belanja selama di jalan',
        ),
        panelBody([
          if (list.isEmpty)
            const EmptyLine(
              icon: 'plane',
              text:
                  'Belum ada perjalanan. Buat satu dengan tanggal dan '
                  'anggarannya, lalu catat belanja seperti biasa.',
            ),
          for (final t in list) ...[
            () {
              final s = tripSpend(r, t, now);
              final share = t.budget <= 0
                  ? 0.0
                  : (s.spent / t.budget).clamp(0, 1).toDouble();
              return AppCard(
                padding: const EdgeInsets.all(14),
                child: InkWell(
                  onTap: () => _edit(t),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        t.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        '${fshort(t.start)} sampai ${fdate(t.end)} · ${t.days} hari',
                        style: TextStyle(color: c.mute, fontSize: 13),
                      ),
                      const SizedBox(height: 10),
                      SumRow('Terpakai', m(s.spent), bold: true),
                      if (t.budget > 0) ...[
                        SumRow(
                          s.left >= 0 ? 'Sisa anggaran' : 'Lewat anggaran',
                          m(s.left.abs()),
                        ),
                        if (s.daysLeft > 0 && s.left > 0)
                          SumRow('Aman per hari', m(s.perDayLeft)),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: LinearProgressIndicator(
                            value: share,
                            minHeight: 6,
                            color: s.left < 0 ? c.expense : null,
                          ),
                        ),
                      ],
                      if (s.categories.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          [
                            for (final x in s.categories.take(3))
                              '${x.name} ${m.tight(x.amount)}',
                          ].join(' · '),
                          style: TextStyle(color: c.mute, fontSize: 13),
                        ),
                      ],
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => openHistory(
                            context,
                            filter: TxnFilter(
                              kind: TxKind.expense,
                              range: t.range,
                            ),
                          ),
                          child: Text('Lihat ${s.count} catatannya'),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }(),
            const SizedBox(height: 10),
          ],
          OutlinedButton.icon(
            onPressed: _edit,
            icon: const Icon(PhB.plus, size: 18),
            label: const Text('Perjalanan baru'),
          ),
          sheetNote(
            context,
            'Semua belanja di tanggal perjalanan dihitung. Bila sebagian '
            'catatan diberi tanda seperti #bali, hanya yang bertanda yang '
            'dihitung. Mata uang asing bisa diketik langsung saat mencatat, '
            'mis. 50 USD.',
          ),
        ]),
      ],
    );
  }
}

class _TripEditor extends StatefulWidget {
  const _TripEditor({required this.trip});
  final Trip trip;
  @override
  State<_TripEditor> createState() => _TripEditorState();
}

class _TripEditorState extends State<_TripEditor> {
  late final name = TextEditingController(text: widget.trip.name);
  late final budget = TextEditingController(text: fmtInput(widget.trip.budget));
  late DateTime start = widget.trip.start, end = widget.trip.end;

  @override
  void dispose() {
    name.dispose();
    budget.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(
        widget.trip.name.isEmpty ? 'Perjalanan baru' : 'Ubah perjalanan',
      ),
      panelBody([
        TextField(
          controller: name,
          maxLength: 40,
          decoration: const InputDecoration(
            labelText: 'Nama',
            hintText: 'Contoh: Mudik Blitar',
            counterText: '',
          ),
        ),
        sheetGap,
        Row(
          children: [
            Expanded(
              child: _dateButton(context, 'Berangkat', start, (d) {
                setState(() {
                  start = d;
                  if (end.isBefore(start)) end = start;
                });
              }),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _dateButton(context, 'Pulang', end, (d) {
                setState(() => end = d.isBefore(start) ? start : d);
              }),
            ),
          ],
        ),
        sheetGap,
        moneyField(context, budget, 'Anggaran (opsional)'),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () {
            final t = widget.trip
              ..name = name.text.trim()
              ..start = start
              ..end = end
              ..budget = parseAmount(budget.text);
            if (t.name.isEmpty) return toast(context, 'Isi nama perjalanannya');
            Navigator.pop(context, t);
          },
          child: const Text('Simpan'),
        ),
        if (widget.trip.name.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.pop(context, widget.trip..name = ''),
            child: Text(
              'Hapus perjalanan',
              style: TextStyle(color: context.c.expense),
            ),
          ),
      ]),
    ],
  );
}

// ---------------------------------------------------------------- asuransi

class PolicySheet extends StatefulWidget {
  const PolicySheet({super.key});
  @override
  State<PolicySheet> createState() => _PolicySheetState();
}

class _PolicySheetState extends State<PolicySheet> {
  Future<void> _edit([Policy? p]) async {
    final r = context.repo;
    final saved = await showPanel<Policy>(
      context,
      (_) => _PolicyEditor(
        policy: p ?? Policy(id: newId(), name: ''),
      ),
    );
    if (saved == null || !mounted) return;
    final l = policiesOf(r.settings)..removeWhere((x) => x.id == saved.id);
    if (saved.name.isNotEmpty) l.add(saved);
    savePolicies(r.settings, l);
    await r.saveSettings();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final now = DateTime.now();
    final list = policiesOf(r.settings);
    final income = monthlyAverage(r, now).income;
    final pr = protectionOf(list, income);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Proteksi',
          subtitle: 'Asuransi, premi, jatuh tempo, dan cukup tidaknya',
        ),
        panelBody([
          if (list.isEmpty)
            const EmptyLine(
              icon: 'shield',
              text:
                  'Belum ada polis. Tambahkan BPJS, asuransi kesehatan, jiwa, '
                  'atau kendaraan supaya premi dan jatuh temponya terpantau.',
            )
          else ...[
            ResultBox(
              label: 'Premi setahun',
              value: m(pr.premiumYear),
              rows: [
                if (income > 0)
                  SumRow('Dari pemasukan setahun', fmtPercent(pr.premiumShare)),
                SumRow('Uang pertanggungan jiwa', m(pr.lifeCover)),
              ],
            ),
            const SizedBox(height: 12),
            for (final p in list)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(PhF.shieldCheck, color: c.brand),
                title: Text(p.name),
                subtitle: Text(
                  [
                    p.kind.label,
                    if (p.premium > 0)
                      '${m.tight(p.premium)} tiap ${p.every == 12 ? 'tahun' : '${p.every} bulan'}',
                    if (p.dueFrom(now) case final d?) 'berikutnya ${fdate(d)}',
                  ].join(' · '),
                ),
                onTap: () => _edit(p),
              ),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _edit,
            icon: const Icon(PhB.plus, size: 18),
            label: const Text('Tambah polis'),
          ),
          const SizedBox(height: 12),
          Text('Cek cepat', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          _check(
            context,
            pr.hasHealth,
            pr.hasHealth
                ? 'Sudah ada asuransi kesehatan.'
                : 'Belum ada asuransi kesehatan. BPJS Kesehatan biasanya '
                      'jadi yang pertama.',
          ),
          if (income > 0)
            _check(
              context,
              pr.lifeGap == 0,
              pr.lifeGap == 0
                  ? 'Uang pertanggungan jiwa sudah sekitar 10 kali pemasukan setahun.'
                  : 'Bila ada yang bergantung pada pemasukanmu, patokan umum '
                        'asuransi jiwa ${m.tight(pr.lifeNeed)} (10 kali '
                        'pemasukan setahun). Kurang ${m.tight(pr.lifeGap)}.',
            ),
          if (income > 0 && pr.premiumYear > 0)
            _check(
              context,
              pr.premiumShare <= .1,
              pr.premiumShare <= .1 ? 'Premi masih di bawah 10% pemasukan.' : 'Premi lebih dari 10% pemasukan; periksa yang tumpang tindih.',
            ),
          sheetNote(
            context,
            'Premi tiga bulanan atau tahunan ikut masuk Dana tagihan tahunan. '
            'Patokannya pedoman umum, bukan saran produk.',
          ),
        ]),
      ],
    );
  }

  Widget _check(BuildContext context, bool ok, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          ok ? PhF.checkCircle : PhF.warningCircle,
          size: 18,
          color: ok ? context.c.income : context.c.gold,
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

class _PolicyEditor extends StatefulWidget {
  const _PolicyEditor({required this.policy});
  final Policy policy;
  @override
  State<_PolicyEditor> createState() => _PolicyEditorState();
}

class _PolicyEditorState extends State<_PolicyEditor> {
  late final name = TextEditingController(text: widget.policy.name);
  late final premium = TextEditingController(
    text: fmtInput(widget.policy.premium),
  );
  late final cover = TextEditingController(text: fmtInput(widget.policy.cover));
  late PolicyKind kind = widget.policy.kind;
  late int every = widget.policy.every;
  late DateTime next = widget.policy.next ?? dayOf(DateTime.now());

  @override
  void dispose() {
    name.dispose();
    premium.dispose();
    cover.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(widget.policy.name.isEmpty ? 'Polis baru' : 'Ubah polis'),
      panelBody([
        TextField(
          controller: name,
          maxLength: 40,
          decoration: const InputDecoration(
            labelText: 'Nama',
            hintText: 'Contoh: BPJS Kesehatan',
            counterText: '',
          ),
        ),
        sheetGap,
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final k in PolicyKind.values)
              ChoiceChip(
                label: Text(k.label),
                selected: kind == k,
                onSelected: (_) => setState(() => kind = k),
              ),
          ],
        ),
        sheetGap,
        moneyField(context, premium, 'Premi sekali bayar'),
        sheetGap,
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (n, label) in const [
              (1, 'Bulanan'),
              (3, '3 bulan'),
              (6, '6 bulan'),
              (12, 'Tahunan'),
            ])
              ChoiceChip(
                label: Text(label),
                selected: every == n,
                onSelected: (_) => setState(() => every = n),
              ),
          ],
        ),
        sheetGap,
        _dateButton(context, 'Jatuh tempo berikutnya', next, (d) {
          setState(() => next = d);
        }),
        sheetGap,
        moneyField(context, cover, 'Uang pertanggungan (opsional)'),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () {
            final p = widget.policy
              ..name = name.text.trim()
              ..kind = kind
              ..premium = parseAmount(premium.text)
              ..every = every
              ..next = next
              ..cover = parseAmount(cover.text);
            if (p.name.isEmpty) return toast(context, 'Isi nama polisnya');
            Navigator.pop(context, p);
          },
          child: const Text('Simpan'),
        ),
        if (widget.policy.name.isNotEmpty)
          TextButton(
            onPressed: () => Navigator.pop(context, widget.policy..name = ''),
            child: Text(
              'Hapus polis',
              style: TextStyle(color: context.c.expense),
            ),
          ),
      ]),
    ],
  );
}
