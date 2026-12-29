import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/asset.dart' show loanKindOf, loanKinds;
import '../../domain/calc.dart';
import '../../domain/month.dart';
import '../../domain/vehicle.dart';
import '../widgets/common.dart';
import '../widgets/fx.dart';
import 'goal_extras.dart';
import 'story_sheet.dart';
import 'subs_sheet.dart';
import 'managers.dart';

/// Format angka ribuan saat mengetik: 1500000 → 1.500.000.
class ThousandsFormatter extends TextInputFormatter {
  static final _f = NumberFormat.decimalPattern('id_ID');
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) return TextEditingValue.empty;
    // Paling banyak 15 digit (ratusan triliun): angka lebih panjang membuat
    // int.parse galat dan tidak masuk akal untuk nominal.
    if (digits.length > 15) digits = digits.substring(0, 15);
    final t = _f.format(int.parse(digits));
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

String fmtInput(int v) =>
    v == 0 ? '' : NumberFormat.decimalPattern('id_ID').format(v);

Widget moneyField(
  BuildContext context,
  TextEditingController c,
  String label, {
  bool autofocus = false,
  String? helper,
}) => TextField(
  controller: c,
  autofocus: autofocus,
  keyboardType: TextInputType.number,
  inputFormatters: [ThousandsFormatter()],
  style: const TextStyle(
    fontWeight: FontWeight.w700,
    fontSize: 18,
    fontFeatures: moneyFeatures,
  ),
  decoration: InputDecoration(
    labelText: label,
    helperText: helper,
    helperMaxLines: 3,
    prefixText: '${context.repo.settings.currencySymbol} ',
  ),
);

Widget dateChip(
  BuildContext context,
  String label,
  DateTime? d,
  ValueChanged<DateTime?> on, {
  bool clearable = true,
  String clear = 'Tanpa tenggat',
}) => Wrap(
  spacing: 8,
  children: [
    ActionChip(
      avatar: const Icon(PhR.calendarBlank, size: 18),
      label: Text(d == null ? label : '$label: ${fdate(d)}'),
      onPressed: () async {
        final p = await showDatePicker(
          context: context,
          initialDate: d ?? DateTime.now().add(const Duration(days: 30)),
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
        );
        if (p != null) on(p);
      },
    ),
    if (d != null && clearable)
      ActionChip(
        avatar: const Icon(PhR.x, size: 16),
        label: Text(clear),
        onPressed: () => on(null),
      ),
  ],
);

// ================================================================ target tabungan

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

