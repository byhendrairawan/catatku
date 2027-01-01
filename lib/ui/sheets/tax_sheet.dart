import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/errors.dart';
import '../../domain/invest.dart' show fmtUnits, parseUnits;
import '../../domain/tax_calc.dart';
import '../../domain/tax_codes.dart';
import '../../domain/tax_recap.dart';
import '../../platform/files.dart';
import '../../platform/notify.dart';
import '../../platform/services.dart' show rescheduleReminders;
import '../../platform/tax_pdf.dart' deferred as tax_pdf;
import '../../platform/tax_xlsx.dart';
import '../widgets/common.dart';
import '../widgets/guard.dart';
import 'asset_sheets.dart';
import 'invest_parts.dart' show DecimalFormatter;
import 'invest_detail.dart' show openInvestment;
import 'account_editor.dart' show AccountEditor;
import 'form_parts.dart' show panelBody, parseAmount, saveRow;
import 'debt_sheets.dart' show DebtEditor;
import 'input_parts.dart' show fmtInput, moneyField;
import 'vehicles.dart' show openVehicle;

/// Rekap SPT: harta, utang, hitungan pajak, dan yang perlu dicek sebelum lapor.
Future<void> openTaxRecap(BuildContext c) =>
    showPanel(c, maxWidth: 720, (_) => const TaxSheet());

/// Kode dan keterangan SPT satu harta atau utang.
Future<void> openTaxItem(BuildContext c, Entity ref, {int? year}) => showPanel(
  c,
  (_) => TaxItemSheet(ref, year: year ?? taxSeason(DateTime.now())),
);

/// Januari sampai April orang mengisi SPT tahun lalu.
int taxSeason(DateTime now) => now.month <= 4 ? now.year - 1 : now.year;

TaxRecap _recap(Repository r, int year) {
  final now = DateTime.now();
  return r.memo('spt:$year:${ymd(now)}', () => taxRecap(r, year, now));
}

Future<void> _copy(BuildContext context, String name, Object v) async {
  // Angka polos supaya langsung bisa ditempel di kolom Coretax.
  await Clipboard.setData(ClipboardData(text: '$v'));
  if (context.mounted) toast(context, '$name disalin');
}

class TaxSheet extends StatefulWidget {
  const TaxSheet({super.key, this.tab = 0});

  /// 0 harta, 1 pajak, 2 cek.
  final int tab;
  @override
  State<TaxSheet> createState() => _TaxSheetState();
}

class _TaxSheetState extends State<TaxSheet> {
  final int now = DateTime.now().year;
  late int year = taxSeason(DateTime.now());
  late int tab = widget.tab;
  bool busy = false;

