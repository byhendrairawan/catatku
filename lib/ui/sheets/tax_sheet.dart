import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../domain/errors.dart';
import '../../domain/tax_recap.dart';
import '../../platform/files.dart';
import '../../platform/tax_pdf.dart';
import '../widgets/common.dart';
import '../widgets/guard.dart';
import 'managers.dart' show panelBody;

/// Rekap SPT: bahan mengisi SPT Tahunan dari catatan setahun.
Future<void> openTaxRecap(BuildContext c) =>
    showPanel(c, (_) => const TaxSheet());

class TaxSheet extends StatefulWidget {
  const TaxSheet({super.key});
  @override
  State<TaxSheet> createState() => _TaxSheetState();
}

class _TaxSheetState extends State<TaxSheet> {
  final int now = DateTime.now().year;

  // Januari sampai April orang mengisi SPT tahun lalu.
  late int year = DateTime.now().month <= 4 ? now - 1 : now;
  bool busy = false;

  Future<void> pdf(TaxRecap x) async {
    if (!await confirmIdentity(context, 'Simpan rekap SPT') || !mounted) {
      return;
    }
    setState(() => busy = true);
    try {
      final bytes = await buildTaxPdf(x, moneyOf(context));
      final ok = await saveFile(
        'rekap-spt-${x.year}.pdf',
        bytes,
        mime: 'application/pdf',
      );
      if (ok && mounted) toast(context, 'Rekap SPT disimpan');
    } catch (e) {
      if (mounted) toast(context, 'PDF belum tersimpan. ${friendlyError(e)}');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final x = taxRecap(r, year, DateTime.now());

    Widget row(TaxRow t) => InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: t.value == null
          ? null
          : () async {
              // Angka polos supaya langsung bisa ditempel di kolom Coretax.
              await Clipboard.setData(ClipboardData(text: '${t.value}'));
              if (context.mounted) toast(context, 'Angka ${t.name} disalin');
            },
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (t.note.isNotEmpty || t.cost != null)
                    Text(
                      [
                        if (t.note.isNotEmpty) t.note,
                        if (t.cost != null) 'beli ${m(t.cost!)}',
                      ].join(' · '),
                      style: TextStyle(color: c.mute, fontSize: 13),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 170),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  t.value == null ? 'Isi sendiri' : m(t.value!),
                  style: TextStyle(
                    fontWeight: t.value == null
                        ? FontWeight.w500
                        : FontWeight.w700,
                    color: t.value == null ? c.mute : c.ink,
                    fontFeatures: moneyFeatures,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );

    Widget section(TaxSection s) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SectionCard(
        title: s.title,
        subtitle: s.hint.isEmpty ? null : s.hint,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final t in s.rows) row(t),
            if (s.rows.length > 1 && s.total > 0) ...[
              Divider(height: 16, color: c.line),
              row(TaxRow('Jumlah', s.total)),
            ],
          ],
        ),
      ),
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Rekap SPT Tahunan',
          subtitle: 'Penghasilan, harta, dan utang untuk diisi di Coretax',
        ),
        panelBody([
          Segmented<int>(
            segments: [
              for (final y in [now - 2, now - 1, now])
                ButtonSegment(value: y, label: Text('$y')),
            ],
            selected: {year},
            onSelectionChanged: (v) => setState(() => year = v.first),
          ),
          const SizedBox(height: 12),
          Text(
            'Posisi per ${fdate(x.at)}. Ketuk angka untuk menyalinnya. Ini alat bantu, jadi cocokkan lagi dengan bukti potong dan dokumen aslinya. Rumah, tanah, dan barang lain ikut bila sudah dicatat di Aset & liabilitas.',
            style: TextStyle(color: c.mute, fontSize: 13),
          ),
          const SizedBox(height: 16),
          if (x.isEmpty)
            const EmptyState(
              icon: 'scales',
              mood: Mood.think,
              title: 'Belum ada catatan',
              subtitle: 'Pilih tahun lain atau mulai mencatat dulu',
            )
          else ...[
            for (final s in [x.income, x.business, ...x.assets, x.debts])
              if (s.rows.isNotEmpty) section(s),
            if (x.zakat > 0)
              section(TaxSection('Zakat', [TaxRow('Zakat tercatat', x.zakat)])),
            const SizedBox(height: 4),
            FilledButton.icon(
              onPressed: busy ? null : () => pdf(x),
              icon: const Icon(PhR.filePdf, size: 18),
              label: const Text('Simpan PDF'),
            ),
          ],
        ]),
      ],
    );
  }
}
