import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../domain/goal_auto.dart';
import '../../core/icons.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/calc.dart';
import '../../domain/month.dart';
import '../widgets/common.dart';
import '../widgets/fx.dart';
import 'form_parts.dart';
import 'goal_extras.dart';
import 'input_parts.dart';
import 'story_sheet.dart';

Future<void> openGoals(BuildContext c) => showPanel(
  c,
  maxWidth: 720,
  (ctx) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader(
        'Target tabungan',
        subtitle: 'Kumpulkan dana untuk tujuan penting',
      ),
      panelBody([
        const GoalGrid(sheet: true),
        const SizedBox(height: 16),
        SheetAction(
          label: 'Target baru',
          onPressed: () => showPanel(ctx, (_) => const GoalEditor()),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () => openWeekSave(ctx),
          icon: const Icon(PhR.calendarBlank, size: 18),
          label: const Text('Nabung 52 minggu'),
        ),
      ]),
    ],
  ),
);

class GoalGrid extends StatelessWidget {
  const GoalGrid({super.key, this.max, this.sheet = false});
  final int? max;

  /// Di dalam lembar yang sudah punya tombol tambah sendiri.
  final bool sheet;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final list = max == null ? r.goals : r.goals.take(max!).toList();
    if (list.isEmpty) {
      return EmptyState(
        icon: 'piggy',
        title: 'Belum ada target',
        subtitle: 'Misalnya dana darurat, liburan, atau gadget baru',
        action: sheet
            ? null
            : OutlinedButton.icon(
                onPressed: () => showPanel(context, (_) => const GoalEditor()),
                icon: const Icon(PhB.plus, size: 16),
                label: const Text('Buat target'),
              ),
      );
    }
    return LayoutBuilder(
      builder: (context, box) {
        final cols = box.maxWidth > 900 ? 3 : (box.maxWidth > 560 ? 2 : 1);
        final w = (box.maxWidth - (cols - 1) * 12) / cols;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final g in list) SizedBox(width: w, child: GoalCard(g)),
          ],
        );
      },
    );
  }
}