  Future<void> _export(TaxRecap x, {required bool excel}) async {
    final what = excel ? 'Excel' : 'PDF';
    if (!await confirmIdentity(context, 'Simpan rekap SPT') || !mounted) {
      return;
    }
    setState(() => busy = true);
    try {
      if (!excel) await tax_pdf.loadLibrary();
      if (!mounted) return;
      final t = context.repo.taxYear(x.year);
      final m = moneyOf(context);
      final ok = await saveFile(
        'rekap-spt-${x.year}.${excel ? 'xlsx' : 'pdf'}',
        excel ? buildTaxXlsx(x, t, m) : await tax_pdf.buildTaxPdf(x, t, m),
        mime: excel
            ? 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
            : 'application/pdf',
      );
      if (ok && mounted) toast(context, 'Rekap SPT disimpan');
    } catch (e) {
      if (mounted) toast(context, '$what belum tersimpan. ${friendlyError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final x = _recap(context.repo, year);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Rekap SPT Tahunan',
          subtitle: 'Harta, utang, dan perkiraan pajak untuk Coretax',
        ),
        panelBody([
          Segmented<int>(
            segments: [
              for (var y = now - 3; y <= now; y++)
                if (y >= taxFirstYear)
                  ButtonSegment(value: y, label: Text('$y')),
            ],
            selected: {year},
            onSelectionChanged: (v) => setState(() => year = v.first),
          ),
          const SizedBox(height: 8),
          Segmented<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('Harta & utang')),
              ButtonSegment(value: 1, label: Text('Pajak')),
              ButtonSegment(value: 2, label: Text('Cek')),
            ],
            selected: {tab},
            onSelectionChanged: (v) => setState(() => tab = v.first),
          ),
          const SizedBox(height: 16),
          ...switch (tab) {
            0 => _wealth(context, x),
            1 => _tax(context, x),
            _ => _check(context, x),
          },
        ]),
      ],
    );
  }

  // -------------------------------------------------------------- harta & utang

  List<Widget> _wealth(BuildContext context, TaxRecap x) {
    final m = moneyOf(context);
    final sections = [
      for (final s in [...x.assets, x.debts])
        if (s.rows.isNotEmpty) s,
    ];
    if (sections.isEmpty) return const [_Nothing()];
    return [
      SectionCard(
        title: 'Per ${fdate(x.at)}',
        subtitle: 'Ketuk satu baris untuk mengatur kode dan menyalin angkanya',
        child: Column(
          children: [
            _Line('Total harta', m(x.assetTotal)),
            _Line('Total utang', m(x.debts.total)),
            _Line('Harta bersih', m(x.assetTotal - x.debts.total), bold: true),
          ],
        ),
      ),
      const SizedBox(height: 12),
      for (final s in sections) ...[
        SectionCard(
          title: s.title,
          subtitle: s.hint.isEmpty ? null : s.hint,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final t in s.rows)
                _TaxTile(
                  t,
                  onTap: () => t.ref == null
                      ? _copy(context, 'Angka ${t.name}', t.value ?? 0)
                      : openTaxItem(context, t.ref!, year: x.year),
                ),
              if (s.rows.length > 1) ...[
                Divider(height: 16, color: context.c.line),
                _Line('Jumlah', m(s.total), bold: true),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilledButton.icon(
            onPressed: busy ? null : () => _export(x, excel: true),
            icon: const Icon(PhB.arrowDown, size: 18),
            label: const Text('Simpan Excel'),
          ),
          OutlinedButton.icon(
            onPressed: busy ? null : () => _export(x, excel: false),
            icon: const Icon(PhR.filePdf, size: 18),
            label: const Text('Simpan PDF'),
          ),
        ],
      ),
      const SizedBox(height: 8),
      const _Small('Isi Excel mengikuti kolom Lampiran 1 di Coretax.'),
    ];
  }

  // -------------------------------------------------------------- pajak

  List<Widget> _tax(BuildContext context, TaxRecap x) {
    final r = context.repo;
    final m = moneyOf(context);
    final t = r.taxYear(x.year);
    final y = taxResult(x, t);
    bool has(TaxField f) => t.figures[f.name] != null || taxGuess(x, f) != 0;
    final job = has(TaxField.gross);
    final free = has(TaxField.free);
    final slip = t.figures[TaxField.withheld.name] != null || !job;

    Widget card(String title, List<Widget> rows, {String? subtitle}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SectionCard(
        title: title,
        subtitle: subtitle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        ),
      ),
    );
    Widget figure(TaxField f) => _FigureTile(x, t, f);

    return [
      if (x.year > taxCheckedYear) ...[
        _Note(
          'Aturan tahun pajak ${x.year} belum dicek. Hitungan ini masih memakai tarif dan PTKP tahun $taxCheckedYear.',
        ),
        const SizedBox(height: 12),
      ],
      card('Perkiraan PPh ${x.year}', [
        Text(
          m(y.tax),
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            fontFeatures: moneyFeatures,
          ),
        ),
        const SizedBox(height: 4),
        if (y.taxable == 0)
          const Text(
            'Penghasilan kena pajaknya nol karena tidak melebihi PTKP.',
          )
        else if (!slip)
          const Text('Isi bukti potong untuk tahu kurang atau lebih bayar.')
        else
          Text(
            y.due > 0
                ? 'Kurang bayar ${m.tight(y.due)}'
                : y.due < 0
                ? 'Lebih bayar ${m.tight(-y.due)}'
                : 'Nihil, semua sudah dipotong',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: y.due > 0 ? context.c.spend : context.c.income,
            ),
          ),
        const SizedBox(height: 12),
        if (y.jobNet > 0)
          _Line(
            'Gaji neto',
            m(y.jobNet),
            hint: 'Setelah biaya jabatan ${m.tight(y.jobCost)}',
          ),
        if (y.freeNet > 0) _Line('Neto pekerjaan bebas', m(y.freeNet)),
        if (y.otherNet > 0) _Line('Neto lainnya', m(y.otherNet)),
        if (y.zakat > 0) _Line('Zakat', '-${m.tight(y.zakat)}'),
        _Line('PTKP ${t.ptkp}', '-${m.tight(y.ptkp)}'),
        Divider(height: 16, color: context.c.line),
        _Line('Penghasilan kena pajak', m(y.taxable), bold: true),
        for (final (pct, part, tax) in y.layers)
          _Line('$pct% dari ${m.tight(part)}', m(tax)),
        if (y.credit > 0) _Line('Sudah dipotong atau disetor', m(y.credit)),
      ]),
      card('Status keluarga', [
        DropdownButtonFormField<String>(
          key: ValueKey('ptkp:${x.year}'),
          isExpanded: true,
          icon: const Icon(PhB.caretDown, size: 16),
          initialValue: ptkpStatuses.contains(t.ptkp) ? t.ptkp : 'TK/0',
          decoration: InputDecoration(
            labelText: 'PTKP',
            helperText: 'Keadaan pada 1 Januari ${x.year}',
          ),
          items: [
            for (final s in ptkpStatuses)
              DropdownMenuItem(
                value: s,
                child: Text(
                  '$s, ${ptkpLabel(s)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) => r.upsert(r.taxYear(x.year)..ptkp = v ?? 'TK/0'),
        ),
      ]),
      card('Angka untuk hitungan', [
        figure(TaxField.gross),
        if (job) ...[
          figure(TaxField.months),
          figure(TaxField.pension),
          figure(TaxField.withheld),
        ],
        figure(TaxField.free),
        if (free) figure(TaxField.norm),
        figure(TaxField.other),
        figure(TaxField.zakat),
        figure(TaxField.paid),
      ], subtitle: 'Ketuk untuk mengisi dari bukti potong'),
      if (x.income.rows.isNotEmpty)
        card('Pemasukan yang tercatat', [
          for (final i in x.income.rows)
            _TaxTile(
              i,
              note: i.kind!.label,
              onTap: () => i.ref == null
                  ? _copy(context, 'Angka ${i.name}', i.value!)
                  : showPanel(context, (_) => _KindSheet(i.ref! as Category)),
            ),
        ], subtitle: 'Ketuk untuk mengganti jenis pajaknya'),
      if (y.turnover > 0)
        card('Usaha, PPh final 0,5%', [
          for (final s in x.business.rows) _Line(s.name, m(s.value!)),
          _Line('Omzet setahun', m(y.turnover), bold: true),
          _Line('PPh final setahun', m(y.umkmDue), bold: true),
          for (final u in y.umkm)
            if (u.tax > 0) _Line(bulanPanjang[u.month - 1], m(u.tax)),
          const SizedBox(height: 8),
          const _Small(
            'Omzet sampai Rp500 juta setahun bebas pajak, dihitung gabungan dari semua usahamu. Sisanya disetor paling lambat tanggal 15 bulan berikutnya.',
          ),
        ]),
      card('Sumber aturan', [
        for (final (name, text, url) in taxSources)
          InkWell(
            borderRadius: context.look.small,
            onTap: () =>
                launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        _Small(text),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(PhB.caretRight, size: 16, color: context.c.faint),
                ],
              ),
            ),
          ),
      ], subtitle: 'Dicek untuk tahun pajak 2025 dan $taxCheckedYear'),
      const _Small(
        'Ini perkiraan, bukan nasihat pajak. Angka resminya mengikuti hitungan di Coretax.',
      ),
    ];
  }

  // -------------------------------------------------------------- cek

  List<Widget> _check(BuildContext context, TaxRecap x) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final s = r.settings;
    final t = r.taxYear(x.year);
    final g = taxGrowth(_recap(r, x.year - 1), x);
    final issues = x.isEmpty ? const <TaxIssue>[] : taxIssues(x, t, g);
    final filed = t.done.contains(taxFiled);
    final due = taxDeadline(x.year);
    final today = dayOf(DateTime.now());
    final left = DateTime.utc(
      due.year,
      due.month,
      due.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;

    Future<void> mark(String key, bool on) async {
      final y = r.taxYear(x.year);
      on ? y.done.add(key) : y.done.remove(key);
      await r.upsert(y);
      if (key == taxFiled) await rescheduleReminders(r);
    }

    Widget box(String key, String title, String text) => CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.leading,
      value: t.done.contains(key),
      onChanged: (v) => mark(key, v!),
      title: Text(title),
      subtitle: Text(text),
    );

    return [
      SectionCard(
        title: filed
            ? 'SPT ${x.year} sudah dilaporkan'
            : left < 0
            ? 'Batas lapor sudah lewat'
            : left == 0
            ? 'Hari ini batas lapor'
            : '$left hari lagi batas lapor',
        subtitle: filed
            ? null
            : left < 0
            ? 'Batasnya ${fdate(due)}. SPT masih bisa dilaporkan, denda telatnya Rp100.000.'
            : 'Paling lambat ${fdate(due)}',
        child: Column(
          children: [
            box(
              taxFiled,
              'Sudah lapor',
              'Simpan bukti penerimaan elektroniknya',
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: s.remindTax,
              onChanged: (v) async {
                if (v &&
                    Notifier.supported &&
                    !await Notifier.requestPermission()) {
                  if (context.mounted) {
                    toast(
                      context,
                      'Izinkan notifikasi Celengin di pengaturan HP',
                    );
                  }
                  return;
                }
                s.remindTax = v;
                await r.saveSettings();
                await rescheduleReminders(r);
              },
              title: const Text('Ingatkan batas lapor'),
              subtitle: const Text('Tanggal 1 dan 24 Maret pukul 09.00'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (x.isEmpty)
        const _Nothing()
      else ...[
        SectionCard(
          title: issues.isEmpty
              ? 'Tidak ada yang janggal'
              : '${issues.length} hal perlu dibereskan',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (issues.isEmpty)
                const Text('Tinggal cocokkan dengan dokumen aslinya.'),
              for (final (k, i) in issues.indexed) ...[
                if (k > 0) Divider(height: 24, color: c.line),
                Text(
                  i.title,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(i.text, style: TextStyle(color: c.mute, fontSize: 13)),
                for (final row in i.rows.take(5))
                  if (row.ref != null)
                    LinkRow(
                      child: LinkButton(
                        row.name,
                        icon: PhB.caretRight,
                        onPressed: () => _openSource(context, row.ref!),
                      ),
                    ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Harta bersih dan penghasilan',
          subtitle: 'Memakai harga perolehan, seperti yang dibandingkan petugas pajak',
          child: Column(
            children: [
              _Line('Akhir ${x.year - 1}', m(g.before)),
              _Line(fdate(x.at), m(g.after)),
              _Line(
                g.growth < 0 ? 'Turun' : 'Naik',
                m(g.growth.abs()),
                bold: true,
              ),
              Divider(height: 16, color: c.line),
              _Line('Penghasilan setahun', m(g.income)),
              _Line('Pengeluaran setahun', m(g.spent)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SectionCard(
          title: 'Dokumen yang disiapkan',
          child: Column(
            children: [
              for (final (key, title, text) in taxDocs(x))
                box(key, title, text),
            ],
          ),
        ),
      ],
    ];
  }
}

/// Membuka catatan asal satu harta atau utang untuk dilengkapi.
Future<void> _openSource(BuildContext c, Entity e) => switch (e) {
  OwnedAsset() => openAsset(c, e),
  Investment() => openInvestment(c, e),
  Vehicle() => openAssetEditor(c, draft: assetFromVehicle(e)),
  Debt() => showPanel(c, (_) => DebtEditor(existing: e)),
  Account() => showPanel(c, (_) => AccountEditor(existing: e)),
  _ => Future.value(),
};

// ---------------------------------------------------------------- bagian kecil

class _Nothing extends StatelessWidget {
  const _Nothing();
  @override
  Widget build(BuildContext context) => const EmptyState(
    icon: 'scales',
    mood: Mood.think,
    title: 'Belum ada catatan',
    subtitle: 'Pilih tahun lain atau mulai mencatat dulu',
  );
}

class _Small extends StatelessWidget {
  const _Small(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      Text(text, style: TextStyle(color: context.c.mute, fontSize: 13));
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: context.c.brandSoft,
      borderRadius: context.look.small,
    ),
    child: Text(text),
  );
}

/// Label di kiri, angka di kanan.
class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.bold = false, this.hint});
  final String label, value;
  final String? hint;
  final bool bold;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: bold ? null : context.c.mute,
                  fontWeight: bold ? FontWeight.w600 : null,
                ),
              ),
              if (hint != null) _Small(hint!),
            ],
          ),
        ),
        const SizedBox(width: 12),
        _Figure(value, bold: bold),
      ],
    ),
  );
}

