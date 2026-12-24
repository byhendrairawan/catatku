import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show newId, tKas;
import '../../domain/kas.dart';
import '../widgets/common.dart';
import '../widgets/sum_row.dart';
import 'managers.dart' show panelBody, parseAmount, saveRow;
import 'plans.dart' show dateChip, fmtInput, moneyField;

/// Kas bersama: iuran anggota, pengeluaran, dan laporan untuk grup.
Future<void> openKas(BuildContext c) => showPanel(c, (_) => const KasList());

String _period(Kas k, DateTime start) => k.weekly
    ? 'minggu ${fshort(start)}'
    : '${bulanPanjang[start.month - 1]} ${start.year}';

class KasList extends StatelessWidget {
  const KasList({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final now = DateTime.now();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Kas bersama',
          subtitle: 'RT, kelas, masjid, atau komunitas. Terpisah dari uangmu',
        ),
        panelBody([
          if (r.kasList.isEmpty)
            const EmptyState(
              icon: 'people',
              title: 'Belum ada kas',
              subtitle: 'Centang yang sudah bayar, laporannya siap dikirim',
            ),
          for (final k in r.kasList) ...[
            AppCard(
              padding: const EdgeInsets.all(16),
              onTap: () => showPanel(context, (_) => KasDetail(k.id)),
              child: Row(
                children: [
                  const IconTile(icon: 'people', color: 0xFF1C7ED6, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          k.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          'Saldo ${m(kasTotals(k).balance)}',
                          style: TextStyle(color: context.c.mute, fontSize: 13),
                        ),
                        Text(
                          '${k.members.where((x) => kasPaid(k, kasKey(k, now), x.id)).length} dari ${k.members.length} sudah bayar ${k.weekly ? 'minggu' : 'bulan'} ini',
                          style: TextStyle(color: context.c.mute, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          FilledButton.icon(
            onPressed: () => showPanel(context, (_) => const KasEditor()),
            icon: const Icon(PhB.plus, size: 18),
            label: const Text('Kas baru'),
          ),
        ]),
      ],
    );
  }
}

class KasDetail extends StatefulWidget {
  const KasDetail(this.id, {super.key});
  final String id;
  @override
  State<KasDetail> createState() => _KasDetailState();
}

class _KasDetailState extends State<KasDetail> {
  int offset = 0;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final k = r.byId(tKas, widget.id) as Kas?;
    if (k == null || k.deleted) return const SizedBox(height: 80);
    final m = moneyOf(context);
    final c = context.c;
    final t = kasTotals(k);
    final start = kasShift(k, kasStart(k, DateTime.now()), offset);
    final key = kasKey(k, start);
    final n = k.members.where((x) => kasPaid(k, key, x.id)).length;
    final entries = [...k.entries]..sort((a, b) => b.at.compareTo(a.at));
    final title = _period(k, start);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          k.name,
          subtitle:
              'Iuran ${m(k.dues)} per ${k.weekly ? 'minggu' : 'bulan'}, ${k.members.length} anggota',
          trailing: IconButton(
            tooltip: 'Ubah kas',
            onPressed: () => showPanel(context, (_) => KasEditor(existing: k)),
            icon: Icon(PhR.pencilSimple, color: c.mute),
          ),
        ),
        panelBody([
          ResultBox(
            label: 'Saldo kas',
            value: m(t.balance),
            rows: [
              if (k.opening != 0) SumRow('Saldo awal', m(k.opening)),
              SumRow('Masuk', m(t.income)),
              SumRow('Keluar', m(t.spent)),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              IconButton(
                tooltip: 'Sebelumnya',
                onPressed: () => setState(() => offset--),
                icon: const Icon(PhB.caretLeft, size: 18),
              ),
              Expanded(
                child: Text(
                  'Iuran $title',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              IconButton(
                tooltip: 'Berikutnya',
                onPressed: () => setState(() => offset++),
                icon: const Icon(PhB.caretRight, size: 18),
              ),
            ],
          ),
          Text(
            '$n dari ${k.members.length} sudah bayar',
            textAlign: TextAlign.center,
            style: TextStyle(color: c.mute, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final x in k.members)
                FilterChip(
                  label: Text(x.name, overflow: TextOverflow.ellipsis),
                  selected: kasPaid(k, key, x.id),
                  onSelected: (_) {
                    haptic(context);
                    toggleKas(k, key, x.id);
                    r.upsert(k);
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => showPanel(context, (_) => KasEntryEditor(k.id)),
            icon: const Icon(PhB.plus, size: 18),
            label: const Text('Catat uang keluar atau masuk'),
          ),
          for (final e in entries.take(30))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                e.memo,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
              subtitle: Text(fdate(e.at)),
              trailing: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * .4,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${e.amount < 0 ? '−' : '+'}${m(e.amount.abs())}',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: e.amount < 0 ? c.ink : c.income,
                      fontFeatures: moneyFeatures,
                    ),
                  ),
                ),
              ),
              onTap: () =>
                  showPanel(context, (_) => KasEntryEditor(k.id, existing: e)),
            ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: LinkButton(
              'Salin laporan untuk grup',
              icon: PhR.copy,
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(text: kasText(k, key, title, m.plain, fdate)),
                );
                if (context.mounted) toast(context, 'Laporan disalin');
              },
            ),
          ),
        ]),
      ],
    );
  }
}