/// Dialog kecil untuk memasukkan nominal.
Future<int?> askAmount(BuildContext context, String title) {
  final c = TextEditingController();
  return showPanel<int>(
    context,
    maxWidth: 420,
    (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(title),
        panelBody([
          moneyField(ctx, c, 'Jumlah', autofocus: true),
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

// ================================================================ utang & piutang

Future<void> openDebts(BuildContext c) => showPanel(
  c,
  (ctx) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader(
        'Utang & piutang',
        subtitle: 'Catat pinjaman dan cicilannya',
      ),
      panelBody([
        const DebtSummary(),
        const SizedBox(height: 12),
        const DebtList(),
        const SizedBox(height: 16),
        SheetAction(
          label: 'Catat baru',
          onPressed: () => showPanel(ctx, (_) => const DebtEditor()),
        ),
      ]),
    ],
  ),
);

class DebtSummary extends StatelessWidget {
  const DebtSummary({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final owe = r.debts
        .where((d) => d.kind == DebtKind.owe)
        .fold<int>(0, (a, d) => a + d.remaining);
    final lend = r.debts
        .where((d) => d.kind == DebtKind.lend)
        .fold<int>(0, (a, d) => a + d.remaining);
    Widget box(String label, int v, Color col, IconData icon) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: col.withValues(alpha: .08),
          borderRadius: context.look.small,
          border: Border.all(color: col.withValues(alpha: .18)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: col),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: onTint(context, col, .08),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                m(v),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  fontFeatures: moneyFeatures,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return Row(
      children: [
        box('Saya berutang', owe, context.c.spend, PhB.arrowUpRight),
        const SizedBox(width: 10),
        box('Piutang saya', lend, context.c.income, PhB.arrowDownLeft),
      ],
    );
  }
}

class DebtList extends StatelessWidget {
  const DebtList({super.key, this.max});
  final int? max;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final active = r.debts.where((d) => !d.settled).toList();
    final done = r.debts.where((d) => d.settled).toList();
    final list = [...active, ...done];
    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'Belum ada utang atau piutang.',
          style: TextStyle(color: context.c.mute),
        ),
      );
    }
    final big = isBigText(context);
    Widget amountOf(Debt d) => Text.rich(
      TextSpan(
        text: m(d.remaining),
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          fontFeatures: moneyFeatures,
        ),
        children: [
          TextSpan(
            text: ' / ${m.short(d.amount)}',
            style: TextStyle(
              color: context.c.mute,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
    return Column(
      children: [
        for (final d in max == null ? list : list.take(max!))
          InkWell(
            borderRadius: context.look.small,
            onTap: () => showPanel(context, (_) => DebtEditor(existing: d)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 21,
                    backgroundColor:
                        (d.kind == DebtKind.owe
                                ? context.c.spend
                                : context.c.income)
                            .withValues(alpha: .12),
                    child: Text(
                      d.person.isEmpty
                          ? '?'
                          : d.person.characters.first.toUpperCase(),
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: onTint(
                          context,
                          d.kind == DebtKind.owe
                              ? context.c.spend
                              : context.c.income,
                          .12,
                        ),
                      ),
                    ),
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
                                d.person,
                                maxLines: big ? 2 : 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            if (!big) ...[
                              const SizedBox(width: 10),
                              amountOf(d),
                            ],
                          ],
                        ),
                        if (big) amountOf(d),
                        // Status di baris sendiri supaya nama tidak terjepit.
                        if (d.settled)
                          Pill('Lunas', color: context.c.income)
                        else if ((nextInstallmentDue(d) ?? d.due)?.isBefore(
                              dayOf(DateTime.now()),
                            ) ??
                            false)
                          Pill('Lewat tempo', color: context.c.expense),
                        Text(
                          [
                            d.kind == DebtKind.owe
                                ? 'Saya berutang'
                                : 'Meminjamkan',
                            if (d.isInstallment)
                              'Cicilan ${d.paidCount}/${d.tenor}',
                            if (nextInstallmentDue(d) != null)
                              'bayar ${fshort(nextInstallmentDue(d)!)}'
                            else if (d.due != null && !d.settled)
                              'tempo ${fshort(d.due!)}',
                            if (d.memo.isNotEmpty) d.memo,
                          ].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: context.c.mute, fontSize: 13),
                        ),
                        const SizedBox(height: 6),
                        ProgressBar(
                          value: d.amount == 0 ? 0 : d.paid / d.amount,
                          // Bagian yang sudah dibayar: makin penuh makin baik.
                          color: context.c.income,
                          height: 5,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (max != null && list.length > max!)
          LinkRow(
            child: LinkButton(
              'Lihat semua (${list.length})',
              onPressed: () => openDebts(context),
            ),
          ),
      ],
    );
  }
}

/// Transaksi untuk satu pembayaran utang [d]. Tertaut ke utangnya: menghapus
/// atau mengubah transaksi ini ikut menyesuaikan sisa utang.
Txn debtPaymentTxn(Repository r, Debt d, int amount, String? accountId) {
  final owe = d.kind == DebtKind.owe;
  final cat = owe
      ? r.byPath(TxKind.expense, 'Cicilan')
      : r.byPath(TxKind.income, 'Lainnya');
  return Txn(
    id: newId(),
    bookId: r.defaultBookId,
    kind: owe ? TxKind.expense : TxKind.income,
    amount: amount,
    categoryId:
        (cat ?? r.fallbackCategory(owe ? TxKind.expense : TxKind.income))?.id,
    accountId: accountId,
    occurredAt: DateTime.now(),
    memo: owe
        ? 'Bayar ${d.isInstallment ? 'cicilan' : 'utang'} ${d.person}'
        : 'Pelunasan dari ${d.person}',
    extra: {
      'debt_id': d.id,
      // Uang pinjamannya dulu tercatat masuk dompet dan belanjanya dicatat
      // sendiri, jadi mengembalikannya bukan belanja lagi.
      if (owe && !d.isInstallment && loanTxnOf(r, d) != null) 'pokok': true,
    },
  );
}

/// Catatan uang yang masuk atau keluar dompet saat utang [d] dibuat.
Txn? loanTxnOf(Repository r, Debt d) =>
    r.allTxns.where((t) => t.loanOf == d.id).firstOrNull;

/// Uang yang dipinjam masuk ke dompet, atau yang dipinjamkan keluar darinya.
/// Bukan pemasukan atau belanja, tetapi saldonya berubah.
Txn loanTxn(Repository r, Debt d, String? accountId) {
  final owe = d.kind == DebtKind.owe;
  final kind = owe ? TxKind.income : TxKind.expense;
  final now = DateTime.now();
  return Txn(
    id: newId(),
    bookId: r.defaultBookId,
    kind: kind,
    amount: d.amount,
    categoryId: r.fallbackCategory(kind)?.id,
    accountId: accountId,
    occurredAt: dayOf(d.startDate) == dayOf(now) ? now : d.startDate,
    memo: owe ? 'Pinjam dari ${d.person}' : 'Dipinjam ${d.person}',
  )..loanOf = d.id;
}

/// Bayar satu cicilan atau utang tanpa membuka seluruh isiannya.
Future<void> openDebtPay(BuildContext c, Debt d) =>
    showPanel(c, (_) => DebtPaySheet(d));

class DebtPaySheet extends StatefulWidget {
  const DebtPaySheet(this.debt, {super.key});
  final Debt debt;
  @override
  State<DebtPaySheet> createState() => _DebtPaySheetState();
}

class _DebtPaySheetState extends State<DebtPaySheet> {
  late final amount = TextEditingController(
    text: fmtInput(
      widget.debt.isInstallment
          ? nextInstallmentPay(widget.debt)
          : widget.debt.remaining,
    ),
  );
  late String? account = context.repo.mainAccount?.id;

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final r = context.repo;
    // Bisa sudah berubah dari perangkat lain selama lembar ini terbuka.
    final d = Debt.fromJson(r.live(widget.debt).toJson());
    final v = parseAmount(amount.text).clamp(0, d.remaining);
    if (v <= 0) {
      return toast(context, d.settled ? 'Sudah lunas' : 'Isi jumlahnya');
    }
    d
      ..paid += v
      ..payments = [...d.payments, GoalDeposit(DateTime.now(), v)];
    await r.upsertAll([d, debtPaymentTxn(r, d, v, account)]);
    if (!mounted) return;
    toast(context, d.settled ? 'Lunas' : 'Pembayaran tercatat');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.debt;
    final m = moneyOf(context);
    final due = d.isInstallment ? nextInstallmentDue(d) : d.due;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          d.isInstallment
              ? 'Bayar cicilan ke-${d.paidCount + 1}'
              : 'Bayar utang',
          subtitle: [
            d.person,
            if (due != null) 'jatuh tempo ${fdate(due)}',
          ].join(', '),
        ),
        panelBody([
          moneyField(context, amount, 'Jumlah dibayar'),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            icon: const Icon(PhB.caretDown, size: 16),
            initialValue: account,
            decoration: const InputDecoration(labelText: 'Dari dompet'),
            items: [
              for (final a in context.repo.accounts)
                DropdownMenuItem(value: a.id, child: Text(a.name)),
            ],
            onChanged: (v) => account = v,
          ),
          const SizedBox(height: 12),
          Text(
            'Sisa utang ${m.tight(d.remaining)}. ${!d.isInstallment && loanTxnOf(context.repo, d) != null ? 'Saldo dompetnya berkurang, tetapi tidak dihitung sebagai belanja karena uangnya dulu pinjaman.' : 'Pembayaran dicatat sebagai pengeluaran.'}',
            style: TextStyle(color: context.c.mute, fontSize: 13),
          ),
          const SizedBox(height: 16),
          SheetAction(
            label: 'Bayar',
            icon: PhB.check,
            onPressed: () => once(this, save),
          ),
          Center(
            child: LinkButton(
              'Lihat rincian utang',
              onPressed: () {
                final nav = Navigator.of(context);
                nav.pop();
                showPanel(nav.context, (_) => DebtEditor(existing: d));
              },
            ),
          ),
        ]),
      ],
    );
  }
}

