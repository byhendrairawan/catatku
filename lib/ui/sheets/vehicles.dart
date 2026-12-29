import 'package:material_ui/material_ui.dart';

import '../../domain/calc.dart' show daysBetween;
import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/arisan.dart';
import '../../domain/credit_card.dart' show cardBills;
import '../../domain/asset.dart';
import '../../domain/salary.dart';
import '../../domain/vehicle.dart';
import '../widgets/common.dart';
import '../widgets/txn_list.dart';
import 'arisan_sheet.dart';
import 'asset_sheets.dart';
import 'bill_pay.dart';
import 'form_parts.dart';
import 'input_parts.dart';
import 'debt_sheets.dart';
import 'salary_pay_sheet.dart';
import 'txn_editor.dart' show openTxnEditor;

String vehicleIcon(Vehicle v) => v.kind == VehicleKind.motor ? 'motor' : 'car';

String alertText(VehicleAlert a) {
  if (a.kind == 'service' &&
      a.kmLeft != null &&
      (a.days == null || a.kmLeft! <= 300)) {
    return a.kmLeft! <= 0
        ? 'Servis lewat ${fmtKm(-a.kmLeft!)}'
        : 'Servis ${fmtKm(a.kmLeft!)} lagi';
  }
  final d = a.days!;
  final what = switch (a.kind) {
    'tax' => 'Pajak',
    'plate' => 'STNK 5 th',
    _ => 'Servis',
  };
  if (d < 0) return '$what telat ${-d} hari';
  if (d == 0) return '$what hari ini';
  if (d <= 60) return '$what $d hari lagi';
  final at = DateTime.now().add(Duration(days: d));
  return '$what ${bulan[at.month - 1]} ${at.year}';
}

String fmtKm(int km) {
  final s = '$km';
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '$b km';
}

Color alertColor(BuildContext c, VehicleAlert a) => a.overdue
    ? c.c.expense
    : a.soon
    ? c.c.gold
    : c.c.mute;