class KasEntryEditor extends StatefulWidget {
  const KasEntryEditor(this.kasId, {super.key, this.existing});
  final String kasId;
  final KasEntry? existing;
  @override
  State<KasEntryEditor> createState() => _KasEntryEditorState();
}

class _KasEntryEditorState extends State<KasEntryEditor> {
  late bool out = (widget.existing?.amount ?? -1) < 0;
  late DateTime at = widget.existing?.at ?? DateTime.now();
  late final amount = TextEditingController(
    text: fmtInput(widget.existing?.amount.abs() ?? 0),
  );
  late final memo = TextEditingController(text: widget.existing?.memo);

  @override
  void dispose() {
    amount.dispose();
    memo.dispose();
    super.dispose();
  }

  /// Catatan selain yang sedang diubah. Dicari menurut isinya bila barisnya
  /// sudah diganti sinkron selagi lembar ini terbuka, supaya tidak dobel.
  List<KasEntry> _others(Kas k) {
    final old = widget.existing;
    if (old == null) return k.entries;
    var i = k.entries.indexWhere((x) => identical(x, old));
    if (i < 0) {
      i = k.entries.indexWhere(
        (x) => x.at == old.at && x.amount == old.amount && x.memo == old.memo,
      );
    }
    return i < 0 ? k.entries : ([...k.entries]..removeAt(i));
  }

  Future<void> save() async {
    final v = parseAmount(amount.text);
    if (v <= 0) return toast(context, 'Isi jumlah');
    final r = context.repo;
    final k = r.byId(tKas, widget.kasId)! as Kas;
    if (widget.existing == null && k.entries.length >= 500) {
      return toast(context, 'Catatan penuh. Buat kas baru untuk tahun ini');
    }
    final text = memo.text.trim();
    final e = KasEntry(
      at,
      out ? -v : v,
      text.isEmpty ? (out ? 'Uang keluar' : 'Uang masuk') : text,
    );
    k.entries = [..._others(k), e];
    await r.upsert(k);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(widget.existing == null ? 'Catat kas' : 'Ubah catatan kas'),
      panelBody([
        Segmented<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('Keluar')),
            ButtonSegment(value: false, label: Text('Masuk')),
          ],
          selected: {out},
          onSelectionChanged: (v) => setState(() => out = v.first),
        ),
        const SizedBox(height: 12),
        moneyField(context, amount, 'Jumlah'),
        const SizedBox(height: 12),
        TextField(
          controller: memo,
          maxLength: 80,
          decoration: InputDecoration(
            labelText: 'Keterangan',
            hintText: out ? 'Contoh: Konsumsi rapat' : 'Contoh: Donasi',
            counterText: '',
          ),
        ),
        const SizedBox(height: 8),
        dateChip(
          context,
          'Tanggal',
          at,
          (d) => setState(() => at = d ?? at),
          clearable: false,
        ),
        saveRow(
          context,
          onSave: save,
          onDelete: widget.existing == null
              ? null
              : () async {
                  final r = context.repo;
                  final k = r.byId(tKas, widget.kasId)! as Kas;
                  k.entries = _others(k);
                  await r.upsert(k);
                  if (context.mounted) Navigator.pop(context);
                },
        ),
      ]),
    ],
  );
}