class DebtEditor extends StatefulWidget {
  const DebtEditor({super.key, this.existing});
  final Debt? existing;
  @override
  State<DebtEditor> createState() => _DebtEditorState();
}

class _DebtEditorState extends State<DebtEditor> {
  late final Debt d = widget.existing != null
      ? Debt.fromJson(widget.existing!.toJson())
      : Debt(id: newId(), person: '', amount: 0);
  late final person = TextEditingController(text: d.person);
  late final amount = TextEditingController(text: fmtInput(d.amount));
  late final memo = TextEditingController(text: d.memo);
  late bool tenorOn = d.isInstallment;
  late final tenor = TextEditingController(
    text: d.tenor > 0 ? '${d.tenor}' : '',
  );
  late final inst = TextEditingController(text: fmtInput(d.installment));
  late final principal = TextEditingController(text: fmtInput(d.principal));
  late final payDay = TextEditingController(text: '${d.payDay}');
  late final paidTimes = TextEditingController(
    text: d.isInstallment ? '${d.paidCount}' : '0',
  );

  /// Pembayaran baru di sesi ini, dicatat juga sebagai pengeluaran saat disimpan.
  final pending = <int>[];
  late final int paidBefore;
  bool recordTxn = true;

  /// Uang pinjaman baru ikut mengubah saldo dompet. Null = belum dipilih:
  /// menyala untuk pinjaman hari ini, mati untuk pinjaman lama yang uangnya
  /// sudah tercermin di saldo.
  bool? cash;
  bool get moveCash => cash ?? dayOf(d.startDate) == dayOf(DateTime.now());
  late String? payAccount = context.repo.mainAccount?.id;

