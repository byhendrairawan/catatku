import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/presets.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/auto_rule.dart';
import '../../domain/calc.dart';
import '../../domain/csv_import.dart';
import '../../domain/month.dart';
import '../../domain/extras.dart';
import '../../domain/habits.dart';
import '../../domain/invest.dart';
import '../../domain/spoken.dart';
import '../../domain/secrets.dart';
import '../../platform/attach.dart';
import '../../platform/files.dart';
import '../../platform/rates.dart';
import '../../platform/report.dart';
import '../../platform/voice.dart';
import '../widgets/common.dart';
import '../widgets/txn_list.dart';
import 'game.dart' show FreeDayButton;
import 'managers.dart';
import 'voice_sheet.dart';
import 'wallet_sheet.dart';
import 'plans.dart';
import 'reimburse_sheet.dart';
import '../../domain/errors.dart';

// Buku terpilih bisa sudah dihapus/diarsipkan (mis. dari perangkat lain):
// defaultBookId memeriksanya supaya catatan baru tidak masuk ke buku yang hilang.
String _defaultBook(Repository r) => r.defaultBookId;

Future<Account?> chooseAccount(
  BuildContext c,
  String title,
  List<Account> list,
) => showPanel<Account>(
  c,
  (ctx) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(title),
      panelBody([
        for (final a in list)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: AccountBadge(a, size: 40),
            title: Text(
              a.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            trailing: Text(
              moneyOf(ctx)(ctx.repo.balanceOf(a)),
              style: TextStyle(color: ctx.c.mute),
            ),
            onTap: () => Navigator.pop(ctx, a),
          ),
      ]),
    ],
  ),
);

// ================================================================ reimburse

class ReimburseView extends StatelessWidget {
  const ReimburseView({super.key, this.max = 4});
  final int max;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final pending = r.txns.where((t) => t.reimburse == 1).toList();
    final doneMonth = r.txns.where((t) {
      final n = DateTime.now();
      return t.reimburse == 2 &&
          t.occurredAt.year == n.year &&
          t.occurredAt.month == n.month;
    });
    final total = pending.fold(0, (s, t) => s + r.reimburseLeft(t));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.c.soft,
            borderRadius: context.look.small,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Menunggu diganti',
                      style: TextStyle(
                        color: context.c.mute,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      m(total),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        fontFeatures: moneyFeatures,
                      ),
                    ),
                  ],
                ),
              ),
              Pill('${pending.length} catatan'),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Tidak dihitung ke statistik dan anggaran pribadi. ${doneMonth.isEmpty ? '' : '${doneMonth.length} sudah diganti bulan ini.'}',
          style: TextStyle(color: context.c.faint, fontSize: 12),
        ),
        if (pending.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
              'Saat mencatat pengeluaran kantor, aktifkan "Reimburse".',
              style: TextStyle(color: context.c.mute, fontSize: 13),
            ),
          ),
        for (final t in pending.take(max))
          Row(
            children: [
              Expanded(child: TxnTile(t)),
              TextButton(
                onPressed: () => openReimbursePay(context, t),
                child: const Text('Dibayar'),
              ),
            ],
          ),
        if (pending.length > max)
          LinkRow(
            child: LinkButton(
              'Lihat semua (${pending.length})',
              onPressed: () => openReimburse(context),
            ),
          ),
      ],
    );
  }
}

// ================================================================ catat cepat

Future<void> openQuickEntry(BuildContext c) =>
    showPanel(c, (_) => const QuickEntrySheet());

class QuickEntrySheet extends StatefulWidget {
  const QuickEntrySheet({super.key});
  @override
  State<QuickEntrySheet> createState() => _QuickEntrySheetState();
}

class _QuickEntrySheetState extends State<QuickEntrySheet> {
  final text = TextEditingController();

  /// Dompet yang dipilih sendiri; selain itu mengikuti kebiasaan kategorinya.
  String? picked;
  String? accountOf(QuickParse? p) =>
      picked ??
      usualAccount(
        context.repo,
        p?.kind ?? TxKind.expense,
        p?.categoryId,
        memo: p?.memo ?? '',
      );
  final saved = <Txn>[];

