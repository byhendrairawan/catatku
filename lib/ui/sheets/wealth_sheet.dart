import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/repository.dart';
import '../../domain/asset.dart';
import '../../domain/health.dart' show monthlyAverage;
import '../../domain/wealth.dart';
import '../screens/assets_screen.dart';
import '../widgets/common.dart';
import '../widgets/level_badge.dart';
import '../widgets/sum_row.dart';
import 'managers.dart' show panelBody;

/// Level kekayaan: julukan dari aset dikurangi utang, perkiraan desil, dan
/// kelas pengeluaran.
Future<void> openWealth(BuildContext c) =>
    showPanel(c, (_) => const WealthSheet());

/// Orang dewasa yang memiliki harta ini bersama (suami istri = 2).
int _adults(Repository r) =>
    ((r.settings.extra['wealth_adults'] as num?)?.toInt() ?? 1).clamp(1, 10);

/// Orang yang hidup dari pengeluaran yang tercatat.
int _people(Repository r) =>
    ((r.settings.extra['wealth_people'] as num?)?.toInt() ?? 1).clamp(1, 20);

/// Pembulatan ke bawah supaya tepat di bawah batas level tidak ikut naik.
int _each(int net, int adults) => (net / adults).floor();

/// Kartu level di tab Dompet dan halaman Aset & liabilitas.
class WealthCard extends StatelessWidget {
  const WealthCard({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final n = netWorth(r, DateTime.now());
    // Tanpa catatan apa pun, julukan tidak ada artinya.
    if (n.assets == 0 && n.debts == 0) return const SizedBox.shrink();
    final i = wealthLevelIndex(_each(n.net, _adults(r)));
    final l = wealthLevels[i];
    return LevelCard(
      icon: l.icon,
      color: l.color,
      step: i + 1,
      steps: wealthLevels.length,
      eyebrow: 'Level kekayaan',
      title: l.name,
      line: l.about,
      onTap: () => openWealth(context),
    );
  }
}

class WealthSheet extends StatelessWidget {
  const WealthSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final now = DateTime.now();
    final n = netWorth(r, now);
    final adults = _adults(r), people = _people(r);
    final each = _each(n.net, adults);
    final i = wealthLevelIndex(each);
    final level = wealthLevels[i];
    final next = i + 1 < wealthLevels.length ? wealthLevels[i + 1] : null;
    final pct = wealthPercentile(each);
    final decile = decileOf(pct);
    final avg = monthlyAverage(r, now);
    final perPerson = (avg.expense / people).round();
    final cls = spendClassIndex(perPerson);
    final small = TextStyle(color: c.mute, fontSize: 13);