// ================================================================ daftar (tab Rencana)
class VehicleList extends StatelessWidget {
  const VehicleList({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final now = DateTime.now();
    if (r.vehicles.isEmpty) {
      return const EmptyLine(
        icon: 'motor',
        text: 'Tambahkan motor atau mobil supaya pajak dan servis tidak lupa',
      );
    }
    return Column(
      children: [
        for (final v in r.vehicles)
          Builder(
            builder: (context) {
              final alerts = vehicleAlerts(v, now);
              final sum = vehicleSummary(v, r.allTxns, now);
              final debt = r.debt(v.debtId);
              return InkWell(
                borderRadius: context.look.small,
                onTap: () => openVehicle(context, v),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconTile(icon: vehicleIcon(v), color: v.color, size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              v.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              [
                                if (v.plate.isNotEmpty) v.plate,
                                if (v.odometer > 0) fmtKm(v.odometer),
                                if (debt != null && debt.isInstallment)
                                  debt.settled
                                      ? 'Lunas'
                                      : 'Kredit ${debt.paidCount}/${debt.tenor}',
                              ].join(' · '),
                              style: TextStyle(
                                color: context.c.mute,
                                fontSize: 13,
                              ),
                            ),
                            if (alerts.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  for (final a in alerts)
                                    Pill(
                                      alertText(a),
                                      color: alertColor(context, a),
                                    ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            m(sum.perMonth),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontFeatures: moneyFeatures,
                            ),
                          ),
                          Text(
                            'per bulan',
                            style: TextStyle(
                              color: context.c.mute,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

// ================================================================ detail
Future<void> openVehicle(BuildContext c, Vehicle v) =>
    showPanel(c, (_) => VehicleDetail(id: v.id));

class VehicleDetail extends StatelessWidget {
  const VehicleDetail({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final v = r.vehicle(id);
    if (v == null || v.deleted) return const SizedBox(height: 80);
    final m = moneyOf(context);
    final now = DateTime.now();
    final alerts = vehicleAlerts(v, now);
    final sum = vehicleSummary(v, r.allTxns, now);
    final debt = r.debt(v.debtId);
    final list =
        r.allTxns.where((t) => !t.deleted && t.vehicleId == v.id).toList()
          ..sort((a, b) => b.occurredAt.compareTo(a.occurredAt));
    final cats = sum.byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          v.name,
          subtitle: [
            v.kind == VehicleKind.motor ? 'Motor' : 'Mobil',
            if (v.plate.isNotEmpty) v.plate,
            if (v.odometer > 0) fmtKm(v.odometer),
          ].join(' · '),
          trailing: IconButton(
            tooltip: 'Ubah',
            icon: const Icon(PhR.pencilSimple),
            onPressed: () =>
                showPanel(context, (_) => VehicleEditor(existing: v)),
          ),
        ),
        panelBody([
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: () => openVehicleCost(context, v),
                  icon: const Icon(PhB.plus),
                  label: const Text('Catat biaya'),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final km = await askKm(context, v.odometer);
                  if (km == null || km <= 0) return;
                  await r.upsert(r.live<Vehicle>(v)..odometer = km);
                },
                icon: const Icon(PhR.gauge),
                label: const Text('Update km'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (final a in alerts)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                children: [
                  Icon(
                    a.overdue ? PhF.warningCircle : PhR.bell,
                    size: 18,
                    color: alertColor(context, a),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      spacing: 12,
                      children: [
                        Text(a.label),
                        Text(
                          alertText(a),
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: alertColor(context, a),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (alerts.isEmpty)
            Text(
              'Isi tanggal pajak dan servis terakhir supaya diingatkan.',
              style: TextStyle(color: context.c.mute, fontSize: 13),
            ),
          if (debt != null && debt.isInstallment) ...[
            const SizedBox(height: 10),
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          debt.settled
                              ? 'Kredit lunas'
                              : 'Cicilan ${debt.paidCount} dari ${debt.tenor}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        'Sisa ${m.tight(debt.remaining)}',
                        style: TextStyle(color: context.c.mute),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ProgressBar(
                    value: debt.paidCount / debt.tenor,
                    color: context.c.income,
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 8),
          Builder(
            builder: (context) {
              final own = r.assets
                  .where((a) => a.vehicleId == v.id && a.endedAt == null)
                  .firstOrNull;
              return LinkRow(
                child: LinkButton(
                  own == null
                      ? 'Catat nilai dan penyusutannya'
                      : 'Nilai sekarang ${m.tight(assetValue(own, now))}',
                  icon: own == null ? PhB.plus : PhB.caretRight,
                  onPressed: () => own == null
                      ? openAssetEditor(context, draft: assetFromVehicle(v))
                      : openAsset(context, own),
                ),
              );
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _Box('Total biaya', m(sum.total))),
              const SizedBox(width: 8),
              Expanded(child: _Box('Rata-rata/bulan', m(sum.perMonth))),
            ],
          ),
          const SizedBox(height: 10),
          for (final e in cats)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Glyph(
                    r.category(e.key)?.icon ?? 'dots',
                    size: 18,
                    color: context.c.mute,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(r.category(e.key)?.name ?? '-')),
                  Text(
                    m(e.value),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontFeatures: moneyFeatures,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          Text(
            'Riwayat',
            style: TextStyle(fontWeight: FontWeight.w700, color: context.c.ink),
          ),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Belum ada biaya tercatat.',
                style: TextStyle(color: context.c.mute),
              ),
            ),
          for (final t in list.take(60)) TxnTile(t, showDate: true),
        ]),
      ],
    );
  }
}

class _Box extends StatelessWidget {
  const _Box(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: context.c.soft,
      borderRadius: context.look.small,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: context.c.mute, fontSize: 13)),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontFeatures: moneyFeatures,
          ),
        ),
      ],
    ),
  );
}

Future<int?> askKm(BuildContext context, int current) {
  final c = TextEditingController(text: current > 0 ? '$current' : '');
  return showPanel<int>(
    context,
    maxWidth: 420,
    (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Angka odometer'),
        panelBody([
          TextField(
            controller: c,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(suffixText: 'km'),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, parseAmount(c.text)),
            child: const Text('Simpan'),
          ),
        ]),
      ],
    ),
  );
}

// ================================================================ catat biaya
Future<void> openVehicleCost(BuildContext c, Vehicle v) =>
    showPanel(c, (_) => VehicleCostSheet(vehicle: v));

class VehicleCostSheet extends StatefulWidget {
  const VehicleCostSheet({super.key, required this.vehicle});
  final Vehicle vehicle;
  @override
  State<VehicleCostSheet> createState() => _VehicleCostSheetState();
}

class _VehicleCostSheetState extends State<VehicleCostSheet> {
  VehicleCost kind = VehicleCost.fuel;
  final amount = TextEditingController();
  late final km = TextEditingController(
    text: widget.vehicle.odometer > 0 ? '${widget.vehicle.odometer}' : '',
  );
  final memo = TextEditingController();
  DateTime at = DateTime.now();
  late String? accountId = context.repo.mainAccount?.id;

  Future<void> save() => once(this, _save);

  Future<void> _save() async {
    final r = context.repo;
    final v = Vehicle.fromJson(r.live(widget.vehicle).toJson());
    final a = parseAmount(amount.text);
    if (a <= 0) return toast(context, 'Isi jumlah');
    final k = parseAmount(km.text);
    final info = vehicleCostInfo[kind]!;
    final cat =
        r.byPath(TxKind.expense, info.$3) ?? r.fallbackCategory(TxKind.expense);
    final t =
        Txn(
            id: newId(),
            bookId: r.defaultBookId,
            kind: TxKind.expense,
            amount: a,
            categoryId: cat?.id,
            accountId: accountId,
            occurredAt: at,
            memo: memo.text.trim().isEmpty
                ? '${info.$1} ${v.name}'
                : memo.text.trim(),
          )
          ..vehicleId = v.id
          ..km = k > 0 ? k : null;
    applyVehicleCost(v, kind, at, k > 0 ? k : null);
    final nav = Navigator.of(context);
    await r.upsertAll([t, v]);
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final acc = r.account(accountId);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader('Biaya ${widget.vehicle.name}'),
        panelBody([
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in VehicleCost.values)
                ChoiceChip(
                  avatar: Glyph(
                    vehicleCostInfo[c]!.$2,
                    size: 15,
                    color: kind == c ? context.c.onBrand : context.c.mute,
                  ),
                  label: Text(vehicleCostInfo[c]!.$1),
                  selected: kind == c,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => kind = c),
                ),
            ],
          ),
          const SizedBox(height: 12),
          moneyField(context, amount, 'Jumlah', autofocus: true),
          const SizedBox(height: 10),
          TextField(
            controller: km,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Odometer (opsional)',
              suffixText: 'km',
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ActionChip(
                avatar: const Icon(PhR.calendarBlank, size: 18),
                label: Text(fdate(at)),
                onPressed: () async {
                  final p = await showDatePicker(
                    context: context,
                    initialDate: at,
                    firstDate: DateTime(2000),
                    lastDate: DateTime(2100),
                  );
                  if (p != null) setState(() => at = p);
                },
              ),
              PopupMenuButton<String>(
                onSelected: (v) => setState(() => accountId = v),
                itemBuilder: (_) => [
                  for (final a in r.accounts)
                    PopupMenuItem(value: a.id, child: Text(a.name)),
                ],
                child: Chip(
                  avatar: Glyph(acc?.icon ?? 'wallet', size: 16),
                  label: Text(acc?.name ?? 'Pilih dompet'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          TextField(
            controller: memo,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Catatan (opsional)',
              hintText: 'Contoh: ganti oli + kampas rem',
              counterText: '',
            ),
          ),
          if (kind == VehicleCost.service ||
              kind == VehicleCost.tax ||
              kind == VehicleCost.plate)
            Text(switch (kind) {
              VehicleCost.service =>
                'Jadwal servis berikutnya dihitung dari tanggal dan km ini.',
              VehicleCost.tax => 'Tanggal pajak berikutnya maju 1 tahun.',
              _ => 'Tanggal STNK maju 5 tahun dan pajak tahunan maju 1 tahun.',
            }, style: TextStyle(color: context.c.mute, fontSize: 13)),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: save,
            icon: const Icon(PhB.check),
            label: const Text('Simpan'),
          ),
        ]),
      ],
    );
  }
}