class _Figure extends StatelessWidget {
  const _Figure(this.text, {this.bold = true, this.mute = false});
  final String text;
  final bool bold, mute;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 170),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Text(
        text,
        style: TextStyle(
          fontWeight: bold && !mute ? FontWeight.w700 : FontWeight.w500,
          color: mute ? context.c.mute : null,
          fontFeatures: moneyFeatures,
        ),
      ),
    ),
  );
}

/// Baris yang bisa diketuk: nama, keterangan kecil, dan angka.
class _Tile extends StatelessWidget {
  const _Tile({
    required this.title,
    required this.note,
    required this.value,
    required this.onTap,
    this.mute = false,
  });
  final String title, note, value;
  final bool mute;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => InkWell(
    borderRadius: context.look.small,
    onTap: onTap,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (note.isNotEmpty) _Small(note),
                ],
              ),
            ),
            const SizedBox(width: 12),
            _Figure(value, mute: mute),
          ],
        ),
      ),
    ),
  );
}

class _TaxTile extends StatelessWidget {
  const _TaxTile(this.t, {required this.onTap, this.note});
  final TaxRow t;
  final String? note;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    return _Tile(
      title: t.name,
      note:
          note ??
          [
            '${t.code} ${taxCodes[t.code]}',
            if (t.note.isNotEmpty) t.note,
            if (t.cost != null && t.cost != t.value) 'beli ${m.tight(t.cost!)}',
          ].join(', '),
      value: t.value == null ? 'Isi sendiri' : m(t.value!),
      mute: t.value == null,
      onTap: onTap,
    );
  }
}