  @override
  void initState() {
    super.initState();
    paidBefore = d.paid;
    // Total di bawah cicilan ikut berubah selagi diketik.
    inst.addListener(_typed);
  }

  void _typed() => setState(() {});

  /// Mencatat pembayaran [v]; null = seluruh sisanya.
  void pay([int? v]) => setState(() {
    // Jumlah pinjaman mungkin baru saja diganti di kolomnya.
    if (!tenorOn && !d.isInstallment) {
      final a = parseAmount(amount.text);
      if (a > 0) d.amount = a;
    }
    final x = (v ?? d.remaining).clamp(0, d.remaining);
    if (x <= 0) return;
    d.paid += x;
    d.payments.add(GoalDeposit(DateTime.now(), x));
    pending.add(x);
  });

  /// Menyelaraskan jumlah & pembayaran dari isian tenor.
  void syncTenor() {
    if (!tenorOn) {
      d
        ..tenor = 0
        ..installment = 0;
      return;
    }
    d
      ..tenor = parseAmount(tenor.text)
      ..installment = parseAmount(inst.text)
      ..payDay = parseAmount(payDay.text).clamp(1, 31);
    if (d.isInstallment) {
      d.amount = d.tenor * d.installment;
      if (widget.existing == null || !widget.existing!.isInstallment) {
        final times = parseAmount(paidTimes.text).clamp(0, d.tenor);
        // Utang biasa yang diubah jadi cicilan: yang sudah dibayar tidak hilang.
        if (widget.existing == null || times > 0) {
          d.paid = times * d.installment + pending.fold(0, (a, b) => a + b);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final isNew = widget.existing == null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(isNew ? 'Utang / piutang baru' : d.person),
        panelBody([
          Segmented<DebtKind>(
            segments: const [
              ButtonSegment(value: DebtKind.owe, label: Text('Saya berutang')),
              ButtonSegment(
                value: DebtKind.lend,
                label: Text('Saya meminjamkan'),
              ),
            ],
            selected: {d.kind},
            onSelectionChanged: (s) => setState(() => d.kind = s.first),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: person,
            decoration: const InputDecoration(
              labelText: 'Nama orang / lembaga',
              hintText: 'Contoh: Budi',
            ),
          ),
          const SizedBox(height: 12),
          if (d.kind == DebtKind.owe) ...[
            DropdownButtonFormField<String>(
              isExpanded: true,
              icon: const Icon(PhB.caretDown, size: 16),
              initialValue: loanKindOf(d.loanKind)?.$1 ?? '',
              decoration: const InputDecoration(labelText: 'Jenis utang'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Belum dipilih')),
                for (final (key, label, _) in loanKinds)
                  DropdownMenuItem(value: key, child: Text(label)),
              ],
              onChanged: (v) => d.loanKind = v ?? '',
            ),
            const SizedBox(height: 4),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: tenorOn,
            onChanged: (v) => setState(() => tenorOn = v),
            title: const Text('Cicilan bertenor'),
            subtitle: const Text('Kredit motor, HP, KPR, pinjaman bank'),
          ),
          if (tenorOn) ...[
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: tenor,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      labelText: 'Tenor',
                      suffixText: 'bulan',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: payDay,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Bayar tiap tanggal',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            moneyField(context, inst, 'Cicilan per bulan'),
            const SizedBox(height: 6),
            Builder(
              builder: (context) {
                final t = parseAmount(tenor.text);
                final i = parseAmount(inst.text);
                return Text(
                  t > 0 && i > 0
                      ? 'Total ${m.tight(t * i)} selama $t bulan'
                      : 'Isi tenor dan cicilan per bulan',
                  style: TextStyle(color: context.c.mute, fontSize: 13),
                );
              },
            ),
            const SizedBox(height: 10),
            dateChip(
              context,
              'Mulai kredit',
              d.startDate,
              (v) => setState(() => d.startDate = v ?? d.startDate),
              clearable: false,
            ),
            if (d.kind == DebtKind.owe) ...[
              const SizedBox(height: 10),
              moneyField(
                context,
                principal,
                'Pokok pinjaman (opsional)',
                helper:
                    'Uang yang dipinjam tanpa bunga, untuk sisa utang di SPT',
              ),
            ],
            if (isNew || !widget.existing!.isInstallment) ...[
              const SizedBox(height: 10),
              TextField(
                controller: paidTimes,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Sudah dibayar',
                  suffixText: 'kali',
                  helperText: 'Contoh: sudah jalan 12 dari 36 bulan, isi 12',
                ),
              ),
            ],
          ] else ...[
            moneyField(context, amount, 'Jumlah pinjaman'),
            const SizedBox(height: 12),
            dateChip(
              context,
              'Mulai pinjam',
              d.startDate,
              (v) => setState(() => d.startDate = v ?? d.startDate),
              clearable: false,
            ),
            const SizedBox(height: 4),
            dateChip(
              context,
              'Jatuh tempo',
              d.due,
              (v) => setState(() => d.due = v),
            ),
            if (isNew && context.repo.accounts.isNotEmpty) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: moveCash,
                onChanged: (v) => setState(() => cash = v),
                title: Text(
                  d.kind == DebtKind.owe
                      ? 'Uangnya masuk ke dompet'
                      : 'Uangnya keluar dari dompet',
                ),
                subtitle: Text(
                  d.kind == DebtKind.owe
                      ? 'Saldo bertambah, tidak dihitung sebagai pemasukan. Matikan bila yang diutang barang.'
                      : 'Saldo berkurang, tidak dihitung sebagai belanja.',
                ),
              ),
              if (moveCash)
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  icon: const Icon(PhB.caretDown, size: 16),
                  initialValue: payAccount,
                  decoration: const InputDecoration(labelText: 'Dompet'),
                  items: [
                    for (final a in context.repo.accounts)
                      DropdownMenuItem(value: a.id, child: Text(a.name)),
                  ],
                  onChanged: (v) => payAccount = v,
                ),
            ],
          ],
          const SizedBox(height: 12),
          TextField(
            controller: memo,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Catatan',
              counterText: '',
            ),
          ),
          if (!isNew) ...[
            const SizedBox(height: 12),
            AppCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    children: [
                      Text(
                        'Sudah dibayar ${m.tight(d.paid)}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        'Sisa ${m.tight(d.remaining)}',
                        style: TextStyle(
                          color: context.c.mute,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ProgressBar(
                    value: d.amount == 0 ? 0 : d.paid / d.amount,
                    color: context.c.income,
                  ),
                  if (d.isInstallment) ...[
                    const SizedBox(height: 8),
                    Text(
                      [
                        'Cicilan ${d.paidCount} dari ${d.tenor}',
                        if (nextInstallmentDue(d) != null)
                          'berikutnya ${fdate(nextInstallmentDue(d)!)}',
                        if (installmentEnd(d) != null)
                          'lunas ${bulan[installmentEnd(d)!.month - 1]} ${installmentEnd(d)!.year}',
                      ].join(' · '),
                      style: TextStyle(color: context.c.mute, fontSize: 13),
                    ),
                  ],
                  if (!d.settled) ...[
                    const SizedBox(height: 12),
                    if (d.isInstallment) ...[
                      FilledButton.tonal(
                        onPressed: () => pay(nextInstallmentPay(d)),
                        child: Text(
                          'Bayar cicilan ke-${d.paidCount + 1} (${m.tight(nextInstallmentPay(d))})',
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              final v = await askAmount(
                                context,
                                'Bayar sebagian',
                              );
                              if (v == null || v <= 0) return;
                              pay(v);
                            },
                            child: const Text('Bayar jumlah lain'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: pay,
                            child: const Text('Tandai lunas'),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (pending.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      value: recordTxn,
                      onChanged: (v) => setState(() => recordTxn = v!),
                      title: Text(
                        d.kind == DebtKind.owe
                            ? 'Catat ${m.tight(pending.fold(0, (a, b) => a + b))} ${!tenorOn && loanTxnOf(context.repo, d) != null ? 'keluar dari dompet' : 'sebagai pengeluaran'}'
                            : 'Catat ${m.tight(pending.fold(0, (a, b) => a + b))} masuk ke dompet',
                      ),
                      subtitle: d.kind == DebtKind.lend
                          ? const Text('Tidak dihitung sebagai pemasukan')
                          : null,
                    ),
                    if (recordTxn)
                      DropdownButtonFormField<String>(
                        isExpanded: true,
                        icon: const Icon(PhB.caretDown, size: 16),
                        initialValue: payAccount,
                        decoration: InputDecoration(
                          labelText: d.kind == DebtKind.owe
                              ? 'Dari dompet'
                              : 'Ke dompet',
                        ),
                        items: [
                          for (final a in context.repo.accounts)
                            DropdownMenuItem(value: a.id, child: Text(a.name)),
                        ],
                        onChanged: (v) => payAccount = v,
                      ),
                  ],
                ],
              ),
            ),
          ],
          saveRow(
            context,
            onSave: () async {
              final r = context.repo;
              d
                ..person = person.text.trim()
                ..memo = memo.text.trim();
              if (!tenorOn) d.amount = parseAmount(amount.text);
              if (d.kind == DebtKind.lend) d.loanKind = '';
              syncTenor();
              if (d.person.isEmpty || d.amount <= 0) {
                return toast(context, 'Isi nama dan jumlah');
              }
              d.principal = d.isInstallment && d.kind == DebtKind.owe
                  ? parseAmount(principal.text)
                  : 0;
              if (d.principal > d.amount) {
                return toast(
                  context,
                  'Pokok pinjaman tidak bisa melebihi total cicilan',
                );
              }
              if (!isNew) {
                // Pembayaran yang masuk dari perangkat lain selama lembar ini
                // terbuka tidak boleh hilang.
                final now = r.live(widget.existing!);
                d
                  ..paid += now.paid - paidBefore
                  ..payments = [
                    ...now.payments,
                    for (final p in pending) GoalDeposit(DateTime.now(), p),
                  ];
              }
              d.paid = d.paid.clamp(0, d.amount);
              final out = <Entity>[d];
              if (isNew) {
                if (!d.isInstallment && moveCash && payAccount != null) {
                  out.add(loanTxn(r, d, payAccount));
                }
              } else if (loanTxnOf(r, d) case final t?
                  when t.amount == widget.existing!.amount &&
                      t.amount != d.amount) {
                // Jumlah pinjamannya dibetulkan: uangnya ikut.
                out.add(t..amount = d.amount);
              }
              if (recordTxn && pending.isNotEmpty) {
                for (final p in pending) {
                  out.add(debtPaymentTxn(r, d, p, payAccount));
                }
              }
              await r.upsertAll(out);
              if (context.mounted) Navigator.pop(context);
            },
            onDelete: isNew
                ? null
                : () async {
                    await context.repo.remove(widget.existing!);
                    if (context.mounted) Navigator.pop(context);
                  },
          ),
        ]),
      ],
    );
  }
}

