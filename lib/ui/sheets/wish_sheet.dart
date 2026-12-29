import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show newId;
import '../../domain/quick_entry.dart' show parseQuick;
import '../../domain/month.dart';
import '../../domain/reflect.dart';
import '../../domain/wish.dart';
import '../widgets/common.dart';
import 'txn_sheets.dart' show chooseAccount;
import 'form_parts.dart' show panelBody, parseAmount, saveRow;
import 'goal_sheets.dart' show GoalEditor;
import 'input_parts.dart' show fmtInput, moneyField;

/// Daftar keinginan: tahan dulu beberapa hari, baru putuskan.
Future<void> openWishes(BuildContext c) =>
    showPanel(c, (_) => const WishSheet());

class WishSheet extends StatelessWidget {
  const WishSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final now = DateTime.now();
    final open = [
      for (final w in r.wishes)
        if (w.status == WishStatus.waiting) w,
    ]..sort((a, b) => a.readyAt.compareTo(b.readyAt));
    final done = [
      for (final w in r.wishes)
        if (w.status != WishStatus.waiting) w,
    ];
    final saved = wishSaved(done);
    final safe = open.isEmpty ? 0 : currentMonthInsight(r, now).safePerDay;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Daftar keinginan',
          subtitle: 'Tahan dulu beberapa hari, baru putuskan',
        ),
        panelBody([
          if (saved > 0) ...[
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 16, 8),
              decoration: BoxDecoration(
                color: context.c.brandSoft,
                borderRadius: context.look.small,
              ),
              child: Row(
                children: [
                  const Mascot(mood: Mood.coin, size: 56),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '${m.tight(saved)} tidak jadi keluar karena kamu tahan dulu',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (r.wishes.isEmpty)
            const EmptyState(
              icon: 'bag',
              mood: Mood.think,
              title: 'Lagi pengin sesuatu?',
              subtitle: 'Tulis di sini dulu. Kalau masih pengin setelah beberapa hari, baru beli',
            ),
          for (final w in open) ...[
            _WishCard(w, safe: safe, now: now),
            const SizedBox(height: 12),
          ],
          FilledButton.icon(
            onPressed: () => showPanel(context, (_) => const WishEditor()),
            icon: const Icon(PhB.plus, size: 18),
            label: const Text('Tambah keinginan'),
          ),
          if (done.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('Sudah diputuskan', style: context.heading),
            for (final w in done)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: IconTile(
                  icon: _iconOf(context, w),
                  color: _colorOf(context, w),
                  size: 40,
                ),
                title: Text(
                  w.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${m.tight(w.price)} · ${w.status == WishStatus.bought ? 'dibeli' : 'tidak jadi'} ${fshort(w.decidedAt ?? w.createdAt)}',
                ),
                onTap: () => showPanel(context, (_) => WishEditor(existing: w)),
              ),
          ],
        ]),
      ],
    );
  }
}

String _iconOf(BuildContext c, Wish w) =>
    c.repo.category(w.categoryId)?.icon ?? 'bag';
int _colorOf(BuildContext c, Wish w) =>
    c.repo.category(w.categoryId)?.color ?? 0xFFE64980;

class _WishCard extends StatelessWidget {
  const _WishCard(this.w, {required this.safe, required this.now});
  final Wish w;
  final int safe;
  final DateTime now;

  Future<void> _decide(BuildContext context, WishStatus s) async {
    w
      ..status = s
      ..decidedAt = DateTime.now();
    await context.repo.upsert(w);
  }

