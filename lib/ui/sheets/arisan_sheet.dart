import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show newId, tArisans;
import '../../domain/arisan.dart';
import '../widgets/common.dart';
import '../widgets/fx.dart' show showCelebration;
import 'txn_sheets.dart' show chooseAccount;
import 'form_parts.dart' show panelBody, parseAmount, saveRow;
import 'input_parts.dart' show dateChip, fmtInput, moneyField;

/// Arisan: anggota, kocokan, iuran, dan giliran.
Future<void> openArisans(BuildContext c) =>
    showPanel(c, (_) => const ArisanList());

class ArisanList extends StatelessWidget {
  const ArisanList({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Arisan',
          subtitle: 'Kocok, catat iuran, lihat giliran',
        ),
        panelBody([
          if (r.arisans.isEmpty)
            const EmptyState(
              icon: 'arisan',
              title: 'Belum ada arisan',
              subtitle: 'Tulis anggotanya sekali, sisanya tinggal kocok',
            ),
          for (final a in r.arisans) ...[
            AppCard(
              padding: const EdgeInsets.all(16),
              onTap: () => showPanel(context, (_) => ArisanDetail(a.id)),
              child: Row(
                children: [
                  const IconTile(icon: 'arisan', color: 0xFFAE3EC9, size: 44),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '${m.tight(a.amount)} · ${a.members.length} orang',
                          style: TextStyle(color: context.c.mute, fontSize: 13),
                        ),
                        const SizedBox(height: 8),
                        ProgressBar(
                          value: a.winners.length / a.members.length,
                          color: context.c.brand,
                          height: 6,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          a.done
                              ? 'Sudah selesai'
                              : 'Kocokan berikutnya ${fshort(arisanDate(a, a.winners.length))}',
                          style: TextStyle(color: context.c.mute, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          FilledButton.icon(
            onPressed: () => showPanel(context, (_) => const ArisanEditor()),
            icon: const Icon(PhB.plus, size: 18),
            label: const Text('Arisan baru'),
          ),
        ]),
      ],
    );
  }
}

class ArisanDetail extends StatelessWidget {
  const ArisanDetail(this.id, {super.key});
  final String id;

  Future<void> _draw(BuildContext context, Arisan a) async {
    final w = drawArisan(a);
    if (w == null) return;
    a.winners = [...a.winners, w];
    await context.repo.upsert(a);
    if (!context.mounted) return;
    showCelebration(
      context,
      w == 0 ? 'Kamu yang dapat!' : '${a.members[w]} yang dapat!',
      subtitle: 'Putaran ${a.winners.length} arisan ${a.name}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final a = r.byId(tArisans, id) as Arisan?;
    if (a == null || a.deleted) return const SizedBox(height: 80);
    final m = moneyOf(context);
    final c = context.c;
    final paid = arisanPaid(r, a);
    final next = [
      for (var i = 0; i < a.members.length; i++)
        if (!paid.contains(i)) i,
    ].firstOrNull;
    final won = a.winners.contains(0);
    final cashed = arisanCashed(r, a);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          a.name,
          subtitle: 'Iuran ${m.tight(a.amount)}, dapat ${m.tight(a.pot)}',
          trailing: IconButton(
            tooltip: 'Ubah',
            onPressed: () =>
                showPanel(context, (_) => ArisanEditor(existing: a)),
            icon: Icon(PhR.pencilSimple, color: c.mute),
          ),
        ),
        panelBody([
          if (!a.done)
            FilledButton.icon(
              onPressed: () => once(context, () => _draw(context, a)),
              icon: const Icon(PhB.arrowsClockwise, size: 18),
              label: Text('Kocok putaran ${a.winners.length + 1}'),
            ),
          if (won && !cashed) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => once(context, () async {
                final acc = await chooseAccount(
                  context,
                  'Uang arisan masuk ke',
                  r.accounts,
                );
                if (acc == null || !context.mounted) return;
                await cashArisan(r, a, acc.id);
                if (context.mounted) {
                  toast(context, '${m.tight(a.pot)} masuk ke ${acc.name}');
                }
              }),
              icon: const Icon(PhB.arrowDownLeft, size: 18),
              label: const Text('Catat uang yang kudapat'),
            ),
          ],
          if (next != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => once(context, () async {
                final acc = await chooseAccount(
                  context,
                  'Bayar iuran dari',
                  r.accounts,
                );
                if (acc == null || !context.mounted) return;
                await payArisan(r, a, next, acc.id);
                if (context.mounted) {
                  toast(context, 'Iuran putaran ${next + 1} dicatat');
                }
              }),
              icon: const Icon(PhB.arrowUpRight, size: 18),
              label: Text('Bayar iuran putaran ${next + 1}'),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'Iuranku ${paid.length} dari ${a.members.length} putaran',
            style: TextStyle(color: c.mute, fontSize: 13),
          ),
          const SizedBox(height: 8),
          ProgressBar(
            value: paid.length / a.members.length,
            color: c.brand,
            height: 6,
          ),
          const SizedBox(height: 16),
          Text('Giliran', style: Theme.of(context).textTheme.titleSmall),
          for (var i = 0; i < a.members.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: i < a.winners.length
                        ? c.brandSoft
                        : c.soft,
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: i < a.winners.length ? c.brand : c.mute,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      i < a.winners.length
                          ? a.members[a.winners[i]]
                          : 'Belum dikocok',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: i < a.winners.length
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: i < a.winners.length ? c.ink : c.mute,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    fdate(arisanDate(a, i)),
                    style: TextStyle(color: c.mute, fontSize: 13),
                  ),
                ],
              ),
            ),
          if (!a.done && a.winners.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Belum dapat: ${[for (final i in arisanPool(a)) a.members[i]].join(', ')}',
              style: TextStyle(color: c.mute, fontSize: 13),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              LinkButton(
                'Salin untuk grup',
                icon: PhR.copy,
                onPressed: () async {
                  await Clipboard.setData(
                    ClipboardData(text: arisanText(a, m.plain, fdate)),
                  );
                  if (context.mounted) {
                    toast(context, 'Daftar giliran disalin');
                  }
                },
              ),
              // Uang yang sudah dicatat harus dihapus dulu dari Riwayat.
              if (a.winners.isNotEmpty && !(cashed && a.winners.last == 0))
                LinkButton(
                  'Batalkan kocokan terakhir',
                  icon: PhB.arrowsClockwise,
                  onPressed: () {
                    a.winners = a.winners.sublist(0, a.winners.length - 1);
                    r.upsert(a);
                  },
                ),
            ],
          ),
        ]),
      ],
    );
  }
}

