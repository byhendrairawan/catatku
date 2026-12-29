import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/seed.dart';
import '../../domain/profiles.dart';
import '../widgets/common.dart';
import 'form_parts.dart';
import 'input_parts.dart';

/// Profil awal: menyiapkan tagihan, pemasukan rutin, anggaran, dan kategori
/// sesuai keadaan pengguna (mahasiswa, pekerja, keluarga, usaha).
Future<void> openStarter(BuildContext c) =>
    showPanel(c, (_) => const StarterSheet());

class StarterSheet extends StatefulWidget {
  const StarterSheet({super.key});
  @override
  State<StarterSheet> createState() => _StarterSheetState();
}

class _StarterSheetState extends State<StarterSheet> {
  StarterProfile? p;
  final on = <StarterItem>{};
  final ctrls = <StarterItem, TextEditingController>{};
  late bool dropSamples = context.repo.hasSamples;

  void pick(StarterProfile x) => setState(() {
    p = x;
    on
      ..clear()
      ..addAll(x.items);
    ctrls
      ..clear()
      ..addAll({
        for (final i in x.items)
          if (i.amount > 0) i: TextEditingController(text: fmtInput(i.amount)),
      });
  });

  String kindLabel(StarterItem i) => switch (i.kind) {
    StarterKind.bill =>
      i.every > 1
          ? 'Tagihan setiap ${i.every} ${i.frequency == Frequency.year ? 'tahun' : 'bulan'}'
          : 'Tagihan bulanan',
    StarterKind.income => 'Pemasukan bulanan',
    StarterKind.budget => 'Anggaran bulanan',
    StarterKind.category => 'Kategori pengeluaran',
    StarterKind.book => 'Buku terpisah',
  };

  String kindIcon(StarterItem i) => switch (i.kind) {
    StarterKind.bill => 'repeat',
    StarterKind.income => 'handcoins',
    StarterKind.budget => 'pie',
    StarterKind.category => i.icon,
    StarterKind.book => 'book',
  };

  Future<void> apply() => once(this, _apply);

  Future<void> _apply() async {
    final r = context.repo;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (dropSamples) await r.removeSamples();
    final n = await applyStarter(
      r,
      p!,
      p!.items.where(on.contains).toList(),
      amounts: {
        for (final e in ctrls.entries) e.key: parseAmount(e.value.text),
      },
    );
    nav.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Profil ${p!.name} diterapkan ($n data dibuat). Ubah kapan saja di Rencana.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cur = context.repo.settings.extra['profile'];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          'Profil awal',
          subtitle: p == null
              ? 'Pilih yang paling mirip keadaanmu'
              : 'Centang yang kamu perlukan, jumlahnya bisa diubah',
        ),
        panelBody([
          if (p == null)
            for (final x in starterProfiles)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: context.c.soft,
                  borderRadius: context.look.small,
                  child: InkWell(
                    borderRadius: context.look.small,
                    onTap: () => pick(x),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          IconTile(
                            icon: x.icon,
                            color: palette[starterProfiles.indexOf(x) * 3],
                            size: 46,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      x.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 16,
                                      ),
                                    ),
                                    if (cur == x.key) ...[
                                      const SizedBox(width: 8),
                                      Pill('Dipakai', color: context.c.brand),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  x.blurb,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: context.c.mute,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(PhB.caretRight, size: 16, color: context.c.mute),
                        ],
                      ),
                    ),
                  ),
                ),
              )
          else ...[
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => p = null),
                icon: const Icon(PhB.arrowLeft, size: 16),
                label: Text('Profil: ${p!.name}'),
              ),
            ),
            for (final i in p!.items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Checkbox(
                      value: on.contains(i),
                      onChanged: (v) =>
                          setState(() => v! ? on.add(i) : on.remove(i)),
                    ),
                    Glyph(kindIcon(i), size: 20, color: context.c.brand),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            i.label,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            kindLabel(i),
                            style: TextStyle(
                              fontSize: 13,
                              color: context.c.mute,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (ctrls[i] != null)
                      SizedBox(
                        width: 150,
                        child: moneyField(context, ctrls[i]!, ''),
                      ),
                  ],
                ),
              ),
            if (context.repo.hasSamples)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: dropSamples,
                onChanged: (v) => setState(() => dropSamples = v),
                title: const Text('Hapus data contoh'),
                subtitle: const Text('Mulai dengan catatan kosong'),
              ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: on.isEmpty ? null : apply,
              icon: const Icon(PhB.check),
              label: Text('Terapkan ${on.length} butir'),
            ),
          ],
        ]),
      ],
    );
  }
}
