import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/asset_ops.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/txn_links.dart' show restoreTxns;
import '../../domain/asset.dart';
import '../../domain/invest.dart' show fmtUnits, parseUnits;
import '../widgets/common.dart';
import 'invest_parts.dart' show DecimalFormatter, gainColor;
import 'form_parts.dart';
import 'input_parts.dart';
import 'debt_sheets.dart';
import 'tax_sheet.dart' show openTaxItem;
import 'vehicles.dart' show openVehicle;

Future<void> openAsset(BuildContext c, OwnedAsset a) =>
    showPanel(c, (_) => AssetDetail(id: a.id));

Future<void> openAssetEditor(
  BuildContext c, {
  OwnedAsset? existing,
  OwnedAsset? draft,
}) => showPanel(c, (_) => AssetEditor(existing: existing, draft: draft));

/// "menyusut Rp 100.000 per bulan", atau null bila nilainya tetap.
String? changeText(Money m, int perMonth) => perMonth == 0
    ? null
    : '${perMonth < 0 ? 'menyusut' : 'naik'} ${m.tight(perMonth.abs())} per bulan';

/// Draf barang dari kendaraan yang sudah dicatat di Rencana.
OwnedAsset assetFromVehicle(Vehicle v) {
  final k = assetKindOf(v.kind == VehicleKind.motor ? 'motor' : 'car');
  return OwnedAsset(
    id: newId(),
    name: v.name,
    kind: k.key,
    cost: 0,
    trend: k.trend,
    lifeMonths: k.years * 12,
    vehicleId: v.id,
    debtId: v.debtId,
  );
}

/// Pilihan tanggal sampai hari ini; rumah bisa dibeli puluhan tahun lalu.
Widget _pastDate(
  BuildContext context,
  String label,
  DateTime d,
  ValueChanged<DateTime> on, {
  DateTime? first,
  DateTime? last,
}) => Align(
  alignment: Alignment.centerLeft,
  widthFactor: 1,
  child: ActionChip(
    avatar: const Icon(PhR.calendarBlank, size: 18),
    label: Text('$label: ${fdate(d)}'),
    onPressed: () async {
      final now = last ?? dayOf(DateTime.now());
      final p = await showDatePicker(
        context: context,
        initialDate: d.isAfter(now) ? now : d,
        firstDate: first ?? DateTime(1950),
        lastDate: now,
      );
      if (p != null) on(p);
    },
  ),
);

// ================================================================ tambah / ubah

class AssetEditor extends StatefulWidget {
  const AssetEditor({super.key, this.existing, this.draft});
  final OwnedAsset? existing;

  /// Isian awal untuk barang baru, mis. dari kendaraan.
  final OwnedAsset? draft;
  @override
  State<AssetEditor> createState() => _AssetEditorState();
}

class _AssetEditorState extends State<AssetEditor> {
  /// Salinan kerja; yang tersimpan baru disentuh saat Simpan.
  late final OwnedAsset a = OwnedAsset.fromJson(
    (widget.existing ??
            widget.draft ??
            OwnedAsset(id: newId(), name: '', kind: 'phone', cost: 0))
        .toJson(),
  );
  late final isNew = widget.existing == null;
  late final name = TextEditingController(text: a.name);
  late final cost = TextEditingController(text: fmtInput(a.cost));
  late final years = TextEditingController(
    text: fmtUnits(a.lifeMonths / 12, digits: 2),
  );
  late final residual = TextEditingController(text: fmtInput(a.residual));
  late final growth = TextEditingController(
    text: a.growth > 0 || (!isNew && a.trend == AssetTrend.rising)
        ? fmtUnits(a.growth, digits: 2)
        : '5',
  );
  late final today = TextEditingController();
  late final note = TextEditingController(text: a.note);

  /// Nilai sisa mengikuti harga beli sampai diketik sendiri.
  late bool ownResidual = !isNew;
  late bool allKinds = assetKinds.indexWhere((k) => k.key == a.kind) >= 8;