/// Angka [f] seperti yang dibaca orang.
String taxFigureText(Money m, TaxField f, int v) => switch (f) {
  TaxField.months => '$v bulan',
  TaxField.norm => '${fmtUnits(v / 100, digits: 2)}%',
  _ => m(v),
};

class _FigureTile extends StatelessWidget {
  const _FigureTile(this.x, this.t, this.f);
  final TaxRecap x;
  final TaxYear t;
  final TaxField f;
  @override
  Widget build(BuildContext context) {
    final own = t.figures[f.name];
    final v = own ?? taxGuess(x, f);
    final note = own != null
        ? 'Diisi sendiri'
        : v > 0 && f != TaxField.months && f != TaxField.norm
        ? 'Dari catatan'
        : f.hint;
    return _Tile(
      title: f.label,
      note: note,
      value: taxFigureText(moneyOf(context), f, v),
      mute: own == null,
      onTap: () => showPanel(context, (_) => _FigureSheet(x, f)),
    );
  }
}

// ---------------------------------------------------------------- mengisi angka

class _FigureSheet extends StatefulWidget {
  const _FigureSheet(this.x, this.f);
  final TaxRecap x;
  final TaxField f;
  @override
  State<_FigureSheet> createState() => _FigureSheetState();
}

class _FigureSheetState extends State<_FigureSheet> {
  final text = TextEditingController();
  bool ready = false;
  TaxField get f => widget.f;
  bool get plain => f == TaxField.months || f == TaxField.norm;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ready) return;
    ready = true;
    final v =
        context.repo.taxYear(widget.x.year).figures[f.name] ??
        taxGuess(widget.x, f);
    text.text = switch (f) {
      TaxField.months => '$v',
      TaxField.norm => fmtUnits(v / 100, digits: 2),
      _ => fmtInput(v),
    };
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  Future<void> _keep(int? v) async {
    final r = context.repo;
    final t = r.taxYear(widget.x.year);
    v == null ? t.figures.remove(f.name) : t.figures[f.name] = v;
    await r.upsert(t);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final own = context.repo.taxYear(widget.x.year).figures[f.name] != null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(f.label, subtitle: f.hint),
        panelBody([
          if (plain)
            TextField(
              controller: text,
              autofocus: true,
              keyboardType: TextInputType.numberWithOptions(
                decimal: f == TaxField.norm,
              ),
              inputFormatters: [
                f == TaxField.norm
                    ? DecimalFormatter()
                    : FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              decoration: InputDecoration(
                labelText: f == TaxField.norm ? 'Persen' : 'Bulan',
                suffixText: f == TaxField.norm ? '%' : 'bulan',
              ),
            )
          else
            moneyField(context, text, 'Jumlah', autofocus: true),
          if (own) ...[
            const SizedBox(height: 8),
            LinkRow(
              child: LinkButton(
                plain ? 'Kembalikan ke awal' : 'Pakai angka dari catatan',
                onPressed: () => once(this, () => _keep(null)),
              ),
            ),
          ],
          saveRow(
            context,
            onSave: () => _keep(switch (f) {
              TaxField.months => parseAmount(text.text).clamp(1, 12),
              TaxField.norm =>
                ((parseUnits(text.text) ?? 0) * 100).round().clamp(0, 10000),
              _ => parseAmount(text.text),
            }),
          ),
        ]),
      ],
    );
  }
}