  /// Berapa hari lalu yang disebut di ketikannya ("kemarin", "3 hari lalu").
  int ago = 0;

  QuickParse? get parsed {
    ago = 0;
    final r = context.repo;
    final raw = parseQuick(markDays(text.text, DateTime.now()), r.categories);
    if (raw == null) return null;
    final day = takeDay(raw.memo);
    ago = day.ago ?? 0;
    final p = QuickParse(
      kind: raw.kind,
      amount: raw.amount,
      categoryId: raw.categoryId,
      memo: day.rest,
    );
    // Kategori yang pernah dipilih untuk catatan ini menang atas kata kunci.
    final id = guessCategory(r, p.kind, p.memo) ?? p.categoryId;
    return QuickParse(
      kind: p.kind,
      amount: p.amount,
      categoryId: id,
      memo: p.memo,
    );
  }

  Future<void> save() => once(this, _save);

  Future<void> _save() async {
    final r = context.repo;
    final p = parsed;
    if (p == null) {
      return toast(context, 'Tulis jumlahnya, mis. "makan siang 25rb"');
    }
    final t = Txn(
      id: newId(),
      bookId: _defaultBook(r),
      kind: p.kind,
      amount: p.amount,
      categoryId: p.categoryId ?? r.fallbackCategory(p.kind)?.id,
      accountId: accountOf(p),
      occurredAt: dayAgo(DateTime.now(), ago),
      memo: ruleMemo(r, p.kind, p.memo),
    );
    // Dikosongkan sebelum menunggu, supaya ketikan berikutnya tidak terhapus.
    setState(text.clear);
    await r.upsert(t);
    if (!mounted) return;
    haptic(context);
    setState(() => saved.insert(0, t));
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final p = parsed;
    final cat = r.category(p?.categoryId);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Catat cepat',
          subtitle: 'Ketik seperti chat, tekan Enter untuk simpan',
        ),
        panelBody([
          TextField(
            controller: text,
            autofocus: true,
            textInputAction: TextInputAction.done,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => save(),
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              hintText: 'makan siang 25rb',
              prefixIcon: const Icon(PhB.lightning),
              suffixIcon: Voice.supported
                  ? IconButton(
                      tooltip: 'Catat suara',
                      onPressed: () => openVoice(context),
                      icon: Glyph('mic', color: context.c.brand),
                    )
                  : null,
            ),
          ),
          if (r.settings.secretWarn)
            if (secretKind(text.text) case final k?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Icon(PhF.shieldWarning, size: 16, color: context.c.gold),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        secretWarning(k),
                        style: TextStyle(fontSize: 12, color: context.c.mute),
                      ),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final ex in [
                'kopi 18rb #kantor',
                'bensin 50rb kemarin',
                'gaji 8jt',
                'bonus penjualan 1,5jt',
                'token listrik 200rb',
              ])
                ActionChip(
                  label: Text(ex),
                  onPressed: () => setState(() => text.text = ex),
                ),
            ],
          ),
          const SizedBox(height: 14),
          AnimatedSwitcher(
            duration: Motion.of(context, Motion.base),
            child: p == null
                ? Container(
                    key: const ValueKey('empty'),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: context.c.soft,
                      borderRadius: context.look.small,
                    ),
                    child: Text(
                      'Contoh: "nasi padang 25rb", "+150000 jual buku", "gaji 8jt". Kategori ditebak otomatis; pakai #tag untuk label.',
                      style: TextStyle(color: context.c.mute, fontSize: 13),
                    ),
                  )
                : Container(
                    key: const ValueKey('preview'),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: context.c.surface,
                      borderRadius: context.look.small,
                      border: Border.all(color: context.c.line),
                    ),
                    child: Row(
                      children: [
                        IconTile(
                          icon: cat?.icon ?? 'dots',
                          color: cat?.color ?? 0xFF868E96,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.memo.isEmpty
                                    ? (cat?.name ?? 'Tanpa kategori')
                                    : p.memo,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                '${p.kind == TxKind.income ? 'Pemasukan' : 'Pengeluaran'} · ${cat?.name ?? 'kategori Lainnya'}'
                                '${ago == 0 ? '' : ' · ${fdate(dayAgo(DateTime.now(), ago))}'}',
                                style: TextStyle(
                                  color: context.c.mute,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${p.kind == TxKind.income ? '+' : '−'}${m.tight(p.amount)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontFeatures: moneyFeatures,
                            color: p.kind == TxKind.income
                                ? context.c.income
                                : context.c.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
          if (p != null && p.amount >= 1000000000)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Terbaca miliar ("M"). Untuk juta, ketik "jt", mis. "5jt".',
                style: TextStyle(fontSize: 12, color: context.c.gold),
              ),
            ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            icon: const Icon(PhB.caretDown, size: 16),
            key: ValueKey(accountOf(p)),
            initialValue: accountOf(p),
            decoration: const InputDecoration(labelText: 'Dari / ke dompet'),
            items: [
              for (final a in r.accounts)
                DropdownMenuItem(value: a.id, child: Text(a.name)),
            ],
            onChanged: (v) => setState(() => picked = v),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: p == null ? null : save,
            icon: const Icon(PhB.check),
            label: const Text('Simpan'),
          ),
          if (saved.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Baru disimpan',
              style: TextStyle(
                color: context.c.mute,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
            for (final t in saved.take(5)) TxnTile(t),
          ],
        ]),
      ],
    );
  }
}