// ================================================================ editor
class VehicleEditor extends StatefulWidget {
  const VehicleEditor({super.key, this.existing});
  final Vehicle? existing;
  @override
  State<VehicleEditor> createState() => _VehicleEditorState();
}

class _VehicleEditorState extends State<VehicleEditor> {
  late final Vehicle v = widget.existing != null
      ? Vehicle.fromJson(widget.existing!.toJson())
      : Vehicle(id: newId(), name: '', sort: context.repo.vehicles.length);

  /// Isi saat lembar dibuka, untuk tahu apa saja yang diubah di sini.
  late final Json? opened = widget.existing?.toJson();
  late final name = TextEditingController(text: v.name);
  late final plate = TextEditingController(text: v.plate);
  late final odo = TextEditingController(
    text: v.odometer > 0 ? '${v.odometer}' : '',
  );
  late final sKm = TextEditingController(text: '${v.serviceKm}');
  late final sMonths = TextEditingController(text: '${v.serviceMonths}');
  late final lastKm = TextEditingController(
    text: v.lastServiceKm == null ? '' : '${v.lastServiceKm}',
  );

  @override
  void initState() {
    super.initState();
    opened;
  }

  @override
  void dispose() {
    for (final t in [name, plate, odo, sKm, sMonths, lastKm]) {
      t.dispose();
    }
    super.dispose();
  }

