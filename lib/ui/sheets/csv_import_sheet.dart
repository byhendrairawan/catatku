import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/calc.dart';
import '../../domain/csv_import.dart';
import '../../domain/csv_text.dart';
import '../widgets/common.dart';
import '../widgets/txn_list.dart';
import 'form_parts.dart';

// Buku terpilih bisa sudah dihapus/diarsipkan (mis. dari perangkat lain):
// defaultBookId memeriksanya supaya catatan baru tidak masuk ke buku yang hilang.
String defaultImportBook(Repository r) => r.defaultBookId;

Future<void> openCsvImport(BuildContext c, {String? initial}) =>
    showPanel(c, (_) => CsvImportSheet(initial: initial));

class CsvImportSheet extends StatefulWidget {
  const CsvImportSheet({super.key, this.initial});
  final String? initial;
  @override
  State<CsvImportSheet> createState() => _CsvImportSheetState();
}

class _CsvImportSheetState extends State<CsvImportSheet> {
  late final text = TextEditingController(text: widget.initial ?? '');
  List<List<String>> rows = [];
  bool header = true;
  int? colDate, colAmount, colMemo, colCredit;

  /// Kolom tambahan: jenis, kategori, dompet, dan dompet tujuan transfer.
  int? colKind, colCat, colSub, colAcc, colTo;