class ArisanEditor extends StatefulWidget {
  const ArisanEditor({super.key, this.existing});
  final Arisan? existing;
  @override
  State<ArisanEditor> createState() => _ArisanEditorState();
}

class _ArisanEditorState extends State<ArisanEditor> {
  late final Arisan a = widget.existing != null
      ? Arisan.fromJson(widget.existing!.toJson())
      : Arisan(id: newId(), name: '', amount: 0);
  late final name = TextEditingController(text: a.name);
  late final amount = TextEditingController(text: fmtInput(a.amount));
  final friend = TextEditingController();
  final focus = FocusNode();

  @override
  void dispose() {
    name.dispose();
    amount.dispose();
    friend.dispose();
    focus.dispose();
    super.dispose();
  }

  void add() {
    final names = friend.text
        .split(RegExp(r'[,\n]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);
    if (names.isEmpty) return;
    if (a.members.length + names.length > 100) {
      return toast(context, 'Satu arisan paling banyak 100 anggota');
    }
    setState(() {
      a.members = [...a.members, ...names];
      friend.clear();
    });
    focus.requestFocus();
  }

  Future<void> save() async {
    add();
    a
      ..name = name.text.trim()
      ..amount = parseAmount(amount.text);
    if (a.name.isEmpty || a.amount <= 0) {
      return toast(context, 'Isi nama arisan dan iurannya');
    }
    if (a.members.length < 2) {
      return toast(context, 'Tambah minimal satu anggota lain');
    }
    if (friend.text.trim().isNotEmpty) return;
    final r = context.repo;
    // Kocokan dari perangkat lain selagi diubah tidak boleh hilang.
    if (r.byId(tArisans, a.id) case final Arisan now
        when now.winners.isNotEmpty) {
      a
        ..members = now.members
        ..winners = now.winners;
    }
    await r.upsert(a);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    // Setelah kocokan pertama, menambah atau menghapus anggota mengubah uang
    // yang sudah dibagikan.
    final locked = a.winners.isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(widget.existing == null ? 'Arisan baru' : 'Ubah arisan'),
        panelBody([
          TextField(
            controller: name,
            maxLength: 60,
            decoration: const InputDecoration(
              labelText: 'Nama arisan',
              hintText: 'Contoh: RT 05, keluarga, kantor',
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          moneyField(context, amount, 'Iuran per orang'),
          const SizedBox(height: 12),
          Segmented<(Frequency, int)>(
            segments: const [
              ButtonSegment(
                value: (Frequency.week, 1),
                label: Text('Mingguan'),
              ),
              ButtonSegment(
                value: (Frequency.week, 2),
                label: Text('2 minggu'),
              ),
              ButtonSegment(
                value: (Frequency.month, 1),
                label: Text('Bulanan'),
              ),
            ],
            selected: {(a.frequency, a.every)},
            onSelectionChanged: (v) => setState(() {
              a
                ..frequency = v.first.$1
                ..every = v.first.$2;
            }),
          ),
          const SizedBox(height: 8),
          dateChip(
            context,
            'Kocokan pertama',
            a.startDate,
            (d) => setState(() => a.startDate = d ?? a.startDate),
            clearable: false,
          ),
          const SizedBox(height: 12),
          Text(
            'Anggota (${a.members.length})',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final (i, n) in a.members.indexed)
                InputChip(
                  label: Text(n, overflow: TextOverflow.ellipsis),
                  deleteButtonTooltipMessage: 'Hapus $n',
                  onDeleted: i == 0 || locked
                      ? null
                      : () => setState(
                          () => a.members = [...a.members]..removeAt(i),
                        ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (locked)
            Text(
              'Anggota tidak bisa diubah karena kocokan sudah berjalan.',
              style: TextStyle(color: context.c.mute, fontSize: 13),
            )
          else
            TextField(
              controller: friend,
              focusNode: focus,
              maxLength: 400,
              textCapitalization: TextCapitalization.words,
              onSubmitted: (_) => add(),
              decoration: InputDecoration(
                labelText: 'Tambah anggota',
                hintText: 'Bu Sri, Pak Budi, Dewi',
                counterText: '',
                suffixIcon: IconButton(
                  tooltip: 'Tambah',
                  icon: const Icon(PhB.plus, size: 18),
                  onPressed: add,
                ),
              ),
            ),
          saveRow(
            context,
            onSave: save,
            onDelete: widget.existing == null
                ? null
                : () async {
                    await context.repo.remove(widget.existing!);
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
}
