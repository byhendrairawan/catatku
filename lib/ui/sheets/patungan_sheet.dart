import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/patungan_ops.dart';
import '../../domain/extras.dart' show parseQuick;
import '../../domain/patungan.dart';
import '../widgets/common.dart';
import 'extras.dart' show chooseAccount;
import 'managers.dart' show panelBody, parseAmount;
import 'plans.dart' show moneyField;

/// Patungan: bagi tagihan bersama, kirim rinciannya, dan catat yang ditalangi.
Future<void> openPatungan(BuildContext c) =>
    showPanel(c, (_) => const PatunganSheet());

class PatunganSheet extends StatefulWidget {
  const PatunganSheet({super.key});
  @override
  State<PatunganSheet> createState() => _PatunganSheetState();
}

class _PatunganSheetState extends State<PatunganSheet> {
  final title = TextEditingController();
  final total = TextEditingController();
  final extra = TextEditingController();
  final discount = TextEditingController();
  final friend = TextEditingController();
  final friendFocus = FocusNode();
  final payTo = TextEditingController();
  final people = ['Aku'];
  final orders = [TextEditingController()];
  bool even = true, busy = false;

  @override
  void dispose() {
    for (final c in [title, total, extra, discount, friend, payTo, ...orders]) {
      c.dispose();
    }
    friendFocus.dispose();
    super.dispose();
  }

  /// Bisa beberapa nama sekaligus: "Raka, Dewi, Budi".
  void addFriend() {
    final names = friend.text
        .split(',')
        .map((x) => x.trim())
        .where((x) => x.isNotEmpty)
        .toList();
    if (names.isEmpty) return;
    final fit = names.take(30 - people.length).toList();
    setState(() {
      for (final n in fit) {
        people.add(n);
        orders.add(TextEditingController());
      }
      friend.text = names.skip(fit.length).join(', ');
    });
    if (fit.length < names.length) toast(context, 'Paling banyak 30 orang');
    friendFocus.requestFocus();
  }

  Patungan get plan => Patungan(
    people: people,
    even: even,
    total: parseAmount(total.text),
    orders: [for (final o in orders) parseAmount(o.text)],
    extra: parseAmount(extra.text),
    discount: parseAmount(discount.text),
  );

  Future<void> copy(Patungan p) async {
    await Clipboard.setData(
      ClipboardData(
        text: patunganText(
          p,
          title.text,
          // Teman perlu angkanya, jadi tetap tampil walau nominal disembunyikan.
          moneyOf(context).plain,
          payTo: payTo.text,
        ),
      ),
    );
    if (mounted) toast(context, 'Rincian disalin, tinggal tempel di grup');
  }

  Future<void> save(Patungan p) => once(this, () => _save(p));

  Future<void> _save(Patungan p) async {
    final r = context.repo;
    final acc = await chooseAccount(context, 'Ditalangi dari', r.accounts);
    if (acc == null || !mounted) return;
    setState(() => busy = true);
    final guess = parseQuick('${title.text} 1', r.categories);
    await savePatungan(
      r,
      p,
      title: title.text,
      accountId: acc.id,
      categoryId: guess?.kind == TxKind.expense && guess?.categoryId != null
          ? guess!.categoryId
          : (r.byPath(TxKind.expense, 'Makanan') ??
                    r.fallbackCategory(TxKind.expense))
                ?.id,
    );
    if (!mounted) return;
    toast(context, 'Tercatat. Bagian teman menunggu diganti di Reimburse');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final c = context.c;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Patungan',
          subtitle: 'Bagi tagihan, kirim rinciannya ke teman',
        ),
        panelBody([
          TextField(
            controller: title,
            maxLength: 60,
            decoration: const InputDecoration(
              labelText: 'Untuk apa',
              hintText: 'Contoh: Makan malam ulang tahun',
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          Segmented<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('Bagi rata')),
              ButtonSegment(value: false, label: Text('Sesuai pesanan')),
            ],
            selected: {even},
            onSelectionChanged: (v) => setState(() => even = v.first),
          ),
          const SizedBox(height: 12),
          if (even)
            moneyField(context, total, 'Total tagihan')
          else
            Row(
              children: [
                Expanded(child: moneyField(context, extra, 'Pajak & layanan')),
                const SizedBox(width: 12),
                Expanded(child: moneyField(context, discount, 'Diskon')),
              ],
            ),
          const SizedBox(height: 16),
          Text('Siapa saja', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final (i, n) in people.indexed)
            Padding(
              key: ObjectKey(orders[i]),
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  _Face(n, i),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          n,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        ListenableBuilder(
                          listenable: Listenable.merge([
                            total,
                            extra,
                            discount,
                            ...orders,
                          ]),
                          builder: (context, _) => Text(
                            m(plan.shares[i]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: c.mute,
                              fontSize: 13,
                              fontFeatures: moneyFeatures,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!even) ...[
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 144,
                      child: moneyField(context, orders[i], 'Pesanan'),
                    ),
                  ],
                  if (i > 0)
                    IconButton(
                      tooltip: 'Hapus $n',
                      icon: Icon(PhB.x, size: 16, color: c.mute),
                      onPressed: () => setState(() {
                        people.removeAt(i);
                        orders.removeAt(i);
                      }),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: friend,
            focusNode: friendFocus,
            maxLength: 200,
            textCapitalization: TextCapitalization.words,
            onSubmitted: (_) => addFriend(),
            decoration: InputDecoration(
              labelText: 'Tambah teman',
              hintText: 'Raka, Dewi, Budi',
              counterText: '',
              suffixIcon: IconButton(
                tooltip: 'Tambah',
                icon: const Icon(PhB.plus, size: 18),
                onPressed: addFriend,
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: payTo,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Transfer ke (opsional)',
              hintText: 'Contoh: GoPay 0812 atau BCA 123',
              counterText: '',
            ),
          ),
          const SizedBox(height: 16),
          ListenableBuilder(
            listenable: Listenable.merge([total, extra, discount, ...orders]),
            builder: (context, _) {
              final p = plan;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton.icon(
                    onPressed: p.ready && !busy ? () => save(p) : null,
                    icon: const Icon(PhB.check, size: 18),
                    label: const Text('Aku yang talangi, catat'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: p.ready ? () => copy(p) : null,
                    icon: const Icon(PhR.copy, size: 18),
                    label: const Text('Salin rincian'),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    p.ready
                        ? 'Hanya bagianmu, ${m(p.shares.first)}, yang dihitung sebagai belanja. Sisanya menunggu diganti.'
                        : 'Isi tagihan dan tambah minimal satu teman.',
                    style: TextStyle(color: c.mute, fontSize: 13),
                  ),
                ],
              );
            },
          ),
        ]),
      ],
    );
  }
}

class _Face extends StatelessWidget {
  const _Face(this.name, this.index);
  final String name;
  final int index;
  static const _colors = [
    0xFF0CA678,
    0xFF1C7ED6,
    0xFFE8590C,
    0xFF7048E8,
    0xFFE64980,
    0xFFF59F00,
  ];
  @override
  Widget build(BuildContext context) {
    final dark = context.c.dark;
    final col = _colors[index % _colors.length];
    return ExcludeSemantics(
      child: CircleAvatar(
        radius: 20,
        backgroundColor: tintOf(col, dark: dark),
        child: Text(
          name.characters.first.toUpperCase(),
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: toneOf(col, dark: dark),
          ),
        ),
      ),
    );
  }
}