// ================================================================ langganan & tagihan

Future<void> openBills(BuildContext c) =>
    showPanel(c, (_) => const SubsSheet());

/// Satu aturan tagihan atau pemasukan rutin; diketuk untuk mengubahnya.
class RuleRow extends StatelessWidget {
  const RuleRow(this.x, {super.key, this.yearly = false});
  final RecurringRule x;

  /// Tampilkan biaya setahun, bukan nominal sekali bayar.
  final bool yearly;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final move = x.kind == TxKind.transfer;
    final cat = r.category(x.categoryId);
    final money = moneyOf(context)(
      yearly ? monthlyCost(x) * 12 : x.amount,
      sign: x.ask
          ? '±'
          : x.kind == TxKind.income
          ? '+'
          : '',
    );
    return InkWell(
      borderRadius: context.look.small,
      onTap: () => showPanel(context, (_) => RecurringEditor(existing: x)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        child: Row(
          children: [
            IconTile(
              icon: move ? 'swap' : cat?.icon ?? 'receipt',
              color: move ? 0xFF6366F1 : cat?.color ?? 0xFF1C7ED6,
              size: 42,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    x.memo.isNotEmpty
                        ? x.memo
                        : move
                        ? 'Transfer rutin'
                        : (cat?.name ?? 'Tagihan'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (move)
                    Text(
                      '${r.account(x.accountId)?.name ?? '?'} ke '
                      '${r.account(x.toAccountId)?.name ?? '?'}',
                      style: TextStyle(color: context.c.mute, fontSize: 13),
                    ),
                  Text(
                    ruleSchedule(x),
                    style: TextStyle(color: context.c.mute, fontSize: 13),
                  ),
                  if (isBigText(context))
                    Text(
                      money,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: !x.active
                            ? context.c.mute
                            : x.kind == TxKind.income
                            ? context.c.income
                            : context.c.ink,
                        fontFeatures: moneyFeatures,
                      ),
                    ),
                ],
              ),
            ),
            if (!isBigText(context)) ...[
              const SizedBox(width: 12),
              Text(
                money,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: !x.active
                      ? context.c.mute
                      : x.kind == TxKind.income
                      ? context.c.income
                      : context.c.ink,
                  fontFeatures: moneyFeatures,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