  @override
  void initState() {
    super.initState();
    if (widget.existing == null && widget.draft == null) _useKind('phone');
  }

  @override
  void dispose() {
    for (final c in [name, cost, years, residual, growth, today, note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _useKind(String key) {
    final k = assetKindOf(key);
    a.kind = key;
    // Barang yang sudah tersimpan tidak diubah hitungannya diam-diam.
    if (!isNew) return;
    a.trend = k.trend;
    years.text = '${k.years}';
    ownResidual = false;
    _fillResidual();
  }

  void _fillResidual() {
    if (ownResidual) return;
    final v = parseAmount(cost.text) * assetKindOf(a.kind).keep ~/ 100;
    residual.text = fmtInput(v);
  }

  /// Menyalin isian kolom ke [a].
  void _read() {
    a
      ..name = name.text.trim()
      ..cost = parseAmount(cost.text)
      ..lifeMonths = ((parseUnits(years.text) ?? 0) * 12).round().clamp(1, 1200)
      ..residual = parseAmount(residual.text)
      ..growth = (parseUnits(growth.text) ?? 0).clamp(0, 100).toDouble()
      ..note = note.text.trim();
  }

  Future<void> _save() async {
    _read();
    if (a.name.isEmpty || a.cost <= 0) {
      return toast(context, 'Isi nama barang dan harga belinya');
    }
    if (a.trend.falls && a.residual > a.cost) {
      return toast(context, 'Nilai sisa tidak bisa melebihi harga beli');
    }
    final r = context.repo;
    final now = parseAmount(today.text);
    var out = a;
    if (!isNew) {
      // Nilai baru atau penjualan dari perangkat lain tidak boleh tertimpa.
      out = r.live(widget.existing!)
        ..name = a.name
        ..kind = a.kind
        ..cost = a.cost
        ..boughtAt = a.boughtAt
        ..trend = a.trend
        ..lifeMonths = a.lifeMonths
        ..residual = a.residual
        ..growth = a.growth
        ..debtId = a.debtId
        ..vehicleId = a.vehicleId
        ..warranty = a.warranty
        ..note = a.note;
    } else if (now > 0) {
      appraise(out, DateTime.now(), now);
    }
    await r.upsert(out);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final r = context.repo;
    final nav = Navigator.of(context);
    final ms = ScaffoldMessenger.of(context);
    final x = r.live(widget.existing!);
    final snap = await deleteAsset(r, x);
    nav.pop();
    ms
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${x.name} dihapus'),
          action: SnackBarAction(
            label: 'Batalkan',
            onPressed: () => restoreTxns(r, snap),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final k = assetKindOf(a.kind);
    _read();
    final now = DateTime.now();
    final typed = parseAmount(today.text);
    final preview = OwnedAsset.fromJson(a.toJson());
    if (isNew && typed > 0) appraise(preview, now, typed);
    final value = assetValue(preview, now);
    final change = changeText(m, monthlyChange(preview, now));
    final loans = [
      for (final d in r.debts)
        if (d.kind == DebtKind.owe && (!d.settled || d.id == a.debtId)) d,
    ];
    // Satu kendaraan hanya untuk satu barang, supaya tidak dihitung ganda.
    final taken = {
      for (final x in r.assets)
        if (x.id != a.id && x.endedAt == null) x.vehicleId,
    };
    final vehicles = [
      for (final v in r.vehicles)
        if (!taken.contains(v.id) || v.id == a.vehicleId) v,
    ];
    final wheels = k.key == 'motor' || k.key == 'car' || a.vehicleId != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(isNew ? 'Aset baru' : 'Ubah aset'),
        panelBody([
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final x in allKinds ? assetKinds : assetKinds.take(8))
                ChoiceChip(
                  avatar: ArtIcon(
                    x.icon,
                    size: 16,
                    color: x == k ? context.c.brand : context.c.mute,
                  ),
                  label: Text(x.label),
                  selected: x == k,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _useKind(x.key)),
                ),
              if (!allKinds)
                ActionChip(
                  avatar: const Icon(PhB.caretDown, size: 14),
                  label: const Text('Jenis lain'),
                  onPressed: () => setState(() => allKinds = true),
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: name,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Nama barang',
              hintText: 'Contoh: ${k.hint}',
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          _money(cost, 'Harga beli', (_) => _fillResidual()),
          const SizedBox(height: 8),
          _pastDate(
            context,
            'Dibeli',
            a.boughtAt,
            (d) => setState(() => a.boughtAt = d),
            // Barang yang sudah dijual tidak bisa dibeli setelahnya.
            last: a.endedAt == null ? null : dayOf(a.endedAt!),
          ),
          const SizedBox(height: 16),
          Text(
            'Nilainya dari waktu ke waktu',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Segmented<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Menyusut')),
              ButtonSegment(value: 1, label: Text('Tetap')),
              ButtonSegment(value: 2, label: Text('Naik')),
            ],
            selected: {
              a.trend.falls ? 0 : (a.trend == AssetTrend.flat ? 1 : 2),
            },
            onSelectionChanged: (s) => setState(
              () => a.trend = const [
                AssetTrend.straight,
                AssetTrend.flat,
                AssetTrend.rising,
              ][s.first],
            ),
          ),
          if (a.trend.falls) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 2,
                  child: _decimal(years, 'Umur pakai', 'tahun'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: _money(
                    residual,
                    'Nilai sisa',
                    (_) => ownResidual = true,
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: a.trend == AssetTrend.declining,
              onChanged: (v) => setState(
                () => a.trend = v ? AssetTrend.declining : AssetTrend.straight,
              ),
              title: const Text('Turun lebih cepat di awal'),
              subtitle: const Text('Mirip harga bekas HP dan kendaraan'),
            ),
          ] else if (a.trend == AssetTrend.rising) ...[
            const SizedBox(height: 12),
            _decimal(growth, 'Kenaikan per tahun', '%'),
          ],
          const SizedBox(height: 12),
          if (isNew) ...[
            _money(
              today,
              'Harga pasarannya sekarang (opsional)',
              null,
              helper: 'Bila tahu harga bekasnya, hitungan dimulai dari sini',
            ),
            const SizedBox(height: 12),
          ],
          if (a.cost > 0) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.c.brandSoft,
                borderRadius: context.look.small,
              ),
              child: Text(
                'Perkiraan nilai sekarang ${m.tight(value)}${change == null ? '' : ', $change'}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (loans.isNotEmpty) ...[
            _pick('Masih dicicil?', a.debtId, 'Tidak, milik sendiri', [
              for (final d in loans)
                (d.id, '${d.person}, sisa ${m.tight(d.remaining)}'),
            ], (v) => a.debtId = v),
            const SizedBox(height: 12),
          ],
          if (wheels && vehicles.isNotEmpty) ...[
            _pick(
              'Kendaraan di Rencana',
              a.vehicleId,
              'Tidak dihubungkan',
              [for (final v in vehicles) (v.id, v.name)],
              (v) {
                a.vehicleId = v;
                a.debtId ??= r.vehicle(v)?.debtId;
                if (name.text.trim().isEmpty) {
                  name.text = r.vehicle(v)?.name ?? '';
                }
              },
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: note,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: 'Keterangan (opsional)',
              hintText: 'Nomor seri atau tempat simpan',
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          dateChip(
            context,
            'Garansi sampai',
            a.warranty,
            (d) => setState(() => a.warranty = d),
            clear: 'Tanpa garansi',
          ),
          if (isNew) ...[
            const SizedBox(height: 12),
            Text(
              'Saldo dompet tidak berubah. Kalau baru dibeli, catat juga pengeluarannya seperti biasa.',
              style: TextStyle(color: context.c.mute, fontSize: 13),
            ),
          ],
          saveRow(context, onSave: _save, onDelete: isNew ? null : _delete),
        ]),
      ],
    );
  }

  Widget _money(
    TextEditingController c,
    String label,
    ValueChanged<String>? on, {
    String? helper,
  }) => TextField(
    controller: c,
    keyboardType: TextInputType.number,
    inputFormatters: [ThousandsFormatter()],
    style: const TextStyle(
      fontWeight: FontWeight.w600,
      fontFeatures: moneyFeatures,
    ),
    decoration: InputDecoration(
      labelText: label,
      helperText: helper,
      helperMaxLines: 3,
      prefixText: '${context.repo.settings.currencySymbol} ',
    ),
    onChanged: (v) => setState(() => on?.call(v)),
  );

  Widget _decimal(TextEditingController c, String label, String suffix) =>
      TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          DecimalFormatter(),
          LengthLimitingTextInputFormatter(6),
        ],
        decoration: InputDecoration(labelText: label, suffixText: suffix),
        onChanged: (_) => setState(() {}),
      );

  Widget _pick(
    String label,
    String? value,
    String none,
    List<(String, String)> items,
    ValueChanged<String?> on,
  ) => DropdownButtonFormField<String?>(
    // Pilihan lain bisa mengisi yang ini (kendaraan membawa cicilannya).
    key: ValueKey('$label:$value'),
    isExpanded: true,
    icon: const Icon(PhB.caretDown, size: 16),
    initialValue: items.any((x) => x.$1 == value) ? value : null,
    decoration: InputDecoration(labelText: label),
    items: [
      DropdownMenuItem(value: null, child: Text(none)),
      for (final (id, text) in items)
        DropdownMenuItem(
          value: id,
          child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
    ],
    onChanged: (v) => setState(() => on(v)),
  );
}