    Future<void> keep(String key, int v) {
      r.settings.extra[key] = v;
      return r.saveSettings();
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Level kekayaan',
          subtitle: 'Dari semua asetmu dikurangi utang',
        ),
        panelBody([
          if (n.assets == 0 && n.debts == 0)
            EmptyState(
              icon: 'crown',
              mood: Mood.think,
              title: 'Belum ada yang bisa dihitung',
              subtitle:
                  'Isi saldo dompet atau catat barang yang kamu punya dulu',
              action: FilledButton(
                onPressed: () => _toAssets(context),
                child: const Text('Catat aset'),
              ),
            )
          else ...[
            LevelCard(
              icon: level.icon,
              color: level.color,
              step: i + 1,
              steps: wealthLevels.length,
              eyebrow: 'Level ${i + 1} dari ${wealthLevels.length}',
              title: level.name,
              line: next == null
                  ? 'Ini level tertinggi'
                  : '${m(next.from * adults - n.net)} lagi jadi ${next.name}',
            ),
            const SizedBox(height: 16),
            SumRow('Total aset', m(n.assets)),
            SumRow('Total liabilitas', m(n.debts)),
            SumRow('Kekayaan bersih', m(n.net), bold: true),
            if (adults > 1) SumRow('Per orang dewasa', m(each)),
            Align(
              alignment: Alignment.centerLeft,
              child: LinkButton(
                'Lihat aset & liabilitas',
                icon: PhB.caretRight,
                onPressed: () => _toAssets(context),
              ),
            ),
            _Stepper(
              label: 'Harta ini milik',
              unit: 'orang dewasa',
              value: adults,
              max: 10,
              onChanged: (v) => keep('wealth_adults', v),
            ),
            const SizedBox(height: 20),
            const SectionTitle('Semua level'),
            const SizedBox(height: 4),
            for (final (k, l) in wealthLevels.indexed)
              _LevelRow(l, step: k + 1, here: k == i),
            const SizedBox(height: 20),
            SectionTitle('Perkiraan desil $decile dari 10'),
            const SizedBox(height: 12),
            Semantics(
              label: 'Desil $decile dari 10',
              child: Row(
                children: [
                  for (var d = 1; d <= 10; d++) ...[
                    if (d > 1) const SizedBox(width: 4),
                    Expanded(
                      child: Container(
                        height: 12,
                        decoration: BoxDecoration(
                          color: d == decile
                              ? toneOf(level.color, dark: c.dark)
                              : c.line,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              each < 0
                  ? 'Utangmu lebih besar dari asetmu, jadi masuk kelompok terbawah.'
                  : 'Kekayaanmu di atas sekitar ${pct.floor()} dari 100 orang dewasa di Indonesia.',
            ),
            const SizedBox(height: 4),
            Text(
              'Ini taksiran dari survei dan data ekonomi, bukan hitungan pasti. Kekayaan pasangan dianggap dibagi rata.',
              style: small,
            ),
            const _Source(wealthSource, wealthSourceUrl),
          ],
          const SizedBox(height: 16),
          AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Desil resmi untuk bansos berbeda',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  'Desil di data pemerintah (DTSEN) ditetapkan BPS untuk satu keluarga dari banyak hal: rumah, listrik, pekerjaan, pendidikan, dan aset. Tidak ada batas rupiahnya, jadi tidak bisa dihitung di sini.',
                  style: small,
                ),
                LinkButton(
                  'Cek desil resmi di Kemensos',
                  icon: PhB.caretRight,
                  onPressed: () => _open(officialDecileUrl),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const SectionTitle('Kelas pengeluaran'),
          const SizedBox(height: 8),
          if (avg.expense <= 0)
            Text(
              'Muncul setelah ada pengeluaran yang tercatat.',
              style: TextStyle(color: c.mute),
            )
          else ...[
            Text(
              spendClasses[cls].$1,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text('Sekitar ${m(perPerson)} per orang sebulan.'),
            _Stepper(
              label: 'Pengeluaran ini untuk',
              unit: 'orang',
              value: people,
              max: 20,
              onChanged: (v) => keep('wealth_people', v),
            ),
            const SizedBox(height: 8),
            for (final (k, x) in spendClasses.indexed)
              _ClassRow(
                x.$1,
                k == 0
                    ? 'di bawah ${m.short(spendClassFrom(1))}'
                    : 'mulai ${m.short(spendClassFrom(k))}',
                here: k == cls,
              ),
            const SizedBox(height: 4),
            Text(
              'Batasnya rata-rata nasional. Biaya hidup tiap daerah berbeda.',
              style: small,
            ),
            const _Source(classSource, classSourceUrl),
          ],
        ]),
      ],
    );
  }
}

/// Menutup lembar lebih dulu supaya halaman tidak bertumpuk di atasnya.
void _toAssets(BuildContext context) {
  final nav = Navigator.of(context);
  final host = nav.context;
  nav.pop();
  openAssets(host);
}

Future<void> _open(String url) =>
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

class _Source extends StatelessWidget {
  const _Source(this.text, this.url);
  final String text, url;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      style: TextButton.styleFrom(padding: EdgeInsets.zero),
      onPressed: () => _open(url),
      child: Text('Sumber: $text', style: const TextStyle(fontSize: 13)),
    ),
  );
}

class _LevelRow extends StatelessWidget {
  const _LevelRow(this.l, {required this.step, required this.here});
  final WealthLevel l;
  final int step;
  final bool here;
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: here ? context.c.brandSoft : null,
        borderRadius: context.look.small,
      ),
      child: Row(
        children: [
          IconTile(icon: l.icon, color: l.color, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  step == 1
                      ? 'di bawah ${m.short(wealthLevels[1].from)}'
                      : 'mulai ${m.short(l.from)} per orang dewasa',
                  style: TextStyle(color: context.c.mute, fontSize: 13),
                ),
              ],
            ),
          ),
          if (here) Pill('Kamu', color: context.c.brand),
        ],
      ),
    );
  }
}

class _ClassRow extends StatelessWidget {
  const _ClassRow(this.name, this.range, {required this.here});
  final String name, range;
  final bool here;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    decoration: BoxDecoration(
      color: here ? context.c.brandSoft : null,
      borderRadius: context.look.small,
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            name,
            style: TextStyle(fontWeight: here ? FontWeight.w600 : null),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            range,
            textAlign: TextAlign.right,
            style: TextStyle(color: context.c.mute, fontSize: 13),
          ),
        ),
      ],
    ),
  );
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.unit,
    required this.value,
    required this.max,
    required this.onChanged,
  });
  final String label, unit;
  final int value, max;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text('$label $value $unit')),
      IconButton(
        tooltip: 'Kurangi',
        onPressed: value <= 1 ? null : () => onChanged(value - 1),
        icon: const Icon(PhB.minus, size: 18),
      ),
      IconButton(
        tooltip: 'Tambah',
        onPressed: value >= max ? null : () => onChanged(value + 1),
        icon: const Icon(PhB.plus, size: 18),
      ),
    ],
  );
}