// ================================================================ hari tanpa belanja

class NoSpendCard extends StatelessWidget {
  const NoSpendCard({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final now = DateTime.now();
    final ns = r.memo(
      'nospend:${r.settings.selectedBookId}:${ymd(now)}',
      () => noSpend(shownTxns(r), now),
    );
    if (ns.empty) {
      return const SectionCard(
        title: 'Hari tanpa belanja',
        child: EmptyLine(
          icon: 'cal',
          text: 'Mulai dihitung sejak catatan pertamamu',
        ),
      );
    }
    final last = DateTime(now.year, now.month + 1, 0).day;
    return SectionCard(
      title: 'Hari tanpa belanja',
      subtitle: ns.streak > 0
          ? '${ns.streak} hari berturut-turut'
          : 'Hari ini sudah ada belanja',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ns.streak > 0) ...[
            const Mascot(mood: Mood.happy, size: 40),
            const SizedBox(width: 4),
          ],
          Icon(
            PhF.fire,
            color: ns.streak > 0 ? context.c.gold : context.c.faint,
            size: 20,
          ),
          const SizedBox(width: 4),
          Text(
            '${ns.daysThisMonth}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
          ),
          Text(' hari', style: TextStyle(color: context.c.mute, fontSize: 13)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              for (var d = 1; d <= last; d++)
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: d > now.day
                        ? Colors.transparent
                        : ns.days.contains(d)
                        ? context.c.income.withValues(alpha: .16)
                        : context.c.soft,
                    borderRadius: BorderRadius.circular(8),
                    border: d == now.day
                        ? Border.all(color: context.c.brand, width: 1.5)
                        : null,
                  ),
                  child: Text(
                    '$d',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: d > now.day
                          ? context.c.faint
                          : ns.days.contains(d)
                          ? context.c.income
                          : context.c.mute,
                    ),
                  ),
                ),
            ],
          ),
          const FreeDayButton(),
        ],
      ),
    );
  }
}

// ================================================================ kekayaan bersih

