import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/statement_ops.dart';
import '../../domain/errors.dart';
import '../../domain/statement.dart';
import '../sheets/extras.dart' show chooseAccount;
import '../sheets/managers.dart';
import '../sheets/pickers.dart';
import '../widgets/common.dart';
import '../widgets/grid.dart';

Future<void> openStatementReview(BuildContext c, Statement s) =>
    pushScreen<void>(c, (_) => StatementScreen(s));

/// Meninjau hasil bacaan mutasi sebelum masuk ke catatan.
class StatementScreen extends StatefulWidget {
  const StatementScreen(this.statement, {super.key});
  final Statement statement;
  @override
  State<StatementScreen> createState() => _StatementScreenState();
}

class _StatementScreenState extends State<StatementScreen> {
  Statement get s => widget.statement;
  Account? account;
  String? bookId;
  List<ImportItem> items = [];

  /// Samakan saldo awal dompet dengan saldo bank.
  bool adjust = false;
  bool busy = false;

  bool ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ready) return;
    ready = true;
    final r = context.repo;
    final a = accountFor(r, s);
    if (a != null) {
      _use(r, a);
    } else if (r.accounts.length == 1) {
      _use(r, r.mainAccount!);
    }
  }

  void _use(Repository r, Account a) {
    account = a;
    items = planImport(r, s, a.id);
    // Dompet yang belum pernah dipakai: saldo awalnya belum berarti apa-apa.
    adjust = !r.allTxns.any((t) => accountDelta(t, a.id) != 0);
  }

  Future<void> _pickAccount() async {
    final r = context.repo;
    final a = await chooseAccount(context, 'Mutasi ini milik', r.accounts);
    if (a != null && mounted) setState(() => _use(r, a));
  }

  /// Baris lain yang keterangannya serupa ikut pilihan kategori yang sama.
  void _category(ImportItem i, Category c) {
    final key = memoKey(i.memo);
    var n = 0;
    setState(() {
      i.categoryId = c.id;
      if (key.length < 3) return;
      for (final x in items) {
        if (x != i &&
            x.twin == null &&
            x.kind == i.kind &&
            x.categoryId != c.id &&
            memoKey(x.memo) == key) {
          x.categoryId = c.id;
          n++;
        }
      }
    });
    if (n > 0) toast(context, 'Kategori ini juga dipakai di $n baris serupa');
  }

  Future<void> _edit(ImportItem i) async {
    final res = await showPanel<_Edit>(
      context,
      (_) => ImportItemSheet(item: i, account: account!),
    );
    if (res == null || !mounted) return;
    setState(() {
      i
        ..memo = res.memo
        ..otherId = res.otherId
        ..pick = true;
      if (res.otherId == null) {
        i.categoryId ??= guessCategory(context.repo, i);
      }
    });
    final c = context.repo.category(res.categoryId);
    if (res.otherId == null && c != null) _category(i, c);
  }

  Future<void> _save(int gap) async {
    final r = context.repo;
    final n = items.where((i) => i.pick).length;
    final nav = Navigator.of(context);
    final ms = ScaffoldMessenger.of(context);
    setState(() => busy = true);
    final ImportUndo undo;
    try {
      undo = await saveImport(
        r,
        items,
        account!.id,
        bookId: bookId,
        adjust: adjust ? gap : 0,
        statementAccount: s.account,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => busy = false);
      return toast(context, friendlyError(e));
    }
    if (!mounted) return;
    nav.pop();
    ms
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            n == 0 ? 'Saldo disamakan' : '$n transaksi masuk ke catatan',
          ),
          duration: const Duration(seconds: 8),
          action: SnackBarAction(
            label: 'Batalkan',
            onPressed: () => undoImport(r, undo),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final a = account;
    final fresh = items.where((i) => i.twin == null).toList();
    final picked = items.where((i) => i.pick).toList();
    final gap = a == null ? null : balanceGap(r, s, items, a.id);
    final canSave =
        a != null && !busy && (picked.isNotEmpty || adjust && (gap ?? 0) != 0);

    // Terbaru di atas, seperti daftar catatan lain.
    final list = <Object>[];
    DateTime? day;
    for (final i in items.reversed) {
      final d = DateTime(i.row.date.year, i.row.date.month, i.row.date.day);
      if (d != day) list.add(day = d);
      list.add(i);
    }
    final pad = context.wide ? 28.0 : 16.0;
    return Scaffold(
      appBar: PageBar(max: 760, AppBar(title: const Text('Tinjau mutasi'))),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                padding: EdgeInsets.fromLTRB(pad, 8, pad, 24),
                itemCount: list.length + 1,
                itemBuilder: (context, k) => Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 760),
                    child: k == 0
                        ? _summary(context, fresh, gap)
                        : switch (list[k - 1]) {
                            final DateTime d => Padding(
                              padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  relDay(d),
                                  style: TextStyle(
                                    color: context.c.mute,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ),
                            final ImportItem i => _ItemRow(
                              i,
                              onPick: (v) => setState(() => i.pick = v),
                              onTap: () => _edit(i),
                            ),
                            _ => const SizedBox.shrink(),
                          },
                  ),
                ),
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(pad, 12, pad, 12),
              decoration: BoxDecoration(
                color: context.c.surface,
                border: Border(top: BorderSide(color: context.c.line)),
              ),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: canSave ? () => _save(gap ?? 0) : null,
                      child: Text(
                        a == null
                            ? 'Pilih dompet dulu'
                            : picked.isEmpty
                            ? canSave
                                  ? 'Samakan saldo ${m.tight(s.closing ?? 0)}'
                                  : 'Tidak ada yang perlu disimpan'
                            : 'Simpan ${picked.length} transaksi',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summary(BuildContext context, List<ImportItem> fresh, int? gap) {
    final r = context.repo;
    final m = moneyOf(context);
    final a = account;
    final mute = TextStyle(color: context.c.mute, fontSize: 13, height: 1.4);
    var inflow = 0, outflow = 0;
    for (final i in fresh) {
      i.row.amount > 0 ? inflow += i.row.amount : outflow -= i.row.amount;
    }
    final old = items.length - fresh.length;
    final books = r.activeBooks;
    final n = s.account;
    final from = [
      ?s.bank,
      if (n != null && n.length >= 4) '••${n.substring(n.length - 4)}',
      if (s.rows.isNotEmpty)
        '${fdate(s.rows.first.date)} sampai ${fdate(s.rows.last.date)}',
    ].join(' · ');
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(from, style: mute),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: a == null
                ? const IconTile(icon: 'bank', color: 0xFF94A3B8, size: 40)
                : AccountBadge(a, size: 40),
            title: Text(
              a?.name ?? 'Pilih dompet',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text('Dompet pemilik mutasi ini'),
            trailing: const Icon(PhB.caretRight, size: 16),
            onTap: _pickAccount,
          ),
          if (books.length > 1)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const IconTile(
                icon: 'book',
                color: 0xFF0CA678,
                size: 40,
              ),
              title: Text(
                (r.book(bookId ?? r.defaultBookId) ?? books.first).name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('Disimpan ke buku'),
              trailing: const Icon(PhB.caretRight, size: 16),
              onTap: () async {
                final v = await choose(context, 'Simpan ke buku', [
                  for (final b in books) (b.id, b.name),
                ], bookId ?? r.defaultBookId);
                if (v != null && mounted) setState(() => bookId = v);
              },
            ),
          if (a != null) ...[
            const Divider(height: 24),
            Text(
              fresh.isEmpty
                  ? 'Semua ${items.length} transaksi sudah tercatat'
                  : '${fresh.length} transaksi baru',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
            ),
            const SizedBox(height: 4),
            if (fresh.isNotEmpty)
              Text(
                'Masuk ${m.tight(inflow)} · keluar ${m.tight(outflow)}',
                style: mute,
              ),
            if (fresh.isNotEmpty && old > 0)
              Text('$old sudah tercatat, jadi tidak dicentang', style: mute),
            if (s.guessedSigns > 0) ...[
              const SizedBox(height: 8),
              _notice(
                context,
                PhF.warningCircle,
                context.c.gold,
                'Bank tidak menulis arah uang untuk ${s.guessedSigns} baris. Periksa tanda plus dan minusnya.',
              ),
            ],
            if (gap == 0) ...[
              const SizedBox(height: 8),
              _notice(
                context,
                PhF.checkCircle,
                context.c.income,
                'Saldo akan cocok dengan bank: ${m.tight(s.closing!)}',
              ),
            ] else if (gap != null) ...[
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Samakan saldo dengan bank'),
                subtitle: Text(
                  adjust
                      ? 'Saldo awal digeser ${m.tight(gap, sign: gap > 0 ? '+' : '')} supaya hasilnya ${m.tight(s.closing!)}'
                      : 'Saldo bank ${m.tight(s.closing!)}, di Catatku ${m.tight(s.closing! - gap)}',
                ),
                value: adjust,
                onChanged: (v) => setState(() => adjust = v),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _notice(BuildContext c, IconData icon, Color color, String text) =>
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
        ],
      );
}

class _ItemRow extends StatelessWidget {
  const _ItemRow(this.item, {required this.onPick, required this.onTap});
  final ImportItem item;
  final ValueChanged<bool> onPick;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final i = item;
    final twin = i.twin;
    final cat = r.category(twin == null ? i.categoryId : twin.categoryId);
    final other = r.account(i.otherId);
    final sub = twin != null
        ? 'Sudah tercatat${twin.memo.isEmpty ? '' : ': ${twin.memo}'}'
        : other != null
        ? '${i.pair != null ? 'Pasangan transfer' : 'Transfer'} ${i.incoming ? 'dari' : 'ke'} ${other.name}'
        : r.catLabel(i.categoryId);
    final big = isBigText(context);
    final amount = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: big ? Alignment.centerLeft : Alignment.centerRight,
      child: Text(
        m(i.row.amount, sign: i.incoming ? '+' : ''),
        style: TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 15,
          color: i.incoming ? context.c.income : context.c.ink,
          fontFeatures: moneyFeatures,
        ),
      ),
    );
    final title = Text(
      i.memo.isEmpty ? 'Tanpa keterangan' : i.memo,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
    );
    return Opacity(
      opacity: i.pick ? 1 : .55,
      child: Row(
        children: [
          Checkbox(
            value: i.pick,
            semanticLabel: 'Simpan ${i.memo}',
            onChanged: (v) => onPick(v ?? false),
          ),
          Expanded(
            child: InkWell(
              borderRadius: context.look.small,
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: LayoutBuilder(
                  builder: (context, box) => Row(
                    children: [
                      if (!big) ...[
                        IconTile(
                          icon: other != null ? 'swap' : (cat?.icon ?? 'dots'),
                          color: other != null
                              ? 0xFF6366F1
                              : (cat?.color ?? 0xFF94A3B8),
                          size: 40,
                        ),
                        const SizedBox(width: 12),
                      ],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            title,
                            const SizedBox(height: 2),
                            Text(
                              sub,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                color: context.c.mute,
                              ),
                            ),
                            if (big) amount,
                          ],
                        ),
                      ),
                      if (!big) ...[
                        const SizedBox(width: 10),
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: box.maxWidth * .36,
                          ),
                          child: amount,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

typedef _Edit = ({String memo, String? categoryId, String? otherId});

/// Mengubah satu baris: keterangan, kategori, atau jadikan transfer.
class ImportItemSheet extends StatefulWidget {
  const ImportItemSheet({super.key, required this.item, required this.account});
  final ImportItem item;
  final Account account;
  @override
  State<ImportItemSheet> createState() => _ImportItemSheetState();
}

class _ImportItemSheetState extends State<ImportItemSheet> {
  ImportItem get i => widget.item;
  late final memo = TextEditingController(text: i.memo);
  late String? categoryId = i.categoryId;
  late String? otherId = i.otherId;

  @override
  void dispose() {
    memo.dispose();
    super.dispose();
  }

  Future<void> _transfer(bool on) async {
    if (!on) return setState(() => otherId = null);
    final r = context.repo;
    final a = await chooseAccount(
      context,
      i.incoming ? 'Uang ini dari dompet' : 'Uang ini ke dompet',
      [
        for (final a in r.accounts)
          if (a.id != widget.account.id) a,
      ],
    );
    if (a != null && mounted) setState(() => otherId = a.id);
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final kind = i.incoming ? TxKind.income : TxKind.expense;
    final cid = categoryId ?? guessCategory(r, i);
    final cat = r.category(cid);
    final other = r.account(otherId);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          m(i.row.amount, sign: i.incoming ? '+' : ''),
          subtitle:
              '${fday(i.row.date)}${i.row.hasTime ? ', ${ftime(i.row.date)}' : ''}',
        ),
        panelBody([
          if (i.twin != null) ...[
            Text(
              'Transaksi ini sepertinya sudah tercatat pada ${fdate(i.twin!.occurredAt)}. Menyimpannya lagi membuat saldo terhitung dua kali.',
              style: TextStyle(color: context.c.mute, fontSize: 13),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: memo,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Catatan'),
          ),
          const SizedBox(height: 4),
          if (other == null)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: IconTile(
                icon: cat?.icon ?? 'dots',
                color: cat?.color ?? 0xFF94A3B8,
                size: 40,
              ),
              title: Text(
                r.catLabel(cid),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('Kategori'),
              trailing: const Icon(PhB.caretRight, size: 16),
              onTap: () async {
                final c = await pickCategory(
                  context,
                  'Pilih kategori',
                  kind: kind,
                );
                if (c != null && mounted) setState(() => categoryId = c.id);
              },
            ),
          if (r.accounts.length > 1)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Transfer antar dompet sendiri'),
              subtitle: Text(
                other == null
                    ? 'Tidak dihitung sebagai ${i.incoming ? 'pendapatan' : 'pengeluaran'}'
                    : '${i.incoming ? 'Dari' : 'Ke'} ${other.name}',
              ),
              value: other != null,
              onChanged: _transfer,
            ),
          const SizedBox(height: 8),
          Text(
            'Keterangan dari bank',
            style: TextStyle(color: context.c.mute, fontSize: 13),
          ),
          const SizedBox(height: 2),
          SelectableText(i.row.raw, style: const TextStyle(fontSize: 13)),
          saveRow(
            context,
            onSave: () => Navigator.pop<_Edit>(context, (
              memo: memo.text.trim(),
              categoryId: cid,
              otherId: otherId,
            )),
          ),
        ]),
      ],
    );
  }
}