  void setKind(VehicleKind k) => setState(() {
    v.kind = k;
    sKm.text = k == VehicleKind.motor ? '2000' : '5000';
    sMonths.text = k == VehicleKind.motor ? '2' : '6';
  });

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final isNew = widget.existing == null;
    final loans = r.debts.where((d) => d.kind == DebtKind.owe).toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(isNew ? 'Kendaraan baru' : 'Ubah kendaraan'),
        panelBody([
          Segmented<VehicleKind>(
            segments: const [
              ButtonSegment(
                value: VehicleKind.motor,
                icon: Icon(PhB.motorcycle),
                label: Text('Motor'),
              ),
              ButtonSegment(
                value: VehicleKind.car,
                icon: Icon(PhB.car),
                label: Text('Mobil'),
              ),
            ],
            selected: {v.kind},
            onSelectionChanged: (s) => setKind(s.first),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: name,
            maxLength: 30,
            decoration: const InputDecoration(
              labelText: 'Nama',
              hintText: 'Contoh: Vario 125',
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: plate,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Plat nomor',
                    hintText: 'DD 1234 XY',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: odo,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Odometer',
                    suffixText: 'km',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Pajak & STNK',
            style: TextStyle(fontWeight: FontWeight.w700, color: context.c.ink),
          ),
          const SizedBox(height: 6),
          dateChip(
            context,
            'Pajak tahunan',
            v.taxDue,
            (d) => setState(() => v.taxDue = d),
          ),
          const SizedBox(height: 6),
          dateChip(
            context,
            'STNK 5 tahunan',
            v.plateDue,
            (d) => setState(() => v.plateDue = d),
          ),
          const SizedBox(height: 14),
          Text(
            'Servis berkala',
            style: TextStyle(fontWeight: FontWeight.w700, color: context.c.ink),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: sKm,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Setiap',
                    suffixText: 'km',
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: sMonths,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'atau setiap',
                    suffixText: 'bulan',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: dateChip(
                  context,
                  'Servis terakhir',
                  v.lastServiceAt,
                  (d) => setState(() => v.lastServiceAt = d),
                ),
              ),
              SizedBox(
                width: 130,
                child: TextField(
                  controller: lastKm,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'di km',
                    suffixText: 'km',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String?>(
            isExpanded: true,
            icon: const Icon(PhB.caretDown, size: 16),
            initialValue: loans.any((d) => d.id == v.debtId) ? v.debtId : null,
            decoration: const InputDecoration(
              labelText: 'Status',
              helperText: 'Masih kredit? Buat dulu cicilannya di Utang & piutang, lalu pilih di sini.',
              helperMaxLines: 2,
            ),
            items: [
              const DropdownMenuItem(
                value: null,
                child: Text('Milik sendiri / lunas'),
              ),
              for (final d in loans)
                DropdownMenuItem(
                  value: d.id,
                  child: Text(
                    d.isInstallment
                        ? 'Kredit: ${d.person} (${d.paidCount}/${d.tenor})'
                        : 'Utang: ${d.person}',
                  ),
                ),
            ],
            onChanged: (x) => setState(() => v.debtId = x),
          ),
          saveRow(
            context,
            onSave: () async {
              v
                ..name = name.text.trim()
                ..plate = plate.text.trim().toUpperCase()
                ..odometer = parseAmount(odo.text)
                ..serviceKm = parseAmount(sKm.text).clamp(100, 100000)
                ..serviceMonths = parseAmount(sMonths.text).clamp(1, 60)
                ..lastServiceKm = lastKm.text.trim().isEmpty
                    ? null
                    : parseAmount(lastKm.text);
              if (v.name.isEmpty) return toast(context, 'Isi nama kendaraan');
              final base = opened;
              await r.upsert(
                base == null
                    ? v
                    : Vehicle.fromJson(
                        mergeEdits(
                          base,
                          v.toJson(),
                          r.live(widget.existing!).toJson(),
                        ),
                      ),
              );
              if (context.mounted) Navigator.pop(context);
            },
            onDelete: isNew
                ? null
                : () async {
                    final nav = Navigator.of(context);
                    await r.remove(widget.existing!);
                    nav.pop();
                  },
          ),
        ]),
      ],
    );
  }
}

