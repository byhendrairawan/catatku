import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/seed.dart' show palette;
import '../../domain/pocket.dart';
import '../widgets/common.dart';
import 'account_editor.dart' show AccountEditor;
import 'form_parts.dart' show choose, panelBody, parseAmount, saveRow;
import 'input_parts.dart' show fmtInput, moneyField;
import 'wallet_sheet.dart' show openWallet;

/// Kantong di dalam satu dompet: saldonya terbagi ke mana saja.
Future<void> openPockets(BuildContext c, Account a) =>
    showPanel(c, (_) => PocketSheet(a.id));

/// Menanyakan kantong di [a]. Hasilnya id kantong, '' untuk kantong utama, dan
/// null bila ditutup saja.
Future<String?> pickPocket(
  BuildContext c,
  String title,
  Account a,
  String? current,
) {
  final r = c.repo;
  final m = moneyOf(c);
  return choose<String>(c, title, [
    ('', '$mainPocket, ${m.tight(mainMoney(r, a))}'),
    for (final p in pocketsOf(a))
      (p.id, '${p.name}, ${m.tight(moneyIn(r, a, p.id))}'),
  ], pocketIn(a, current)?.id ?? '');
}

const _icons = [
  'piggy', 'cart', 'receipt', 'aid', 'plane', 'home', 'edu', 'baby', //
  'gift', 'mosque', 'car', 'invest', 'phone', 'party',
];

/// Warna tetap menurut urutannya, supaya mudah dikenali di batangnya.
int _tone(int i) => palette[const [2, 3, 0, 4, 1, 8, 5, 7][i % 8]];
const _mainTone = 0xFF495057;

/// Bagian-bagian saldo [a]: kantong utama dulu, lalu yang lain.
List<Slice> pocketSlices(Repository r, Account a) => [
  Slice(mainPocket, mainMoney(r, a), _mainTone, icon: 'wallet'),
  for (final (i, p) in pocketsOf(a).indexed)
    Slice(p.name, moneyIn(r, a, p.id), _tone(i), icon: p.icon, id: p.id),
];