class _KindSheet extends StatelessWidget {
  const _KindSheet(this.category);
  final Category category;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final now = taxKindOf(r, category.id);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          'Jenis pajak ${category.name}',
          subtitle: 'Berlaku untuk semua catatan di kategori ini',
        ),
        panelBody([
          for (final k in TaxKind.values)
            Semantics(
              selected: k == now,
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                title: Text(k.label),
                subtitle: Text(k.hint),
                trailing: k == now
                    ? Icon(PhB.check, color: context.c.brand)
                    : null,
                onTap: () => once(category.id, () async {
                  await r.upsert(r.live(category)..extra['tax_kind'] = k.name);
                  if (context.mounted) Navigator.pop(context);
                }),
              ),
            ),
        ]),
      ],
    );
  }
}

// ---------------------------------------------------------------- satu harta

class TaxItemSheet extends StatefulWidget {
  const TaxItemSheet(this.item, {super.key, required this.year});
  final Entity item;
  final int year;
  @override
  State<TaxItemSheet> createState() => _TaxItemSheetState();
}

class _TaxItemSheetState extends State<TaxItemSheet> {
  final info = <String, TextEditingController>{};
  String? code;

  /// Isian awal tiap kolom, supaya yang tidak diubah tetap mengikuti catatan.
  Map<String, String> first = const {};