// ================================================================ rincian

class AssetDetail extends StatelessWidget {
  const AssetDetail({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final a = r.asset(id);
    if (a == null || a.deleted) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Aset ini sudah dihapus.'),
      );
    }
    final m = moneyOf(context);
    final now = DateTime.now();
    final k = assetKindOf(a.kind);
    final owned = a.endedAt == null;
    final value = owned ? assetValue(a, now) : valueWhenEnded(a);
    final diff = value - a.cost;
    final d = r.debt(a.debtId);
    final debt = d == null || d.deleted || d.settled ? null : d;
    final v = r.vehicle(a.vehicleId);
    final last = lastAppraisal(a, now);
    final gain = saleGain(a);
    final hist = [
      for (final x in assetHistory(a, now))
        if (x.$2 > 0) x,
    ];
    final change = owned ? changeText(m, monthlyChange(a, now)) : null;
    final rows = <(String, String, Color?)>[
      ('Harga beli', m(a.cost), null),
      ('Dibeli', fdate(a.boughtAt), null),
      if (diff != 0)
        (
          diff < 0 ? 'Sudah menyusut' : 'Sudah naik',
          '${m.tight(diff.abs())} (${fmtPercent(diff.abs() / a.cost)})',
          null,
        ),
      if (a.trend.falls) ...[
        ('Umur pakai', '${fmtUnits(a.lifeMonths / 12, digits: 1)} tahun', null),
        ('Nilai sisa', m(a.residual), null),
      ],
      if (a.trend == AssetTrend.rising)
        ('Kenaikan per tahun', '${fmtUnits(a.growth, digits: 2)}%', null),
      if (last != null)
        (
          'Dinilai sendiri',
          '${m.tight(last.price.round())}\n${fdate(last.at)}',
          null,
        ),
      if (debt != null && owned) ...[
        ('Sisa cicilan', m(debt.remaining), context.c.spend),
        (
          'Bagian milikmu',
          m(value - debt.remaining),
          gainColor(context, value - debt.remaining),
        ),
      ],
      if (!owned)
        (a.soldFor == null ? 'Dilepas' : 'Dijual', fdate(a.endedAt!), null),
      if (a.soldFor != null) ('Harga jual', m(a.soldFor!), null),
      if (gain != null && gain != 0)
        (
          gain > 0 ? 'Di atas perkiraan' : 'Di bawah perkiraan',
          m(gain.abs()),
          gainColor(context, gain),
        ),
      if (owned && a.warranty != null)
        (
          a.warranty!.isBefore(dayOf(now)) ? 'Garansi habis' : 'Garansi sampai',
          fdate(a.warranty!),
          null,
        ),
      if (a.note.isNotEmpty) ('Keterangan', a.note, null),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          a.name,
          subtitle: k.label,
          trailing: IconButton(
            tooltip: 'Ubah aset',
            icon: const Icon(PhR.pencilSimple),
            onPressed: () {
              final nav = Navigator.of(context)..pop();
              openAssetEditor(nav.context, existing: a);
            },
          ),
        ),
        panelBody([
          Text(
            owned ? 'Perkiraan nilai sekarang' : 'Nilai saat dilepas',
            style: TextStyle(color: context.c.mute),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              m(value),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                fontFeatures: moneyFeatures,
              ),
            ),
          ),
          if (change != null)
            Text(
              '${change[0].toUpperCase()}${change.substring(1)}',
              style: TextStyle(color: context.c.mute, fontSize: 13),
            ),
          const SizedBox(height: 16),
          if (owned)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: () =>
                      showPanel(context, (_) => AppraiseSheet(a.id)),
                  child: const Text('Perbarui nilai'),
                ),
                OutlinedButton(
                  onPressed: () => showPanel(context, (_) => ReleaseSheet(a)),
                  child: const Text('Jual atau lepas'),
                ),
              ],
            )
          else
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: () => once(a.id, () async {
                  final sold = r.txn(a.saleTxnId ?? '')?.deleted == false;
                  await keepAsset(r, r.live(a));
                  if (context.mounted) {
                    toast(
                      context,
                      sold
                          ? '${a.name} kembali dimiliki, uang jualnya dihapus'
                          : '${a.name} kembali dimiliki',
                    );
                  }
                }),
                child: const Text('Batalkan, masih dimiliki'),
              ),
            ),
          const SizedBox(height: 16),
          for (final (label, text, color) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(label, style: TextStyle(color: context.c.mute)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: Text(
                      text,
                      textAlign: TextAlign.right,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: color,
                        fontFeatures: moneyFeatures,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (v != null && !v.deleted)
            LinkButton(
              'Pajak dan servis ${v.name}',
              icon: PhB.caretRight,
              onPressed: () => openVehicle(context, v),
            ),
          if (debt != null && owned)
            LinkButton(
              'Bayar cicilan ${debt.person}',
              icon: PhB.caretRight,
              onPressed: () => openDebtPay(context, debt),
            ),
          LinkButton(
            'Data untuk SPT',
            icon: PhB.caretRight,
            onPressed: () => openTaxItem(context, a),
          ),
          if (hist.length > 1) ...[
            const SizedBox(height: 16),
            const SectionTitle('Nilai tiap bulan'),
            const SizedBox(height: 12),
            LineChart(
              values: [for (final x in hist) x.$2],
              labels: [for (final x in hist) bulan[x.$1.month - 1]],
              color: toneOf(k.color, dark: context.c.dark),
              height: 140,
              zeroBased: false,
              format: m.short,
            ),
          ],
        ]),
      ],
    );
  }
}