/// Kendaraan sebagai pilihan untuk transaksi (dipakai di editor transaksi).
List<(String, String, String, int)> vehicleOptions(Repository r) => [
  for (final v in r.vehicles) (v.id, v.name, vehicleIcon(v), v.color),
];

/// Satu hal yang perlu diurus: pajak, servis, cicilan, utang, tagihan kartu,
/// atau arisan.
class UrgentItem {
  const UrgentItem({
    required this.icon,
    required this.color,
    required this.title,
    required this.status,
    required this.tone,
    required this.open,
    this.amount,
    this.pay,
  });
  final String icon, title, status;
  final int color;

  /// Nominal yang sudah diformat, bila ada.
  final String? amount;

  /// Merah bila sudah lewat, emas bila sudah dekat.
  final Color tone;
  final VoidCallback open;

  /// Tombol Bayar, bila bisa dibayar dari sini.
  final VoidCallback? pay;
}

/// Semua yang perlu diurus dalam waktu dekat; yang sudah lewat didahulukan.
List<UrgentItem> urgentItems(BuildContext context) {
  final r = context.repo;
  final m = moneyOf(context);
  final now = DateTime.now();
  final today = dayOf(now);
  int daysTo(DateTime d) => daysBetween(today, d);
  final rows = <UrgentItem>[];
  for (final v in r.settings.simple ? const <Vehicle>[] : r.vehicles) {
    for (final a in vehicleAlerts(v, now).where((a) => a.soon)) {
      rows.add(
        UrgentItem(
          icon: vehicleIcon(v),
          color: v.color,
          title: '${a.label} ${v.name}',
          status: alertText(a),
          tone: alertColor(context, a),
          open: () => openVehicle(context, v),
        ),
      );
    }
  }
  // Yang jumlahnya ditanya dulu tidak tercatat sendiri, jadi perlu ditagih.
  for (final x in r.recurring) {
    if (!x.ask || !x.active || daysTo(x.nextDate) > 0) continue;
    void fill() => openBillPay(context, x);
    rows.add(
      UrgentItem(
        icon: r.category(x.categoryId)?.icon ?? 'receipt',
        color: r.category(x.categoryId)?.color ?? 0xFF1C7ED6,
        title: x.memo.isNotEmpty
            ? x.memo
            : r.category(x.categoryId)?.name ?? 'Tagihan',
        amount: 'sekitar ${m.tight(x.amount)}',
        status: dueLabel(x.nextDate),
        tone: daysTo(x.nextDate) < 0 && x.kind == TxKind.expense
            ? context.c.expense
            : context.c.gold,
        open: fill,
        pay: fill,
      ),
    );
  }
  for (final d in r.debts) {
    final due = nextInstallmentDue(d);
    if (due == null || daysTo(due) > 7) continue;
    rows.add(
      UrgentItem(
        icon: 'credit',
        color: 0xFF7048E8,
        title: 'Cicilan ${d.person} ke-${d.paidCount + 1}',
        amount: m(nextInstallmentPay(d)),
        status: dueLabel(due),
        tone: due.isBefore(today) ? context.c.expense : context.c.gold,
        open: () => showPanel(context, (_) => DebtEditor(existing: d)),
        pay: d.kind == DebtKind.owe ? () => openDebtPay(context, d) : null,
      ),
    );
  }
  for (final d in r.debts) {
    if (d.settled || d.isInstallment || d.due == null) continue;
    if (daysTo(d.due!) > 7) continue;
    rows.add(
      UrgentItem(
        icon: 'handcoins',
        color: 0xFFE8590C,
        title: d.kind == DebtKind.owe
            ? 'Bayar utang ke ${d.person}'
            : '${d.person} janji melunasi',
        amount: m(d.remaining),
        status: dueLabel(d.due!),
        tone: d.due!.isBefore(today) ? context.c.expense : context.c.gold,
        open: () => showPanel(context, (_) => DebtEditor(existing: d)),
        pay: d.kind == DebtKind.owe ? () => openDebtPay(context, d) : null,
      ),
    );
  }
  // Menghitungnya melewati semua catatan, jadi disimpan sampai data berubah.
  for (final b in r.memo(
    'cardBills:${ymd(today)}',
    () => cardBills(r.accounts, r.allTxns, now),
  )) {
    if (daysTo(b.due) > 7) continue;
    void pay() => openTxnEditor(
      context,
      kind: TxKind.transfer,
      toAccountId: b.account.id,
      amount: b.amount,
    );
    rows.add(
      UrgentItem(
        icon: 'credit',
        color: 0xFFD6336C,
        title: 'Tagihan ${b.account.name}',
        amount: m(b.amount),
        status: dueLabel(b.due),
        tone: b.due.isBefore(today) ? context.c.expense : context.c.gold,
        open: pay,
        pay: pay,
      ),
    );
  }
  for (final a in arisanUnpaid(
    r,
    now,
    DateTime(today.year, today.month, today.day + 3),
  )) {
    rows.add(
      UrgentItem(
        icon: 'arisan',
        color: 0xFFAE3EC9,
        title: 'Arisan ${a.arisan.name} putaran ${a.round + 1}',
        amount: m(a.arisan.amount),
        status: dueLabel(a.date),
        tone: context.c.gold,
        open: () => openArisans(context),
      ),
    );
  }
  for (final d in salaryDue(
    r,
    DateTime(today.year, today.month, today.day + 7),
  )) {
    rows.add(
      UrgentItem(
        icon: 'brief',
        color: 0xFF0CA678,
        title: '${d.salary.name}, cicilan ke-${d.step.n}',
        amount: m(d.step.left),
        status: dueLabel(d.date),
        // Uang masuk, bukan tagihan: terlambat pun bukan salah pengguna.
        tone: context.c.gold,
        open: () => openSalary(context, d.salary.id),
      ),
    );
  }
  final late = context.c.expense;
  return [
    ...rows.where((x) => x.tone == late),
    ...rows.where((x) => x.tone != late),
  ];
}