class KasEditor extends StatefulWidget {
  const KasEditor({super.key, this.existing});
  final Kas? existing;
  @override
  State<KasEditor> createState() => _KasEditorState();
}

class _KasEditorState extends State<KasEditor> {
  static const _limit = 80;
  late final Kas k = widget.existing != null
      ? Kas.fromJson(widget.existing!.toJson())
      : Kas(id: newId(), name: '');
  late final name = TextEditingController(text: k.name);
  late final dues = TextEditingController(text: fmtInput(k.dues));
  late final opening = TextEditingController(text: fmtInput(k.opening));
  final friend = TextEditingController();
  final focus = FocusNode();

  @override
  void dispose() {
    for (final t in [name, dues, opening, friend]) {
      t.dispose();
    }
    focus.dispose();
    super.dispose();
  }

  void add() {
    final names = friend.text
        .split(RegExp(r'[,\n]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);
    if (names.isEmpty) return;
    if (k.members.length + names.length > _limit) {
      return toast(context, 'Satu kas paling banyak $_limit anggota');
    }
    setState(() {
      for (final n in names) {
        k.members = [
          ...k.members,
          KasMember(nextMember(k), n.length > 40 ? n.substring(0, 40) : n),
        ];
      }
      friend.clear();
    });
    focus.requestFocus();
  }

  Future<void> save() async {
    add();
    k
      ..name = name.text.trim()
      ..dues = parseAmount(dues.text)
      ..opening = parseAmount(opening.text);
    if (k.name.isEmpty) return toast(context, 'Isi nama kas');
    if (k.members.isEmpty) return toast(context, 'Tambah minimal satu anggota');
    // Masih ada nama yang belum masuk karena batas anggota.
    if (friend.text.trim().isNotEmpty) return;
    final r = context.repo;
    // Iuran dan catatan bisa bertambah dari perangkat lain selagi diubah.
    if (r.byId(tKas, k.id) case final Kas now) {
      k
        ..paid = now.paid
        ..entries = now.entries;
    }
    await r.upsert(k);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(widget.existing == null ? 'Kas baru' : 'Ubah kas'),
      panelBody([
        TextField(
          controller: name,
          maxLength: 60,
          decoration: const InputDecoration(
            labelText: 'Nama kas',
            hintText: 'Contoh: RT 05, kelas 6A, futsal',
            counterText: '',
          ),
        ),
        const SizedBox(height: 12),
        moneyField(context, dues, 'Iuran per anggota'),
        const SizedBox(height: 12),
        // Kunci periode ikut jenisnya, jadi tidak bisa ditukar setelah ada
        // yang membayar.
        if (k.paid.isEmpty) ...[
          Segmented<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Tiap bulan')),
              ButtonSegment(value: true, label: Text('Tiap minggu')),
            ],
            selected: {k.weekly},
            onSelectionChanged: (v) => setState(() => k.weekly = v.first),
          ),
          const SizedBox(height: 12),
        ],
        moneyField(context, opening, 'Saldo awal (opsional)'),
        const SizedBox(height: 16),
        Text(
          'Anggota (${k.members.length})',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final x in k.members)
              InputChip(
                label: Text(x.name, overflow: TextOverflow.ellipsis),
                deleteButtonTooltipMessage: 'Hapus ${x.name}',
                onDeleted: () => setState(
                  () => k.members = [
                    for (final y in k.members)
                      if (y.id != x.id) y,
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextField(
          controller: friend,
          focusNode: focus,
          maxLength: 1000,
          textCapitalization: TextCapitalization.words,
          onSubmitted: (_) => add(),
          decoration: InputDecoration(
            labelText: 'Tambah anggota',
            hintText: 'Bu Sri, Pak Budi, Dewi',
            counterText: '',
            suffixIcon: IconButton(
              tooltip: 'Tambah',
              icon: const Icon(PhB.plus, size: 18),
              onPressed: add,
            ),
          ),
        ),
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