  Future<void> _buy(BuildContext context) async {
    final r = context.repo;
    final acc = await chooseAccount(context, 'Bayar dari', r.accounts);
    if (acc == null || !context.mounted) return;
    w
      ..status = WishStatus.bought
      ..decidedAt = DateTime.now();
    await r.upsertAll([
      w,
      Txn(
        id: newId(),
        bookId: r.defaultBookId,
        kind: TxKind.expense,
        amount: w.price,
        categoryId:
            (r.liveCategory(w.categoryId) ?? r.fallbackCategory(TxKind.expense))
                ?.id,
        accountId: acc.id,
        occurredAt: DateTime.now(),
        memo: w.name,
      ),
    ]);
    if (context.mounted) toast(context, 'Dibeli dan tercatat dari ${acc.name}');
  }

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final c = context.c;
    final left = wishDaysLeft(w, now);
    final days = wishInDays(w.price, safe);
    final work = workPrice(context.repo, w.price, now);
    return AppCard(
      padding: const EdgeInsets.all(16),
      onTap: () => showPanel(context, (_) => WishEditor(existing: w)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              IconTile(
                icon: _iconOf(context, w),
                color: _colorOf(context, w),
                size: 44,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      w.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      m(w.price),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                        fontFeatures: moneyFeatures,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (left > 0) ...[
            ProgressBar(
              value: w.waitDays <= 0 ? 1 : 1 - left / w.waitDays,
              color: c.brand,
              height: 6,
            ),
            const SizedBox(height: 8),
          ],
          Text(
            [
              left > 0
                  ? 'Tahan $left hari lagi'
                  : 'Waktunya memutuskan, masih pengin?',
              ?work,
              if (work == null && days != null && days <= 365)
                'setara $days hari jatah belanja',
            ].join(' · '),
            style: TextStyle(color: c.mute, fontSize: 13),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (left == 0)
                FilledButton(
                  onPressed: () => once(w.id, () => _buy(context)),
                  child: const Text('Beli'),
                ),
              OutlinedButton(
                onPressed: () => once(w.id, () async {
                  await _decide(context, WishStatus.skipped);
                  if (context.mounted) {
                    toast(context, 'Hemat ${m.tight(w.price)}');
                  }
                }),
                child: const Text('Tidak jadi'),
              ),
              TextButton(
                onPressed: () => showPanel(
                  context,
                  (_) => GoalEditor(name: w.name, target: w.price),
                ),
                child: const Text('Nabung dulu'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class WishEditor extends StatefulWidget {
  const WishEditor({super.key, this.existing});
  final Wish? existing;
  @override
  State<WishEditor> createState() => _WishEditorState();
}

class _WishEditorState extends State<WishEditor> {
  late final Wish w = widget.existing != null
      ? Wish.fromJson(widget.existing!.toJson())
      : Wish(id: newId(), name: '', price: 0);

  /// Isi saat lembar dibuka, untuk tahu apa saja yang diubah di sini.
  late final Json? opened = widget.existing?.toJson();
  late final name = TextEditingController(text: w.name);
  late final price = TextEditingController(text: fmtInput(w.price));

  @override
  void initState() {
    super.initState();
    opened;
  }

  @override
  void dispose() {
    name.dispose();
    price.dispose();
    super.dispose();
  }

  Future<void> save() => once(this, _save);

  Future<void> _save() async {
    final r = context.repo;
    w
      ..name = name.text.trim()
      ..price = parseAmount(price.text);
    if (w.name.isEmpty || w.price <= 0) {
      return toast(context, 'Isi nama barang dan harganya');
    }
    final guess = parseQuick('${w.name} 1', r.categories);
    if (guess?.kind == TxKind.expense) w.categoryId = guess?.categoryId;
    final base = opened;
    await r.upsert(
      base == null
          ? w
          : Wish.fromJson(
              mergeEdits(base, w.toJson(), r.live(widget.existing!).toJson()),
            ),
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(
        widget.existing == null ? 'Keinginan baru' : 'Ubah keinginan',
      ),
      panelBody([
        TextField(
          controller: name,
          maxLength: 60,
          autofocus: widget.existing == null,
          decoration: const InputDecoration(
            labelText: 'Mau beli apa',
            hintText: 'Contoh: Sepatu lari',
            counterText: '',
          ),
        ),
        const SizedBox(height: 12),
        moneyField(context, price, 'Harga'),
        const SizedBox(height: 16),
        Text(
          'Tahan berapa lama',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 4),
        Segmented<int>(
          segments: const [
            ButtonSegment(value: 1, label: Text('1 hari')),
            ButtonSegment(value: 7, label: Text('7 hari')),
            ButtonSegment(value: 30, label: Text('30 hari')),
          ],
          selected: {w.waitDays},
          onSelectionChanged: (v) => setState(() => w.waitDays = v.first),
        ),
        if (w.status != WishStatus.waiting) ...[
          const SizedBox(height: 8),
          LinkRow(
            child: LinkButton(
              'Tahan lagi',
              icon: PhB.arrowsClockwise,
              onPressed: () {
                w
                  ..status = WishStatus.waiting
                  ..decidedAt = null
                  ..createdAt = DateTime.now();
                save();
              },
            ),
          ),
        ],
        saveRow(
          context,
          onSave: save,
          onDelete: widget.existing == null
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