/// Daftar lengkap yang perlu diurus, dibuka dari kotak di Beranda.
class UrgentListCard extends StatelessWidget {
  const UrgentListCard({super.key, required this.items, this.onFold});
  final List<UrgentItem> items;

  /// Tombol "Ringkas"; null = tidak bisa diringkas.
  final VoidCallback? onFold;

  Widget _pay(UrgentItem x) => FilledButton(
    onPressed: x.pay,
    style: FilledButton.styleFrom(
      minimumSize: const Size(0, 40),
      padding: const EdgeInsets.symmetric(horizontal: 16),
    ),
    child: Text('Bayar', semanticsLabel: 'Bayar ${x.title}'),
  );

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'Perlu diurus',
    trailing: onFold == null ? null : LinkButton('Ringkas', onPressed: onFold!),
    child: Column(
      children: [
        for (final x in items)
          InkWell(
            borderRadius: context.look.small,
            onTap: x.open,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  IconTile(icon: x.icon, color: x.color, size: 38),
                  const SizedBox(width: 12),
                  // Judul di atas, status di bawahnya: di HP keduanya tidak
                  // saling berebut lebar.
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          x.title,
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            ?x.amount?.replaceAll(' ', '\u00A0'),
                            x.status,
                          ].join(' · '),
                          style: TextStyle(
                            color: x.tone,
                            fontWeight: FontWeight.w500,
                            fontSize: 13,
                          ),
                        ),
                        if (x.pay != null && isBigText(context)) ...[
                          const SizedBox(height: 8),
                          _pay(x),
                        ],
                      ],
                    ),
                  ),
                  if (x.pay != null && !isBigText(context)) ...[
                    const SizedBox(width: 8),
                    _pay(x),
                  ],
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