  /// Kolom "Jam" dan "Buku" dari Ekspor CSV Celengin (dicocokkan persis).
  int? colTime, colBook;
  late String? accountId = context.repo.mainAccount?.id;

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) _parse();
  }

  void _parse() {
    rows = parseCsv(text.text);
    colDate = colAmount = colMemo = colCredit = null;
    colKind = colCat = colSub = colAcc = colTo = colTime = colBook = null;
    if (rows.isEmpty) return setState(() {});
    final h = rows.first.map((e) => e.toLowerCase()).toList();
    int? find(List<String> keys, {int? skip}) {
      for (var i = 0; i < h.length; i++) {
        if (i != skip && keys.any(h[i].contains)) return i;
      }
      return null;
    }

    // Juga ekspor Money Lover, Money Manager ("Period", "Income/Expense",
    // "Subcategory"), Spendee, dan Wallet.
    colDate = find(['tanggal', 'date', 'tgl', 'waktu', 'period']);
    colKind = find([
      'jenis',
      'tipe',
      'type',
      'db/cr',
      'd/k',
      'dk',
      'dbcr',
      'income/expense',
      'inc./exp.',
    ]);
    const amounts = [
      'jumlah',
      'amount',
      'nominal',
      'mutasi',
      'debet',
      'debit',
      'nilai',
    ];
    // "Jenis Mutasi" adalah kolom jenis, bukan jumlah, kecuali memang
    // satu-satunya ("Mutasi (DB/CR)").
    colAmount = find(amounts, skip: colKind) ?? find(amounts);
    colCredit = find(['kredit', 'credit']);
    if (colCredit == colAmount) colCredit = null;
    colMemo = find([
      'keterangan',
      'deskripsi',
      'description',
      'memo',
      'catatan',
      'uraian',
      'note',
      'payee',
      'merchant',
    ]);
    int? exact(List<String> keys) {
      final i = h.indexWhere((x) => keys.contains(x.trim()));
      return i < 0 ? null : i;
    }

    colTime = exact(['jam', 'time', 'pukul']);
    colBook = exact(['buku', 'book']);
    // Ekspor aplikasi lain sering punya "Category Group" di sebelahnya.
    colSub = exact(['subkategori', 'subcategory', 'sub category']);
    colCat =
        exact(['kategori', 'category']) ??
        find(['kategori', 'category'], skip: colSub);
    colTo = exact([
      'ke akun',
      'ke dompet',
      'akun tujuan',
      'dompet tujuan',
      'to account',
      'to wallet',
      'destination account',
      'transfer account',
    ]);
    colAcc =
        exact(['akun', 'account', 'dompet', 'wallet']) ??
        find(['akun', 'account', 'dompet', 'wallet'], skip: colTo);
    header = colDate != null || colAmount != null;
    // Tebak dari isi bila tidak ada header.
    if (!header && rows.isNotEmpty) {
      final r0 = rows.first;
      for (var i = 0; i < r0.length; i++) {
        if (colDate == null && parseLooseDate(r0[i]) != null) {
          colDate = i;
        } else if (colAmount == null &&
            parseLooseAmount(r0[i]) != null &&
            r0[i].replaceAll(RegExp(r'\D'), '').length >= 3) {
          colAmount = i;
        } else {
          colMemo ??= i;
        }
      }
    }
    setState(() {});
  }

  Object? _builtFrom;
  CsvResult _read = const CsvResult();
  List<Txn> _fresh = const [];

  /// Baris yang sudah tercatat tidak ikut diimpor lagi.
  bool skipKnown = true;

  /// Dompet dan kategori yang belum ada ikut dibuat.
  bool create = true;

  /// Hasil baca CSV, dihitung ulang hanya bila isi atau pilihan kolom berubah.
  CsvResult _preview() {
    final r = context.repo;
    final from = (
      rows,
      (r.categories, r.accounts),
      (header, accountId, create),
      (colDate, colAmount, colMemo, colCredit),
    );
    if (from != _builtFrom) {
      _read = _build(create: create);
      _fresh = notRecorded(_read.txns, r.allTxns);
      _builtFrom = from;
    }
    return _read;
  }

  CsvResult _build({required bool create}) => readCsv(
    context.repo,
    rows,
    CsvColumns(
      date: colDate,
      amount: colAmount,
      credit: colCredit,
      memo: colMemo,
      kind: colKind,
      category: colCat,
      account: colAcc,
      toAccount: colTo,
      time: colTime,
      book: colBook,
      subcategory: colSub,
    ),
    header: header,
    accountId: accountId,
    create: create,
  );

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final cols = rows.isEmpty
        ? 0
        : rows.map((e) => e.length).reduce((a, b) => a > b ? a : b);
    final read = rows.isEmpty ? const CsvResult() : _preview();
    final all = read.txns;
    final known = rows.isEmpty ? 0 : all.length - _fresh.length;
    final preview = known > 0 && skipKnown ? _fresh : all;
    final made = read.entitiesFor(preview);
    final newAcc = made.whereType<Account>().toList();
    final newCat = made.whereType<Category>().toList();
    final moved = preview.where((t) => t.kind == TxKind.transfer).length;
    // Contoh baris hanya dari dompet dan kategori yang sudah ada.
    final samples = preview
        .where(
          (t) =>
              r.account(t.accountId) != null &&
              (t.kind == TxKind.transfer
                  ? r.account(t.toAccountId) != null
                  : r.category(t.categoryId) != null),
        )
        .take(4);
    String names(Iterable<String> l) =>
        '${l.take(5).join(', ')}${l.length > 5 ? ', dan ${l.length - 5} lagi' : ''}';
    Widget pick(
      String label,
      int? v,
      ValueChanged<int?> on, {
      bool optional = false,
    }) => DropdownButtonFormField<int?>(
      isExpanded: true,
      icon: const Icon(PhB.caretDown, size: 16),
      initialValue: v,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        if (optional) const DropdownMenuItem(value: null, child: Text('—')),
        for (var i = 0; i < cols; i++)
          DropdownMenuItem(
            value: i,
            child: Text(
              header && rows.isNotEmpty && i < rows.first.length
                  ? rows.first[i]
                  : 'Kolom ${i + 1}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (x) => setState(() => on(x)),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Impor CSV',
          subtitle: 'Mutasi bank, e-wallet, atau ekspor aplikasi lain',
        ),
        panelBody([
          TextField(
            controller: text,
            minLines: 4,
            maxLines: 8,
            style: const TextStyle(fontFamily: kMono, fontSize: 12),
            decoration: const InputDecoration(
              hintText: 'Tempel isi CSV di sini, atau pilih berkas.\nContoh:\nTanggal,Keterangan,Jumlah\n05/12/2026,Indomaret,-45.000',
            ),
            onChanged: (_) => _parse(),
          ),
          if (rows.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: pick('Tanggal', colDate, (v) => colDate = v)),
                const SizedBox(width: 8),
                Expanded(
                  child: pick('Jumlah', colAmount, (v) => colAmount = v),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: pick(
                    'Keterangan',
                    colMemo,
                    (v) => colMemo = v,
                    optional: true,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: pick(
                    'Kredit (masuk)',
                    colCredit,
                    (v) => colCredit = v,
                    optional: true,
                  ),
                ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Baris pertama adalah judul kolom'),
              value: header,
              onChanged: (v) => setState(() => header = v),
            ),
            DropdownButtonFormField<String>(
              isExpanded: true,
              icon: const Icon(PhB.caretDown, size: 16),
              initialValue: accountId,
              decoration: const InputDecoration(
                labelText: 'Masukkan ke dompet',
              ),
              items: [
                for (final a in r.accounts)
                  DropdownMenuItem(value: a.id, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() => accountId = v),
            ),
            const SizedBox(height: 12),
            Text(
              '${preview.length} transaksi terbaca · keluar ${m.tight(sumKind(preview, TxKind.expense))} · masuk ${m.tight(sumKind(preview, TxKind.income))}${moved > 0 ? ' · $moved transfer' : ''}',
              style: TextStyle(
                color: context.c.mute,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (read.skipped > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${read.skipped} baris tidak terbaca: tanpa tanggal, tanpa jumlah, atau transfer tanpa dompet tujuan',
                  style: TextStyle(color: context.c.expense, fontSize: 13),
                ),
              ),
            if (newAcc.isNotEmpty || newCat.isNotEmpty || !create)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Buat dompet dan kategori baru'),
                subtitle: Text(
                  !create
                      ? 'Nama yang belum ada masuk ke dompet di atas dan kategori yang ditebak'
                      : [
                          if (newAcc.isNotEmpty)
                            'Dompet: ${names(newAcc.map((a) => a.name))}',
                          if (newCat.isNotEmpty)
                            'Kategori: ${names(newCat.map((c) => c.name))}',
                        ].join('\n'),
                ),
                value: create,
                onChanged: (v) => setState(() => create = v),
              ),
            if (known > 0)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Lewati yang sudah tercatat'),
                subtitle: Text(
                  '$known baris sama dengan catatan yang sudah ada',
                ),
                value: skipKnown,
                onChanged: (v) => setState(() => skipKnown = v),
              ),
            for (final t in samples) TxnTile(t),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: preview.isEmpty
                ? null
                : () => once(context, () async {
                    final ms = ScaffoldMessenger.of(context);
                    final nav = Navigator.of(context);
                    await r.upsertAll(made);
                    nav.pop();
                    ms
                      ..clearSnackBars()
                      ..showSnackBar(
                        SnackBar(
                          content: Text(
                            '${preview.length} transaksi diimpor'
                            '${newAcc.isEmpty ? '' : '. Isi saldo awal dompet barunya di tab Dompet'}',
                          ),
                          action: SnackBarAction(
                            label: 'Batalkan',
                            onPressed: () => r.upsertAll([
                              for (final e in made) r.live(e)..deleted = true,
                            ]),
                          ),
                        ),
                      );
                  }),
            icon: const Icon(PhB.check),
            label: Text(
              preview.isEmpty ? 'Impor' : 'Impor ${preview.length} transaksi',
            ),
          ),
        ]),
      ],
    );
  }
}