/// Kartu di tab Dompet: saldo dompet yang dibagi dan isi tiap kantongnya.
class PocketCards extends StatelessWidget {
  const PocketCards({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final list = [
      for (final a in r.accounts)
        if (pocketsOf(a).isNotEmpty) a,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, a) in list.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          SectionCard(
            key: ValueKey(a.id),
            title: 'Kantong ${a.name}',
            footer: LinkButton(
              'Atur kantong',
              onPressed: () => openPockets(context, a),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                StackedBar(slices: pocketSlices(r, a)),
                const SizedBox(height: 8),
                for (final s in pocketSlices(r, a).take(6)) _MoneyRow(s),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Nama kantong dan isinya, dengan target bila ada.
class _MoneyRow extends StatelessWidget {
  const _MoneyRow(this.slice, {super.key, this.target = 0, this.onTap});
  final Slice slice;
  final int target;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final c = context.c;
    final amount = Text(
      m(slice.value),
      style: TextStyle(
        fontWeight: FontWeight.w600,
        color: slice.value < 0 ? c.expense : c.ink,
        fontFeatures: moneyFeatures,
      ),
    );
    final big = isBigText(context);
    return InkWell(
      onTap: onTap,
      borderRadius: context.look.small,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            IconTile(icon: slice.icon, color: slice.color, size: 36),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    slice.label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  if (big) FittedBox(fit: BoxFit.scaleDown, child: amount),
                  if (target > 0) ...[
                    const SizedBox(height: 6),
                    ProgressBar(
                      value: (slice.value / target).clamp(0.0, 1.0),
                      color: c.income,
                      height: 6,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      slice.value >= target
                          ? 'Target ${m.tight(target)} tercapai'
                          : 'Kurang ${m.tight(target - slice.value)} dari target ${m.tight(target)}',
                      style: TextStyle(color: c.mute, fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
            if (!big) ...[const SizedBox(width: 12), amount],
            if (onTap != null) ...[
              const SizedBox(width: 6),
              Icon(PhB.caretRight, size: 14, color: c.faint),
            ],
          ],
        ),
      ),
    );
  }
}

class PocketSheet extends StatelessWidget {
  const PocketSheet(this.id, {super.key});
  final String id;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final a = r.account(id);
    if (a == null || a.deleted) return const SizedBox(height: 80);
    final m = moneyOf(context);
    final c = context.c;
    final pockets = pocketsOf(a);
    final slices = pocketSlices(r, a);
    final main = slices.first.value;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          a.name,
          subtitle: 'Saldo ${m.tight(r.balanceOf(a))}',
          trailing: IconButton(
            tooltip: 'Ubah dompet',
            onPressed: () =>
                showPanel(context, (_) => AccountEditor(existing: a)),
            icon: Icon(PhR.pencilSimple, color: c.mute),
          ),
        ),
        panelBody([
          if (pockets.isEmpty)
            const EmptyState(
              icon: 'piggy',
              title: 'Saldonya belum dibagi',
              subtitle: 'Misalnya kantong Belanja, Tagihan, dan Dana darurat, seperti di aplikasi banknya',
            )
          else ...[
            StackedBar(slices: slices),
            const SizedBox(height: 8),
            for (final (i, s) in slices.indexed)
              _MoneyRow(
                s,
                key: ValueKey(s.id ?? ''),
                target: i == 0 ? 0 : pockets[i - 1].target,
                onTap: i == 0
                    ? null
                    : () => showPanel(
                        context,
                        (_) => PocketEditor(a, existing: pockets[i - 1]),
                        maxWidth: 520,
                      ),
              ),
            if (main < 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Isi kantong melebihi saldo dompet ${m.tight(-main)}. Kurangi isi salah satu kantong, atau cek catatan yang belum masuk.',
                  style: TextStyle(color: c.expense, fontSize: 13),
                ),
              ),
            const SizedBox(height: 12),
            SheetAction(
              label: 'Pindahkan uang',
              icon: PhB.arrowsLeftRight,
              onPressed: () =>
                  showPanel(context, (_) => PocketMoveSheet(a), maxWidth: 520),
            ),
          ],
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () =>
                showPanel(context, (_) => PocketEditor(a), maxWidth: 520),
            icon: const Icon(PhB.plus, size: 18),
            label: const Text('Kantong baru'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => openWallet(context, a),
            icon: const Icon(PhB.scales, size: 18),
            label: const Text('Riwayat dan cocokkan saldo'),
          ),
          if (pockets.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Saat mencatat dari dompet ini, kantongnya bisa dipilih. Yang tidak dipilih masuk kantong utama.',
              style: TextStyle(color: c.mute, fontSize: 13),
            ),
          ],
        ]),
      ],
    );
  }
}

class PocketEditor extends StatefulWidget {
  const PocketEditor(this.account, {super.key, this.existing});
  final Account account;
  final Pocket? existing;
  @override
  State<PocketEditor> createState() => _PocketEditorState();
}