class NetWorthCard extends StatelessWidget {
  const NetWorthCard({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final h = r.memo(
      'networth:${ymd(DateTime.now())}',
      () => netWorthHistory(
        r.accounts,
        r.allTxns,
        DateTime.now(),
        investments: r.investments,
        debts: r.debts,
        assets: r.assets,
      ),
    );
    final first = h.first.$2, last = h.last.$2;
    final diff = last - first;
    return SectionCard(
      title: 'Kekayaan bersih 12 bulan',
      subtitle:
          '${diff >= 0 ? 'Naik' : 'Turun'} ${m.tight(diff.abs())} sejak ${bulan[h.first.$1.month - 1]} ${h.first.$1.year}',
      child: LineChart(
        values: [for (final x in h) x.$2],
        labels: [for (final x in h) bulan[x.$1.month - 1]],
        color: diff >= 0 ? context.c.income : context.c.expense,
        height: 150,
        format: m.short,
      ),
    );
  }
}

// ================================================================ kartu kredit & paylater

class CreditCards extends StatelessWidget {
  const CreditCards({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final cards = r.accounts
        .where((a) => a.kind == 'credit' || a.kind == 'paylater')
        .toList();
    if (cards.isEmpty) return const SizedBox.shrink();
    final now = DateTime.now();
    return SectionCard(
      title: 'Kartu kredit & paylater',
      child: Column(
        children: [
          for (final a in cards)
            Builder(
              builder: (context) {
                final ci = creditInfo(
                  a,
                  const [],
                  now,
                  balance: r.balanceOf(a),
                );
                final col = ci.ratio > .8
                    ? context.c.expense
                    : toneOf(a.color, dark: context.c.dark);
                return InkWell(
                  borderRadius: context.look.small,
                  onTap: () => openWallet(context, a),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            AccountBadge(a, size: 40),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    a.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    [
                                          if (ci.nextDue != null)
                                            'Jatuh tempo ${dueLabel(ci.nextDue!, now: now)}',
                                          if (ci.nextStatement != null)
                                            'cetak ${fshort(ci.nextStatement!)}',
                                        ]
                                        .join(' · ')
                                        .ifEmpty(
                                          'Atur tanggal tagihan di pengaturan dompet',
                                        ),
                                    style: TextStyle(
                                      color: context.c.mute,
                                      fontSize: 13,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  m(ci.used),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontFeatures: moneyFeatures,
                                  ),
                                ),
                                if (ci.limit > 0)
                                  Text(
                                    'sisa ${m.short(ci.available)}',
                                    style: TextStyle(
                                      color: context.c.mute,
                                      fontSize: 12,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                        if (ci.limit > 0) ...[
                          const SizedBox(height: 8),
                          ProgressBar(
                            value: ci.ratio.clamp(0, 1),
                            color: col,
                            height: 6,
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

extension on String {
  String ifEmpty(String v) => isEmpty ? v : this;
}

// ================================================================ tag

Future<void> openTags(BuildContext c) => showPanel(c, (ctx) {
  final r = ctx.repo;
  final m = moneyOf(ctx);
  final per = <String, (int, int)>{};
  for (final t in r.txns) {
    for (final tag in t.tags) {
      final v = per[tag] ?? (0, 0);
      per[tag] = (v.$1 + 1, v.$2 + (t.kind == TxKind.expense ? t.amount : 0));
    }
  }
  final list = per.entries.toList()
    ..sort((a, b) => b.value.$2.compareTo(a.value.$2));
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader(
        'Tag',
        subtitle:
            'Tulis #label di catatan transaksi, mis. #kantor atau #liburan',
      ),
      panelBody([
        if (list.isEmpty)
          const EmptyState(
            icon: 'hash',
            title: 'Belum ada tag',
            subtitle:
                'Tambahkan #tag di kolom catatan saat mencatat transaksi.',
          ),
        for (final e in list)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const IconTile(icon: 'hash', color: 0xFF7048E8, size: 40),
            title: Text(
              '#${e.key}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text('${e.value.$1} transaksi'),
            trailing: Text(
              m(e.value.$2),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontFeatures: moneyFeatures,
              ),
            ),
            onTap: () => openTxnSheet(
              ctx,
              '#${e.key}',
              (r) => r.txns.where((t) => t.tags.contains(e.key)).toList(),
            ),
          ),
      ]),
    ],
  );
});

// ================================================================ impor CSV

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
  int? colKind, colCat, colAcc, colTo;

  /// Kolom "Jam" dan "Buku" dari Ekspor CSV Catatku (dicocokkan persis).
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
    colKind = colCat = colAcc = colTo = colTime = colBook = null;
    if (rows.isEmpty) return setState(() {});
    final h = rows.first.map((e) => e.toLowerCase()).toList();
    int? find(List<String> keys, {int? skip}) {
      for (var i = 0; i < h.length; i++) {
        if (i != skip && keys.any(h[i].contains)) return i;
      }
      return null;
    }

    colDate = find(['tanggal', 'date', 'tgl', 'waktu']);
    colKind = find(['jenis', 'tipe', 'type', 'db/cr', 'd/k', 'dk', 'dbcr']);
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
    colCat = exact(['kategori', 'category']) ?? find(['kategori', 'category']);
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

// ================================================================ multi mata uang

/// Dialog nominal asing → rupiah. Mengembalikan (kode, nominal asing, kurs).
/// Kode kosong berarti tanda mata uang asingnya dilepas.
Future<(String, double, double)?> askForeign(
  BuildContext context, {
  String? code,
  double? amount,
  double? rate,
}) {
  var cur = code ?? 'USD';
  final amt = TextEditingController(text: amount == null ? '' : _num(amount));
  final rt = TextEditingController(text: rate == null ? '' : _num(rate));
  final r = context.repo;
  var busy = false;
  var note = '';
  var first = true;
  return showPop<(String, double, double)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        // "16.250" adalah enam belas ribu, bukan enam belas koma dua.
        final a = parseUnits(amt.text) ?? 0;
        final k = parseUnits(rt.text) ?? 0;
        final m = moneyOf(ctx);
        Future<void> fetch() async {
          final asked = cur;
          set(() {
            busy = true;
            note = '';
          });
          final q = await RateService.instance.quote(r, asked);
          if (!ctx.mounted) return;
          set(() {
            busy = false;
            // Mata uangnya diganti selagi menunggu.
            if (asked != cur) return;
            if (q == null) {
              note = 'Kurs belum bisa diambil. Periksa internet, atau isi sendiri.';
            } else {
              rt.text = _num(q.neat);
              note =
                  'Kurs tengah ${fdate(q.date)}. Kurs bank atau kartu bisa sedikit berbeda.';
            }
          });
          if (asked != cur && r.settings.autoRate) await fetch();
        }

        if (first) {
          first = false;
          if (r.settings.autoRate && rate == null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (ctx.mounted) fetch();
            });
          }
        }
        return AlertDialog(
          title: const Text('Mata uang asing'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                isExpanded: true,
                icon: const Icon(PhB.caretDown, size: 16),
                initialValue: cur,
                decoration: const InputDecoration(labelText: 'Mata uang'),
                items: [
                  for (final e in currencies.entries)
                    DropdownMenuItem(
                      value: e.key,
                      child: Text('${e.key}  ${e.value}'),
                    ),
                ],
                onChanged: (v) {
                  if (v == null || v == cur) return;
                  // Kurs mata uang sebelumnya tidak berlaku lagi.
                  set(() {
                    cur = v;
                    rt.clear();
                    note = '';
                  });
                  if (r.settings.autoRate && !busy) fetch();
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amt,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Nominal',
                  prefixText: '${currencies[cur]} ',
                ),
                onChanged: (_) => set(() {}),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: rt,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Kurs: 1 $cur = ... rupiah',
                ),
                onChanged: (_) => set(() => note = ''),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: LinkButton(
                  busy ? 'Mengambil kurs...' : 'Ambil kurs hari ini',
                  icon: PhB.arrowsClockwise,
                  onPressed: () {
                    if (!busy) fetch();
                  },
                ),
              ),
              if (note.isNotEmpty)
                Text(note, style: TextStyle(color: ctx.c.mute, fontSize: 13)),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: r.settings.autoRate,
                title: const Text('Ambil sendiri tiap kali'),
                subtitle: const Text('Hanya kode mata uangnya yang dikirim'),
                onChanged: (v) {
                  set(() => r.settings.autoRate = v);
                  r.saveSettings();
                  if (v && !busy && rt.text.isEmpty) fetch();
                },
              ),
              const SizedBox(height: 12),
              Text(
                '= ${m.tight((a * k).round())}',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Batal'),
            ),
            if (code != null)
              TextButton(
                onPressed: () => Navigator.pop(ctx, ('', 0.0, 0.0)),
                child: const Text('Lepas'),
              ),
            FilledButton(
              onPressed: a > 0 && k > 0
                  ? () => Navigator.pop(ctx, (cur, a, k))
                  : null,
              child: const Text('Pakai'),
            ),
          ],
        );
      },
    ),
  );
}

String _num(double v) => v == v.roundToDouble()
    ? v.toInt().toString()
    : v.toString().replaceAll('.', ',');

// ================================================================ split

/// Editor pecahan kategori. Mengembalikan daftar split (kosong = batal split).
Future<List<TxSplit>?> editSplits(
  BuildContext context, {
  required int total,
  required List<TxSplit> initial,
  String? fallbackCategory,
}) {
  final r = context.repo;
  final cats = r.treeOf(TxKind.expense);
  final items = initial.isNotEmpty
      ? [for (final s in initial) TxSplit(s.categoryId, s.amount)]
      : [
          TxSplit(fallbackCategory ?? cats.first.id, total),
          TxSplit(
            (cats
                        .where((c) => c.id != fallbackCategory)
                        .skip(fallbackCategory == null ? 1 : 0)
                        .firstOrNull ??
                    cats.first)
                .id,
            0,
          ),
        ];
  final ctrls = [
    for (final s in items) TextEditingController(text: fmtInput(s.amount)),
  ];
  return showPanel<List<TxSplit>>(
    context,
    (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final m = moneyOf(ctx);
        for (var i = 0; i < items.length; i++) {
          items[i].amount = parseAmount(ctrls[i].text);
        }
        final sum = items.fold(0, (a, s) => a + s.amount);
        final left = total - sum;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PanelHeader(
              'Bagi transaksi',
              subtitle: 'Total ${m.tight(total)} dibagi ke beberapa kategori',
            ),
            panelBody([
              for (var i = 0; i < items.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 5,
                        child: DropdownButtonFormField<String>(
                          isExpanded: true,
                          icon: const Icon(PhB.caretDown, size: 16),
                          initialValue:
                              cats.any((c) => c.id == items[i].categoryId)
                              ? items[i].categoryId
                              : null,
                          decoration: const InputDecoration(isDense: true),
                          items: [
                            for (final c in cats)
                              DropdownMenuItem(
                                value: c.id,
                                child: Row(
                                  children: [
                                    if (c.parentId != null)
                                      const SizedBox(width: 16),
                                    Glyph(
                                      c.icon,
                                      size: 18,
                                      color: toneOf(c.color, dark: ctx.c.dark),
                                    ),
                                    const SizedBox(width: 8),
                                    Flexible(
                                      child: Text(
                                        c.name,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                          onChanged: (v) => set(
                            () =>
                                items[i].categoryId = v ?? items[i].categoryId,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(flex: 4, child: moneyField(ctx, ctrls[i], '')),
                      IconButton(
                        tooltip: 'Hapus baris',
                        onPressed: items.length <= 2
                            ? null
                            : () => set(() {
                                items.removeAt(i);
                                ctrls.removeAt(i);
                              }),
                        icon: const Icon(PhB.x),
                      ),
                    ],
                  ),
                ),
              Row(
                children: [
                  TextButton.icon(
                    onPressed: () => set(() {
                      items.add(TxSplit(cats.first.id, left > 0 ? left : 0));
                      ctrls.add(
                        TextEditingController(
                          text: fmtInput(left > 0 ? left : 0),
                        ),
                      );
                    }),
                    icon: const Icon(PhB.plus),
                    label: const Text('Tambah bagian'),
                  ),
                  const Spacer(),
                  Text(
                    left == 0
                        ? 'Pas'
                        : left > 0
                        ? 'Sisa ${m.tight(left)}'
                        : 'Lebih ${m.tight(-left)}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: left == 0 ? ctx.c.income : ctx.c.expense,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(ctx, <TxSplit>[]),
                      child: const Text('Hapus split'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: left != 0
                          ? null
                          : () => Navigator.pop(
                              ctx,
                              items.where((s) => s.amount > 0).toList(),
                            ),
                      child: const Text('Simpan'),
                    ),
                  ),
                ],
              ),
            ]),
          ],
        );
      },
    ),
  );
}

// ================================================================ foto struk

Future<void> showReceipt(BuildContext context, String ref) => showPop(
  context: context,
  builder: (ctx) => Dialog(
    clipBehavior: Clip.antiAlias,
    child: Stack(
      children: [
        InteractiveViewer(child: receiptImage(ref, fit: BoxFit.contain)),
        Positioned(
          top: 8,
          right: 8,
          child: IconButton.filledTonal(
            tooltip: 'Tutup',
            onPressed: () => Navigator.pop(ctx),
            icon: const Icon(PhB.x),
          ),
        ),
      ],
    ),
  ),
);

enum ProofAction { view, read, scan, camera, file, remove }

/// Menanyakan apa yang dilakukan dengan bukti transaksi. Di komputer tanpa
/// kamera langsung ke pemilih berkas, karena tidak ada yang perlu dipilih.
Future<ProofAction?> askProof(
  BuildContext context, {
  required bool attached,
  bool scan = false,
}) async {
  final cam = canUseCamera;
  if (!attached && !cam && !scan) return ProofAction.file;
  final items = <(ProofAction, IconData, String)>[
    if (attached) (ProofAction.view, PhR.eye, 'Lihat bukti'),
    if (scan && attached)
      (ProofAction.read, PhR.scan, 'Baca bukti ini, isi otomatis'),
    if (scan) (ProofAction.scan, PhR.scan, 'Scan struk, isi otomatis'),
    if (cam) (ProofAction.camera, PhR.camera, 'Ambil foto'),
    (
      ProofAction.file,
      PhB.image,
      cam
          ? 'Pilih dari galeri'
          : attached
          ? 'Ganti dengan gambar lain'
          : 'Lampirkan gambar saja',
    ),
    if (attached) (ProofAction.remove, PhR.trash, 'Lepas bukti'),
  ];
  return showModalBottomSheet<ProofAction>(
    context: context,
    sheetAnimationStyle: Motion.sheet,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Bukti transaksi'),
              subtitle: Text('Struk, nota, atau tangkapan layar transfer'),
            ),
            for (final (a, icon, label) in items)
              ListTile(
                leading: Icon(icon),
                title: Text(label),
                onTap: () => Navigator.pop(ctx, a),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Mengambil gambar bukti untuk catatan [id]. Null bila dibatalkan atau gagal.
Future<String?> pickProof(
  BuildContext context,
  String id, {
  required bool camera,
}) async {
  try {
    return await pickReceipt(id, camera: camera);
  } catch (e) {
    if (context.mounted) {
      toast(context, 'Bukti tidak bisa dilampirkan. ${friendlyError(e)}');
    }
    return null;
  }
}

// ================================================================ laporan PDF

Future<void> openReport(BuildContext context) async {
  final r = context.repo;
  final now = DateTime.now();
  final s = r.settings;
  // Nama bulan mengikuti awal periodenya, sama seperti judul Beranda, supaya
  // tetap cocok bila bulan dimulai dari tanggal gajian.
  DateRange monthOf(int back) => periodRange(
    PeriodType.month,
    -back,
    now,
    monthStart: s.monthStart,
    weekStart: s.weekStart,
  );
  String monthName(DateRange x) =>
      '${bulanPanjang[x.start.month - 1]} ${x.start.year}';
  final options = <(int, String)>[
    for (var i = 0; i < 6; i++) (i, 'Bulan ${monthName(monthOf(i))}'),
    (100, 'Tahun ${now.year}'),
    (101, 'Tahun ${now.year - 1}'),
  ];
  final pick = await choose<int>(context, 'Laporan PDF', options, -1);
  if (pick == null || !context.mounted) return;
  final yearly = pick >= 100;
  final DateRange range;
  final String title;
  if (yearly) {
    final y = pick == 100 ? now.year : now.year - 1;
    range = DateRange(DateTime(y, 1, 1), DateTime(y, 12, 31));
    title = 'Laporan Tahun $y';
  } else {
    range = monthOf(pick);
    title = 'Laporan ${monthName(range)}';
  }
  toast(context, 'Menyiapkan laporan…');
  try {
    final bytes = await buildReport(r, range, title: title, yearly: yearly);
    final name = '${title.toLowerCase().replaceAll(' ', '-')}.pdf';
    final ok = await saveFile(name, bytes, mime: 'application/pdf');
    if (ok && context.mounted) toast(context, 'Laporan disimpan: $name');
  } catch (e) {
    if (context.mounted) {
      toast(context, 'Gagal membuat laporan. ${friendlyError(e)}');
    }
  }
}