// ================================================================ penilaian

/// Mengisi nilai barang pada satu tanggal, beserta riwayatnya.
class AppraiseSheet extends StatefulWidget {
  const AppraiseSheet(this.id, {super.key});
  final String id;
  @override
  State<AppraiseSheet> createState() => _AppraiseSheetState();
}

class _AppraiseSheetState extends State<AppraiseSheet> {
  DateTime at = dayOf(DateTime.now());
  final value = TextEditingController();

  @override
  void dispose() {
    value.dispose();
    super.dispose();
  }

  Future<void> _save(OwnedAsset a) async {
    final v = parseAmount(value.text);
    if (v <= 0) return toast(context, 'Isi nilainya');
    final r = context.repo;
    final x = r.live(a);
    appraise(x, at, v);
    await r.upsert(x);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final a = r.asset(widget.id)!;
    final today = dayOf(DateTime.now());
    final close = DateTime(today.year - 1, 12, 31);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader('Nilai ${a.name}'),
        panelBody([
          moneyField(context, value, 'Nilainya', autofocus: true),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _pastDate(
                context,
                'Per tanggal',
                at,
                (d) => setState(() => at = d),
                first: dayOf(a.boughtAt),
              ),
              if (at != close && !close.isBefore(dayOf(a.boughtAt)))
                ActionChip(
                  label: Text(fdate(close)),
                  onPressed: () => setState(() => at = close),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'SPT memakai nilai per 31 Desember. Cek harga bekasnya, NJKB di STNK, atau NJOP di SPPT PBB.',
            style: TextStyle(color: context.c.mute, fontSize: 13),
          ),
          saveRow(context, onSave: () => _save(a)),
          if (a.appraisals.isNotEmpty) ...[
            const SizedBox(height: 24),
            const SectionTitle('Pernah dinilai'),
            for (final p in a.appraisals.reversed)
              Row(
                children: [
                  Expanded(child: Text(fdate(p.at))),
                  const SizedBox(width: 12),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        m(p.price.round()),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontFeatures: moneyFeatures,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Hapus nilai ${fdate(p.at)}',
                    icon: const Icon(PhR.trash, size: 18),
                    onPressed: () => once(p.at, () async {
                      final x = r.live(a);
                      x.appraisals = [
                        for (final q in x.appraisals)
                          if (dayOf(q.at) != dayOf(p.at)) q,
                      ];
                      await r.upsert(x);
                    }),
                  ),
                ],
              ),
          ],
        ]),
      ],
    );
  }
}