class _PocketEditorState extends State<PocketEditor> {
  late final name = TextEditingController(text: widget.existing?.name);
  late final target = TextEditingController(
    text: fmtInput(widget.existing?.target ?? 0),
  );
  final money = TextEditingController();
  late String icon = widget.existing?.icon ?? 'piggy';
  int _opened = 0;
  bool _filled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final r = context.repo;
    if (widget.existing case final p?) {
      _opened = moneyIn(r, r.live(widget.account), p.id);
    }
    money.text = fmtInput(_opened < 0 ? 0 : _opened);
  }

  @override
  void dispose() {
    name.dispose();
    target.dispose();
    money.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final r = context.repo;
    final m = moneyOf(context);
    final n = name.text.trim();
    if (n.isEmpty) return toast(context, 'Isi nama kantong');
    final a = r.live(widget.account);
    final old = widget.existing;
    if (pocketsOf(
      a,
    ).any((p) => p.id != old?.id && p.name.toLowerCase() == n.toLowerCase())) {
      return toast(context, 'Kantong $n sudah ada');
    }
    final now = old == null ? 0 : moneyIn(r, a, old.id);
    // Isian yang tidak disentuh tidak mengubah isinya, termasuk yang minus.
    final typed = parseAmount(money.text);
    final want = typed == (_opened < 0 ? 0 : _opened) ? now : typed;
    final free = mainMoney(r, a);
    if (want > now && want - now > free) {
      return toast(
        context,
        '$mainPocket tinggal ${m.tight(free < 0 ? 0 : free)}, tidak cukup untuk ditambahkan',
      );
    }
    await savePocket(
      r,
      a,
      Pocket(
        id: old?.id ?? newId(),
        name: n,
        icon: icon,
        target: parseAmount(target.text),
      ),
      want,
    );
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final a = r.live(widget.account);
    final free = mainMoney(r, a);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          widget.existing == null ? 'Kantong baru' : 'Ubah kantong',
          subtitle: 'Di ${a.name}',
        ),
        panelBody([
          TextField(
            controller: name,
            maxLength: 30,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Nama kantong',
              hintText: 'Contoh: Dana darurat',
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          moneyField(
            context,
            money,
            'Isinya sekarang',
            helper:
                'Diambil dari kantong utama, yang berisi ${m.tight(free)}. Saldo dompet tidak berubah.',
          ),
          const SizedBox(height: 10),
          moneyField(context, target, 'Target (boleh kosong)'),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in _icons)
                Semantics(
                  button: true,
                  selected: k == icon,
                  label: 'Ikon $k',
                  child: InkWell(
                    borderRadius: context.look.small,
                    onTap: () => setState(() => icon = k),
                    child: IconTile(
                      icon: k,
                      color: palette[2],
                      size: 44,
                      filled: k == icon,
                    ),
                  ),
                ),
            ],
          ),
          saveRow(
            context,
            onSave: save,
            onDelete: widget.existing == null
                ? null
                : () async {
                    final p = widget.existing!;
                    await removePocket(r, a, p.id);
                    if (!context.mounted) return;
                    toast(context, 'Isi ${p.name} kembali ke kantong utama');
                    Navigator.pop(context);
                  },
          ),
        ]),
      ],
    );
  }
}

/// Memindahkan uang antar kantong di satu dompet.
class PocketMoveSheet extends StatefulWidget {
  const PocketMoveSheet(this.account, {super.key});
  final Account account;
  @override
  State<PocketMoveSheet> createState() => _PocketMoveSheetState();
}

class _PocketMoveSheetState extends State<PocketMoveSheet> {
  final amount = TextEditingController();

  /// '' = kantong utama.
  String from = '';
  late String to = pocketsOf(widget.account).firstOrNull?.id ?? '';

  static String? _id(String v) => v.isEmpty ? null : v;

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final r = context.repo;
    final a = r.live(widget.account);
    if (from == to) return toast(context, 'Pilih dua kantong yang berbeda');
    final v = parseAmount(amount.text);
    if (v <= 0) return toast(context, 'Isi jumlahnya');
    // Kantongnya bisa sudah dihapus dari perangkat lain.
    for (final id in [from, to]) {
      if (id.isNotEmpty && pocketIn(a, id) == null) {
        return toast(context, 'Kantongnya sudah tidak ada');
      }
    }
    final have = moneyIn(r, a, _id(from));
    if (v > have) {
      return toast(
        context,
        'Isinya tinggal ${moneyOf(context)(have < 0 ? 0 : have)}',
      );
    }
    await movePocket(r, a, _id(from), _id(to), v);
    if (!mounted) return;
    toast(context, 'Uang dipindahkan');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final a = r.live(widget.account);
    final ids = ['', for (final p in pocketsOf(a)) p.id];
    Widget pick(
      String label,
      String value,
      ValueChanged<String> on,
    ) => DropdownButtonFormField<String>(
      isExpanded: true,
      icon: const Icon(PhB.caretDown, size: 16),
      initialValue: ids.contains(value) ? value : '',
      decoration: InputDecoration(labelText: label),
      items: [
        for (final id in ids)
          DropdownMenuItem(
            value: id,
            child: Text(
              '${pocketIn(a, id)?.name ?? mainPocket}, ${m.tight(moneyIn(r, a, _id(id)))}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (v) => setState(() => on(v ?? '')),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          'Pindahkan uang',
          subtitle: 'Antar kantong di ${a.name}, saldonya tetap',
        ),
        panelBody([
          pick('Dari', from, (v) => from = v),
          const SizedBox(height: 10),
          pick('Ke', to, (v) => to = v),
          const SizedBox(height: 10),
          moneyField(context, amount, 'Jumlah'),
          const SizedBox(height: 16),
          SheetAction(
            label: 'Pindahkan',
            icon: PhB.check,
            onPressed: () => once(this, save),
          ),
        ]),
      ],
    );
  }
}