  @override
  void dispose() {
    for (final c in info.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save(TaxTable table, String chosen) async {
    final r = context.repo;
    final e = r.live(widget.item);
    final keep = e.taxInfo;
    for (final k in table.info) {
      final v = info[k]?.text.trim() ?? '';
      if (v != (first[k] ?? '')) keep[k] = v;
    }
    e.taxInfo = keep;
    if (code != null) e.taxCode = chosen;
    await r.upsert(e);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final e = r.live(widget.item);
    final x = _recap(r, widget.year);
    final row = [
      for (final s in [...x.assets, x.debts]) ...s.rows,
    ].where((t) => t.ref?.id == e.id).firstOrNull;
    final owed = row?.owed ?? false;
    first = row?.info ?? e.taxInfo;
    final chosen = code ?? taxCodeOf(e, owed: owed);
    final table = taxTableOf(chosen);
    final name = row?.name ?? (e is OwnedAsset ? e.name : 'Data SPT');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(name, subtitle: '${table.title}, SPT ${widget.year}'),
        panelBody([
          DropdownButtonFormField<String>(
            isExpanded: true,
            icon: const Icon(PhB.caretDown, size: 16),
            initialValue: chosen,
            decoration: InputDecoration(
              labelText: table == TaxTable.debt ? 'Kode utang' : 'Kode harta',
            ),
            items: [
              for (final k in taxCodeChoices(e, owed: owed))
                DropdownMenuItem(
                  value: k,
                  child: Text(
                    '$k ${taxCodes[k]}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) => setState(() => code = v),
          ),
          const SizedBox(height: 8),
          if (row == null)
            _Small('Belum tercatat sebagai harta per ${fdate(x.at)}.')
          else
            for (final k in table.columns)
              if (k != 'Kode' && !table.info.contains(k))
                if (row.cell(k) case final v?)
                  _Tile(
                    title: k,
                    note: '',
                    value: v is int && !k.startsWith('Tahun') ? m(v) : '$v',
                    onTap: () => _copy(context, k, v),
                  ),
          if (row != null) const _Small('Ketuk untuk menyalin ke Coretax.'),
          const SizedBox(height: 16),
          for (final k in table.info) ...[
            TextField(
              controller: info.putIfAbsent(
                k,
                () => TextEditingController(text: first[k] ?? ''),
              ),
              maxLength: 100,
              keyboardType: k.startsWith('Luas') ? TextInputType.number : null,
              decoration: InputDecoration(labelText: k, counterText: ''),
            ),
            const SizedBox(height: 12),
          ],
          LinkRow(
            child: LinkButton(
              e is Vehicle ? 'Catat harga dan nilainya' : 'Buka catatannya',
              icon: PhB.caretRight,
              onPressed: () {
                final nav = Navigator.of(context)..pop();
                _openSource(nav.context, e);
              },
            ),
          ),
          if (e is Vehicle)
            LinkRow(
              child: LinkButton(
                'Pajak dan servis',
                icon: PhB.caretRight,
                onPressed: () => openVehicle(context, e),
              ),
            ),
          saveRow(context, onSave: () => _save(table, chosen)),
        ]),
      ],
    );
  }
}