// ================================================================ jual / lepas

class ReleaseSheet extends StatefulWidget {
  const ReleaseSheet(this.asset, {super.key});
  final OwnedAsset asset;
  @override
  State<ReleaseSheet> createState() => _ReleaseSheetState();
}

class _ReleaseSheetState extends State<ReleaseSheet> {
  bool sold = true;
  DateTime at = dayOf(DateTime.now());
  final price = TextEditingController();
  String? account;
  bool ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ready) return;
    ready = true;
    account = context.repo.accounts
        .where((a) => a.type == AccountType.asset)
        .firstOrNull
        ?.id;
  }

  @override
  void dispose() {
    price.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final v = parseAmount(price.text);
    if (sold && v <= 0) return toast(context, 'Isi harga jualnya');
    final r = context.repo;
    await releaseAsset(
      r,
      r.live(widget.asset),
      at: at,
      price: sold ? v : null,
      accountId: sold ? account : null,
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.asset;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader('Lepas ${a.name}'),
        panelBody([
          Segmented<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('Dijual')),
              ButtonSegment(value: false, label: Text('Rusak / hilang')),
            ],
            selected: {sold},
            onSelectionChanged: (s) => setState(() => sold = s.first),
          ),
          const SizedBox(height: 12),
          _pastDate(
            context,
            'Tanggal',
            at,
            (d) => setState(() => at = d),
            first: dayOf(a.boughtAt),
          ),
          const SizedBox(height: 12),
          if (sold) ...[
            moneyField(context, price, 'Harga jual', autofocus: true),
            const SizedBox(height: 12),
            DropdownButtonFormField<String?>(
              isExpanded: true,
              icon: const Icon(PhB.caretDown, size: 16),
              initialValue: account,
              decoration: const InputDecoration(
                labelText: 'Uangnya masuk ke',
                helperText: 'Dicatat sebagai pemasukan Jual barang bekas',
              ),
              items: [
                const DropdownMenuItem(
                  value: null,
                  child: Text('Jangan catat uangnya'),
                ),
                for (final x in context.repo.accounts)
                  DropdownMenuItem(value: x.id, child: Text(x.name)),
              ],
              onChanged: (v) => account = v,
            ),
          ] else
            Text(
              'Nilainya tidak lagi dihitung sebagai kekayaan. Riwayatnya tetap ada.',
              style: TextStyle(color: context.c.mute),
            ),
          saveRow(context, onSave: _save),
        ]),
      ],
    );
  }
}
