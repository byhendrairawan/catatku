/// Aturan otomatis: daftar dan penyuntingnya.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show Repository, newId;
import '../../domain/auto_rule.dart';
import '../widgets/common.dart';
import 'form_parts.dart' show choose, panelBody, saveRow;
import 'pickers.dart';

Future<void> openRules(BuildContext c) =>
    showPanel(c, (_) => const RulesSheet());

/// "masuk Belanja, dompet BCA, tag #rumah".
String _effect(Repository r, AutoRule x) {
  final account = r.account(x.accountId);
  final parts = [
    if (r.liveCategory(x.categoryId) case final c?) 'masuk ${c.name}',
    if (account != null && !account.deleted) 'dompet ${account.name}',
    if (x.tag.isNotEmpty) 'tag #${x.tag}',
  ];
  return parts.isEmpty
      ? 'Kategori atau dompetnya sudah dihapus. Ketuk untuk membetulkan.'
      : parts.join(', ');
}

class RulesSheet extends StatelessWidget {
  const RulesSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Aturan otomatis',
          subtitle: 'Berlaku saat mencatat, impor, dan notifikasi bank',
        ),
        panelBody([
          if (r.autoRules.isEmpty)
            const EmptyState(
              icon: 'robot',
              title: 'Belum ada aturan',
              subtitle:
                  'Contoh: catatan berisi "Indomaret" selalu masuk Belanja, '
                  'dompet BCA, dengan tag #rumah',
            ),
          for (final x in r.autoRules)
            ListTile(
              key: ValueKey(x.id),
              contentPadding: EdgeInsets.zero,
              onTap: () => showPanel(context, (_) => RuleEditor(existing: x)),
              leading: IconTile(
                icon: r.liveCategory(x.categoryId)?.icon ?? 'robot',
                color: r.liveCategory(x.categoryId)?.color ?? 0xFF7048E8,
                size: 40,
              ),
              title: Text(
                x.match,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(_effect(r, x)),
              trailing: const Icon(PhB.caretRight, size: 16),
            ),
          const SizedBox(height: 12),
          SheetAction(
            label: 'Aturan baru',
            onPressed: () => showPanel(context, (_) => const RuleEditor()),
          ),
        ]),
      ],
    );
  }
}

class RuleEditor extends StatefulWidget {
  const RuleEditor({super.key, this.existing});
  final AutoRule? existing;
  @override
  State<RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends State<RuleEditor> {
  late final x = widget.existing == null
      ? AutoRule(id: newId(), match: '')
      : AutoRule.fromJson(widget.existing!.toJson());
  late final match = TextEditingController(text: x.match);
  late final tag = TextEditingController(text: x.tag);

  @override
  void dispose() {
    match.dispose();
    tag.dispose();
    super.dispose();
  }

  Future<void> _pickCategory() async {
    final c = await pickCategory(context, 'Masuk kategori', kind: x.kind);
    if (c != null && mounted) setState(() => x.categoryId = c.id);
  }

  Future<void> _pickWallet() async {
    final r = context.repo;
    final id = await choose<String>(context, 'Dompet', [
      ('', 'Ikuti kebiasaan'),
      for (final a in r.accounts) (a.id, a.name),
    ], x.accountId ?? '');
    if (id != null && mounted) {
      setState(() => x.accountId = id.isEmpty ? null : id);
    }
  }

  Future<void> _save() async {
    final r = context.repo;
    x
      ..match = rulePhrases(match.text).join(', ')
      ..tag = cleanTag(tag.text);
    if (x.match.isEmpty) {
      return toast(context, 'Isi kata yang dicari, mis. "indomaret"');
    }
    if (r.liveCategory(x.categoryId) == null &&
        x.accountId == null &&
        x.tag.isEmpty) {
      return toast(context, 'Pilih kategori, dompet, atau isi tag');
    }
    final live = widget.existing == null ? x : r.live(widget.existing!)
      ..match = x.match
      ..kind = x.kind
      ..categoryId = x.categoryId
      ..accountId = x.accountId
      ..tag = x.tag;
    await r.upsert(live);
    if (!mounted) return;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final old = ruleTargets(r, live);
    final apply = old.isNotEmpty && await _askOld(old.length);
    if (apply) {
      final undo = await applyRule(r, live, old);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('${old.length} catatan lama dirapikan'),
            action: SnackBarAction(label: 'Batalkan', onPressed: undo),
          ),
        );
    }
    if (mounted) nav.pop();
    if (!apply) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Aturan disimpan')));
    }
  }

  Future<bool> _askOld(int n) async =>
      await showPop<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Terapkan ke catatan lama?'),
          content: Text(
            '$n catatan lama juga cocok dengan aturan ini. Yang diubah hanya '
            'kategori dan tagnya; dompet dan saldonya tetap.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Yang baru saja'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Terapkan'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _delete() async {
    final r = context.repo;
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final old = r.live(widget.existing!);
    await r.remove(old);
    nav.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Aturan dihapus. Catatan lama tidak berubah.'),
          action: SnackBarAction(
            label: 'Batalkan',
            onPressed: () => r.upsert(r.live(old)..deleted = false),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final cat = r.liveCategory(x.categoryId);
    final account = r.account(x.accountId);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(widget.existing == null ? 'Aturan baru' : 'Ubah aturan'),
        panelBody([
          Align(
            alignment: Alignment.centerLeft,
            child: Segmented<TxKind>(
              segments: const [
                ButtonSegment(
                  value: TxKind.expense,
                  label: Text('Pengeluaran'),
                ),
                ButtonSegment(value: TxKind.income, label: Text('Pemasukan')),
              ],
              selected: {x.kind},
              onSelectionChanged: (s) => setState(() {
                x
                  ..kind = s.first
                  ..categoryId = null;
              }),
            ),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: match,
            autofocus: widget.existing == null,
            decoration: const InputDecoration(
              labelText: 'Kalau catatannya berisi',
              hintText: 'indomaret, alfamart',
              helperText: 'Pisahkan dengan koma. Cukup salah satu yang cocok.',
              helperMaxLines: 2,
            ),
          ),
          const SizedBox(height: 14),
          _field(
            'Masuk kategori',
            cat?.name ?? 'Tidak ditentukan',
            _pickCategory,
          ),
          const SizedBox(height: 10),
          _field(
            'Dompet',
            account == null || account.deleted
                ? 'Ikuti kebiasaan'
                : account.name,
            _pickWallet,
          ),
          const SizedBox(height: 10),
          TextField(
            controller: tag,
            decoration: const InputDecoration(
              labelText: 'Tambah tag (boleh kosong)',
              prefixText: '#',
              hintText: 'rumah',
            ),
          ),
          saveRow(
            context,
            onSave: _save,
            onDelete: widget.existing == null ? null : _delete,
          ),
        ]),
      ],
    );
  }

  Widget _field(String label, String value, VoidCallback onTap) => Semantics(
    button: true,
    child: InkWell(
      onTap: onTap,
      borderRadius: context.look.small,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: const Icon(PhB.caretDown, size: 16),
        ),
        child: Text(value, overflow: TextOverflow.ellipsis),
      ),
    ),
  );
}