class GoalCard extends StatelessWidget {
  const GoalCard(this.g, {super.key});
  final Goal g;
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final tone = toneOf(g.color, dark: context.c.dark);
    final p = g.target <= 0 ? 0.0 : g.saved / g.target;
    final need = goalMonthlyNeed(g, DateTime.now());
    final photo = context.repo.goalPhoto(g.id);
    return Container(
      decoration: BoxDecoration(
        color: context.c.surface,
        borderRadius: context.look.card,
        border: Border.all(color: context.c.line),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: context.look.card,
          onTap: () => showPanel(context, (_) => GoalDetail(g.id)),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Ring(
                  value: p,
                  color: tone,
                  size: 60,
                  stroke: 5,
                  child: photo != null
                      ? ClipOval(
                          child: SizedBox(
                            width: 46,
                            height: 46,
                            child: DreamPhoto(photo, progress: p),
                          ),
                        )
                      : g.done
                      ? Icon(PhB.check, size: 24, color: tone)
                      : Glyph(g.icon, size: 26, color: tone),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              g.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            // Dibulatkan ke bawah: 100% hanya bila tercapai.
                            '${(p * 100).clamp(0, 999).floor()}%',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: readableOn(
                                tone,
                                context.c.surface,
                                dark: context.c.dark,
                              ),
                              fontFeatures: moneyFeatures,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: m(g.saved),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                  fontFeatures: moneyFeatures,
                                ),
                              ),
                              TextSpan(
                                text: ' / ${m.short(g.target)}',
                                style: TextStyle(
                                  color: context.c.mute,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        g.done
                            ? 'Tercapai'
                            : (need != null
                                  ? '${m.short(need)}/bln · ${fshort(g.deadline!)}'
                                  : 'Tanpa tenggat'),
                        style: TextStyle(
                          fontSize: 13,
                          color: g.done ? context.c.income : context.c.mute,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class GoalDetail extends StatelessWidget {
  const GoalDetail(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final g = r.byId(tGoals, id) as Goal?;
    if (g == null || g.deleted) return const SizedBox(height: 80);
    final m = moneyOf(context);
    final tone = toneOf(g.color, dark: context.c.dark);
    final p = g.target <= 0 ? 0.0 : g.saved / g.target;
    final need = goalMonthlyNeed(g, DateTime.now());
    final photo = r.goalPhoto(g.id);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          g.name,
          trailing: IconButton(
            tooltip: 'Ubah',
            onPressed: () => showPanel(context, (_) => GoalEditor(existing: g)),
            icon: Icon(PhR.pencilSimple, color: context.c.mute),
          ),
        ),
        panelBody([
          if (photo != null)
            DreamBanner(g, photo)
          else
            Center(
              child: Ring(
                value: p,
                color: tone,
                size: 150,
                stroke: 12,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Glyph(g.icon, size: 26, color: tone),
                    const SizedBox(height: 4),
                    Text(
                      // Dibulatkan ke bawah: 100% hanya bila sudah tercapai.
                      '${(p * 100).floor()}%',
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _Stat('Terkumpul', m(g.saved))),
              Expanded(child: _Stat('Target', m(g.target))),
              Expanded(
                child: _Stat(
                  'Kurang',
                  m((g.target - g.saved).clamp(0, g.target)),
                ),
              ),
            ],
          ),
          if (need != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: context.c.brandSoft,
                borderRadius: context.look.small,
              ),
              child: Row(
                children: [
                  ArtIcon('bulb', color: context.c.brand),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Sisihkan ${m.tight(need)} per bulan agar tercapai pada ${fdate(g.deadline!)}.',
                      style: const TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _move(context, g, -1),
                  icon: const Icon(PhB.minus, size: 16),
                  label: const Text('Tarik'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: FilledButton.icon(
                  onPressed: () => _move(context, g, 1),
                  icon: const Icon(PhB.plus, size: 16),
                  label: const Text('Setor'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          CoinJarCard(g),
          if (g.extra['surat'] != null) ...[
            const SizedBox(height: 12),
            LetterCard(g),
          ],
          if (g.extra['weeks'] != null) ...[
            const SizedBox(height: 20),
            WeekBoard(g),
          ],
          if (g.deposits.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('Riwayat', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            for (final d in g.deposits.reversed.take(20))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Icon(
                      d.amount >= 0 ? PhB.arrowDownLeft : PhB.arrowUpRight,
                      size: 16,
                      color: d.amount >= 0 ? context.c.income : context.c.spend,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        [
                          d.amount >= 0 ? 'Setoran' : 'Penarikan',
                          ?r.account(d.accountId)?.name,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ),
                    Text(
                      fdate(d.at),
                      style: TextStyle(color: context.c.mute, fontSize: 13),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      m(d.amount.abs(), sign: d.amount >= 0 ? '+' : '-'),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: d.amount >= 0 ? context.c.income : context.c.ink,
                        fontFeatures: moneyFeatures,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ]),
      ],
    );
  }

  Future<void> _move(BuildContext context, Goal g, int sign) async {
    final move = await showPanel<(int, String?)>(
      context,
      maxWidth: 420,
      (_) => _GoalMove(g, sign),
    );
    if (move == null || !context.mounted) return;
    final (v, account) = move;
    if (v <= 0) return;
    // Sinkron bisa mengganti isinya selagi jumlahnya diketik.
    if (context.repo.byId(tGoals, g.id) case final Goal now) g = now;
    if (g.deleted) return;
    final amt = sign > 0 ? v : -v.clamp(0, g.saved);
    if (amt == 0) {
      return toast(context, 'Belum ada dana yang bisa ditarik');
    }
    final wasDone = g.done;
    g
      ..saved = (g.saved + amt).clamp(0, 999999999999999)
      ..deposits.add(GoalDeposit(DateTime.now(), amt, accountId: account));
    await context.repo.upsert(g);
    if (context.mounted && !wasDone && g.done) {
      showCelebration(
        context,
        'Target tercapai!',
        subtitle: '"${g.name}" sudah terkumpul penuh. Hebat!',
      );
    }
  }
}

/// Setor atau tarik: jumlahnya dan dompet tempat uangnya disimpan.
class _GoalMove extends StatefulWidget {
  const _GoalMove(this.goal, this.sign);
  final Goal goal;
  final int sign;
  @override
  State<_GoalMove> createState() => _GoalMoveState();
}

class _GoalMoveState extends State<_GoalMove> {
  final amount = TextEditingController();
  late String? account = _first();

  /// Menarik: dompet yang menyimpan uangnya. Menyetor: dompet setoran terakhir.
  String? _first() {
    final r = context.repo;
    bool live(String? id) => r.accounts.any((a) => a.id == id);
    final kept = widget.goal.byAccount.keys.where(live);
    if (widget.sign < 0 && kept.isNotEmpty) return kept.first;
    final last = widget.goal.deposits.reversed
        .map((d) => d.accountId)
        .where(live)
        .firstOrNull;
    return last ?? r.mainAccount?.id;
  }

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final put = widget.sign > 0;
    final acc = r.account(account);
    final kept = goalMoneyByAccount(r.goals)[account] ?? 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          put
              ? 'Setor ke ${widget.goal.name}'
              : 'Tarik dari ${widget.goal.name}',
        ),
        panelBody([
          moneyField(context, amount, 'Jumlah', autofocus: true),
          if (r.accounts.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              isExpanded: true,
              icon: const Icon(PhB.caretDown, size: 16),
              initialValue: account,
              decoration: const InputDecoration(
                labelText: 'Disimpan di dompet',
              ),
              items: [
                for (final a in r.accounts)
                  DropdownMenuItem(value: a.id, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() => account = v),
            ),
            const SizedBox(height: 12),
            Text(
              [
                if (acc != null)
                  'Saldo ${acc.name} ${m.tight(r.balanceOf(acc))}'
                      '${kept > 0 ? ', ${m.tight(kept)} di antaranya untuk target' : ''}.',
                put
                    ? 'Uangnya tetap di dompet ini, tetapi tidak lagi masuk jatah belanja harian.'
                    : 'Uangnya kembali masuk jatah belanja harian.',
              ].join(' '),
              style: TextStyle(color: context.c.mute, fontSize: 13),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              final v = parseAmount(amount.text);
              if (v <= 0) return toast(context, 'Isi jumlahnya');
              Navigator.pop(context, (v, account));
            },
            child: Text(put ? 'Setor' : 'Tarik'),
          ),
        ]),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(label, style: Theme.of(context).textTheme.labelMedium),
      const SizedBox(height: 2),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            value,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 15,
              fontFeatures: moneyFeatures,
            ),
          ),
        ),
      ),
    ],
  );
}

/// Tujuan menabung yang umum, supaya target baru tinggal ketuk.
const goalIdeas = [
  ('Dana darurat', 'shield', 0xFF0CA678),
  ('Haji', 'mosque', 0xFF5C940D),
  ('Umrah', 'mosque', 0xFF0B7285),
  ('Kurban', 'cow', 0xFFCE4422),
  ('Mudik Lebaran', 'ketupat', 0xFF0CA678),
  ('Nikah', 'heart', 0xFFD6336C),
  ('DP rumah', 'home', 0xFF1C7ED6),
  ('Sekolah anak', 'edu', 0xFF7048E8),
  ('Persalinan', 'baby', 0xFFF59F00),
  ('Motor', 'motor', 0xFFE8590C),
];

class GoalEditor extends StatefulWidget {
  const GoalEditor({
    super.key,
    this.existing,
    this.name = '',
    this.target = 0,
    this.icon = 'target',
  });
  final Goal? existing;

  /// Isian awal target baru (mis. dari daftar keinginan).
  final String name, icon;
  final int target;
  @override
  State<GoalEditor> createState() => _GoalEditorState();
}

class _GoalEditorState extends State<GoalEditor> {
  late final Goal g = widget.existing != null
      ? Goal.fromJson(widget.existing!.toJson())
      : Goal(
          id: newId(),
          name: widget.name,
          target: widget.target,
          icon: widget.icon,
          color: 0xFF0CA678,
          sort: context.repo.goals.length,
        );
  late final name = TextEditingController(text: g.name);
  late final target = TextEditingController(text: fmtInput(g.target));
  late final saved = TextEditingController(text: fmtInput(g.saved));
  late final int savedBefore = g.saved;
  late final Uint8List? photoBefore = context.repo.goalPhoto(g.id);
  late Uint8List? photo = photoBefore;

  /// Surat yang sudah ada tidak diperlihatkan sebelum targetnya tercapai.
  late bool rewrite = '${g.extra['surat'] ?? ''}'.isEmpty;
  final letter = TextEditingController();
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(widget.existing == null ? 'Target baru' : 'Ubah target'),
      panelBody([
        if (widget.existing == null && widget.name.isEmpty) ...[
          Wrap(
            spacing: 8,
            children: [
              for (final (n, icon, color) in goalIdeas)
                ActionChip(
                  avatar: IconTile(icon: icon, color: color, size: 24),
                  label: Text(n),
                  onPressed: () => setState(() {
                    name.text = n;
                    g
                      ..icon = icon
                      ..color = color;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: name,
          decoration: const InputDecoration(
            labelText: 'Nama target',
            hintText: 'Contoh: Dana darurat',
          ),
        ),
        const SizedBox(height: 12),
        moneyField(context, target, 'Jumlah target'),
        const SizedBox(height: 12),
        moneyField(context, saved, 'Sudah terkumpul'),
        const SizedBox(height: 8),
        DreamField(photo: photo, onChanged: (v) => setState(() => photo = v)),
        const SizedBox(height: 8),
        if (rewrite)
          TextField(
            controller: letter,
            minLines: 2,
            maxLines: 5,
            maxLength: 1000,
            decoration: const InputDecoration(
              labelText: 'Surat untuk diri sendiri (opsional)',
              hintText: 'Kenapa kamu ingin mencapai ini?',
              helperText: 'Tersegel sampai targetnya tercapai',
              counterText: '',
            ),
          )
        else
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => rewrite = true),
              icon: const Icon(PhR.pencilSimple, size: 18),
              label: const Text('Tulis ulang suratnya'),
            ),
          ),
        const SizedBox(height: 12),
        dateChip(
          context,
          'Tenggat',
          g.deadline,
          (d) => setState(() => g.deadline = d),
        ),
        const SizedBox(height: 8),
        Text(
          'Sisihkan otomatis saat gajian',
          style: TextStyle(color: context.c.mute, fontSize: 13),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final p in [0, ...goalAutoChoices])
              ChoiceChip(
                label: Text(p == 0 ? 'Tidak' : '$p%'),
                selected: goalAutoPct(g) == p,
                onSelected: (_) => setState(() => setGoalAutoPct(g, p)),
              ),
          ],
        ),
        if (goalAutoPct(g) > 0)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Tiap mencatat gaji, ${goalAutoPct(g)}% langsung dicatat sebagai '
              'setoran ke target ini di dompet tempat gajinya masuk.',
              style: TextStyle(color: context.c.mute, fontSize: 12),
            ),
          ),
        const SizedBox(height: 8),
        IconColorPicker(
          icons: goalIconKeys,
          icon: g.icon,
          color: g.color,
          onIcon: (v) => setState(() => g.icon = v),
          onColor: (v) => setState(() => g.color = v),
        ),
        saveRow(
          context,
          onSave: () async {
            g
              ..name = name.text.trim()
              ..target = parseAmount(target.text);
            if (g.name.isEmpty || g.target <= 0) {
              return toast(context, 'Isi nama dan jumlah target');
            }
            if (letter.text.trim().isNotEmpty) {
              g.extra['surat'] = letter.text.trim();
            }
            // Setoran yang masuk dari perangkat lain selama lembar ini terbuka
            // tidak boleh hilang.
            final now = widget.existing == null
                ? null
                : context.repo.live(widget.existing!);
            final had = now?.saved ?? savedBefore;
            // Tidak sampai minus bila sementara itu sudah berkurang di sana.
            final left = had + parseAmount(saved.text) - savedBefore;
            final diff = (left < 0 ? 0 : left) - had;
            g
              ..saved = had + diff
              ..deposits = [
                ...?now?.deposits,
                if (diff != 0) GoalDeposit(DateTime.now(), diff),
              ];
            final r = context.repo;
            await r.upsert(g);
            if (photo != photoBefore) await r.setGoalPhoto(g.id, photo);
            if (context.mounted) Navigator.pop(context);
          },
          onDelete: widget.existing == null
              ? null
              : () async {
                  final r = context.repo;
                  await r.remove(widget.existing!);
                  await r.setGoalPhoto(widget.existing!.id, null);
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
