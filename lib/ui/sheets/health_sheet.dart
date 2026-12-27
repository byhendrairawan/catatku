import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../domain/health.dart';
import '../widgets/common.dart';
import '../widgets/sum_row.dart';
import 'loan_sheet.dart' show openPayoff;
import 'managers.dart' show panelBody;
import 'plans.dart' show GoalEditor;
import 'salary_sheet.dart' show openSalarySplit;

/// Cek kesehatan keuangan: skor dan empat rasio dari catatan sendiri.
Future<void> openHealth(BuildContext c) =>
    showPanel(c, (_) => const HealthSheet());

class HealthSheet extends StatelessWidget {
  const HealthSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final h = financeHealth(r, DateTime.now());
    final score = h.score;
    Color tone(HealthLevel l) => switch (l) {
      HealthLevel.good => c.income,
      HealthLevel.fair => c.gold,
      HealthLevel.poor => c.expense,
      HealthLevel.unknown => c.mute,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Cek kesehatan keuangan',
          subtitle: 'Dihitung dari catatanmu sendiri',
        ),
        panelBody([
          if (score == null)
            const EmptyState(
              icon: 'health',
              mood: Mood.think,
              title: 'Belum bisa dinilai',
              subtitle:
                  'Catat pemasukan dan pengeluaran dulu, lalu cek lagi di sini',
            )
          else ...[
            Row(
              children: [
                Ring(
                  value: score / 100,
                  color: score >= 80 && h.alerts == 0
                      ? c.income
                      : (score >= 50 ? c.gold : c.expense),
                  size: 104,
                  stroke: 10,
                  child: FittedBox(
                    child: Text(
                      '$score',
                      style: const TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        score < 50
                            ? 'Perlu dibenahi pelan-pelan'
                            : (h.alerts > 0
                                  ? 'Ada ${h.alerts} hal yang perlu perhatian'
                                  : (score >= 80
                                        ? 'Keuanganmu sehat'
                                        : 'Lumayan, masih bisa dikuatkan')),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        h.months == 0
                            ? 'Baru dari catatan bulan ini, jadi belum mantap'
                            : 'Dari rata-rata ${h.months} bulan terakhir',
                        style: TextStyle(color: c.mute, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SumRow('Pemasukan per bulan', m(h.income)),
            SumRow('Pengeluaran per bulan', m(h.expense)),
            SumRow('Uang siap pakai', m(h.liquid)),
            const SizedBox(height: 16),
            for (final i in h.byUrgency) ...[
              _ItemCard(i, h, tone: tone(i.level)),
              const SizedBox(height: 12),
            ],
            Text(
              'Batasnya pedoman umum perencana keuangan. Keadaan tiap orang bisa berbeda.',
              style: TextStyle(color: c.mute, fontSize: 13),
            ),
          ],
        ]),
      ],
    );
  }
}

class _ItemCard extends StatelessWidget {
  const _ItemCard(this.i, this.h, {required this.tone});
  final HealthItem i;
  final FinanceHealth h;
  final Color tone;

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final c = context.c;
    final na = i.level == HealthLevel.unknown;
    final good = i.level == HealthLevel.good;
    final pct = i.value > 9.98 ? 'di atas 900%' : fmtPercent(i.value);
    final need = h.expense * 6;
    final (title, icon, color, value, tip) = switch (i.key) {
      'save' => (
        'Menabung',
        'piggy',
        0xFF0CA678,
        i.value < 0 ? 'Tekor ${fmtPercent(-i.value)}' : '$pct dari pemasukan',
        good
            ? 'Sudah di atas 20%, pertahankan'
            : 'Usahakan sisa 20%, sekitar ${m((h.income * .2).round())} per bulan',
      ),
      'emergency' => (
        'Dana darurat',
        'shield',
        0xFF1C7ED6,
        'Cukup untuk ${i.value.toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ',')} bulan',
        good
            ? 'Sudah melewati patokan 6 bulan'
            : 'Idealnya 6 bulan pengeluaran, yaitu ${m(need)}',
      ),
      'debt' => (
        'Beban cicilan',
        'credit',
        0xFFE8590C,
        h.installments == 0 ? 'Tidak ada cicilan' : '$pct dari pemasukan',
        good
            ? 'Masih di bawah batas aman 30%'
            : 'Di atas 30%. Tahan cicilan baru sampai ada yang lunas',
      ),
      _ => (
        'Utang dibanding harta',
        'scales',
        0xFF7048E8,
        i.value == 0 ? 'Tidak ada utang' : pct,
        good
            ? 'Hartamu jauh lebih besar dari utang'
            : 'Turunkan sampai di bawah 30% dari harta',
      ),
    };
    final (String, void Function())? action = na || good
        ? null
        : switch (i.key) {
            'save' => ('Bagi gaji', () => openSalarySplit(context)),
            'emergency' => (
              'Buat target',
              () => showPanel(
                context,
                (_) => GoalEditor(
                  name: 'Dana darurat',
                  target: need,
                  icon: 'shield',
                ),
              ),
            ),
            _ => ('Rencana lunas', () => openPayoff(context)),
          };
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon: icon, color: color, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Pill(switch (i.level) {
                      HealthLevel.good => 'Sehat',
                      HealthLevel.fair => 'Cukup',
                      HealthLevel.poor => 'Perlu perhatian',
                      HealthLevel.unknown => 'Belum ada data',
                    }, color: tone),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  na ? 'Catat dulu supaya bisa dihitung' : value,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                if (!na)
                  Text(tip, style: TextStyle(color: c.mute, fontSize: 13)),
                if (action != null)
                  LinkRow(child: LinkButton(action.$1, onPressed: action.$2)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
