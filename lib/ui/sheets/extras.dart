import 'dart:math' show max, min;

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/icons.dart';
import '../../core/ph.dart';
import '../../core/presets.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/calc.dart';
import '../../domain/extras.dart';
import '../../domain/invest.dart';
import '../../domain/secrets.dart';
import '../../platform/attach.dart';
import '../../platform/files.dart';
import '../../platform/report.dart';
import '../widgets/common.dart';
import '../widgets/txn_list.dart';
import '../../data/txn_links.dart';
import 'managers.dart';
import 'plans.dart';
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

/// Tandai pengeluaran reimburse sudah diganti, lalu catat uang masuknya.
Future<void> markReimbursed(BuildContext context, Txn t) async {
  final r = context.repo;
  if (reimburseIncomeOf(r, t.id) != null) {
    // Penggantiannya sudah dicatat; cukup tandai, jangan catat uang masuk lagi.
    await settleReimburse(r, t, null);
    if (context.mounted) toast(context, 'Reimburse ini sudah diganti');
    return;
  }
  final assets = r.accounts.where((a) => a.type == AccountType.asset).toList();
  final acc = await chooseAccount(
    context,
    'Uang penggantian masuk ke',
    assets.isEmpty ? r.accounts : assets,
  );
  if (acc == null || !context.mounted) return;
  await settleReimburse(r, t, acc.id);
  if (context.mounted) toast(context, 'Diganti, uang masuk ke ${acc.name}');
}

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
    final total = pending.fold(0, (s, t) => s + t.amount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: context.c.soft,
            borderRadius: BorderRadius.circular(16),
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
                        fontSize: 12.5,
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
                onPressed: () => markReimbursed(context, t),
                child: const Text('Diganti'),
              ),
            ],
          ),
        if (pending.length > max)
          Align(
            alignment: Alignment.centerLeft,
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
  late String? accountId = context.repo.accounts.firstOrNull?.id;
  final saved = <Txn>[];

  QuickParse? get parsed => parseQuick(text.text, context.repo.categories);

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
      accountId: accountId,
      occurredAt: DateTime.now(),
      memo: p.memo,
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
            decoration: const InputDecoration(
              hintText: 'makan siang 25rb',
              prefixIcon: Icon(PhB.lightning),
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
                'bensin 50rb',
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
            duration: const Duration(milliseconds: 180),
            child: p == null
                ? Container(
                    key: const ValueKey('empty'),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: context.c.soft,
                      borderRadius: BorderRadius.circular(16),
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
                      borderRadius: BorderRadius.circular(16),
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
                                '${p.kind == TxKind.income ? 'Pemasukan' : 'Pengeluaran'} · ${cat?.name ?? 'kategori Lainnya'}',
                                style: TextStyle(
                                  color: context.c.mute,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${p.kind == TxKind.income ? '+' : '−'}${m(p.amount)}',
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
            initialValue: accountId,
            decoration: const InputDecoration(labelText: 'Dari / ke akun'),
            items: [
              for (final a in r.accounts)
                DropdownMenuItem(value: a.id, child: Text(a.name)),
            ],
            onChanged: (v) => setState(() => accountId = v),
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
      () => noSpend(r.txns, now),
    );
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
          Text(
            ' hari',
            style: TextStyle(color: context.c.mute, fontSize: 12.5),
          ),
        ],
      ),
      child: Wrap(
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
                  fontSize: 11,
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
      ),
    );
    final first = h.first.$2, last = h.last.$2;
    final diff = last - first;
    return SectionCard(
      title: 'Kekayaan bersih 12 bulan',
      subtitle:
          '${diff >= 0 ? 'Naik' : 'Turun'} ${m(diff.abs())} sejak ${bulan[h.first.$1.month - 1]} ${h.first.$1.year}',
      child: LineChart(
        values: [for (final x in h) x.$2],
        labels: [for (final x in h) bulan[x.$1.month - 1]],
        color: diff >= 0 ? context.c.income : context.c.expense,
        height: 150,
        zeroBased: false,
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
                  borderRadius: BorderRadius.circular(14),
                  onTap: () =>
                      showPanel(context, (_) => AccountEditor(existing: a)),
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
                                          'Atur tanggal tagihan di pengaturan akun',
                                        ),
                                    style: TextStyle(
                                      color: context.c.mute,
                                      fontSize: 12.5,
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

// ================================================================ zakat

Future<void> openZakat(BuildContext c) =>
    showPanel(c, (_) => const ZakatSheet());

class ZakatSheet extends StatefulWidget {
  const ZakatSheet({super.key});
  @override
  State<ZakatSheet> createState() => _ZakatSheetState();
}

class _ZakatSheetState extends State<ZakatSheet> {
  late final gold = TextEditingController(
    text: fmtInput(context.repo.settings.goldPrice),
  );
  late final other = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final assets = r.accounts
        .where((a) => a.type == AccountType.asset)
        .fold<int>(0, (s, a) => s + max(0, r.balanceOf(a)));
    final liab = r.accounts
        .where((a) => a.type == AccountType.liability)
        .fold<int>(0, (s, a) => s - min(0, r.balanceOf(a)));
    final owe = r.debts
        .where((d) => d.kind == DebtKind.owe)
        .fold<int>(0, (s, d) => s + d.remaining);
    final invest = portfolio(r.investments, DateTime.now()).value;
    final z = zakatMaal(
      assets: assets + invest + parseAmount(other.text),
      debts: liab + owe,
      goldPricePerGram: parseAmount(gold.text),
    );
    Widget row(String l, String v, {bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l,
              style: TextStyle(
                color: bold ? context.c.ink : context.c.mute,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
          Text(
            v,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
              fontFeatures: moneyFeatures,
            ),
          ),
        ],
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Kalkulator zakat maal',
          subtitle: '2,5% dari harta bersih yang mencapai nisab 85 gram emas',
        ),
        panelBody([
          moneyField(context, gold, 'Harga emas per gram'),
          const SizedBox(height: 4),
          Text(
            'Cek harga emas hari ini (mis. Antam), lalu isi di sini.',
            style: TextStyle(color: context.c.faint, fontSize: 12),
          ),
          const SizedBox(height: 10),
          moneyField(context, other, 'Harta lain di luar aplikasi (opsional)'),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.c.soft,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                row('Saldo akun aset', m(assets)),
                if (invest > 0) row('Investasi', m(invest)),
                if (parseAmount(other.text) > 0)
                  row('Harta lain', m(parseAmount(other.text))),
                row('Utang & tagihan', '−${m(liab + owe)}'),
                const Divider(height: 18),
                row('Harta bersih', m(z.wealth), bold: true),
                row('Nisab (85 g emas)', z.nisab == 0 ? '—' : m(z.nisab)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: z.obligatory
                  ? LinearGradient(
                      colors: context.c.hero,
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : null,
              color: z.obligatory ? null : context.c.surface,
              border: z.obligatory ? null : Border.all(color: context.c.line),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              children: [
                DuoIcon(
                  iconOf('mosque'),
                  size: 30,
                  color: z.obligatory ? Colors.white : context.c.brand,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        z.nisab == 0
                            ? 'Isi harga emas dulu'
                            : z.obligatory
                            ? 'Zakat yang perlu dibayar'
                            : 'Belum mencapai nisab',
                        style: TextStyle(
                          color: z.obligatory ? Colors.white70 : context.c.mute,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        m(z.due),
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: z.obligatory ? Colors.white : context.c.ink,
                          fontFeatures: moneyFeatures,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Perhitungan ini perkiraan. Zakat maal wajib bila harta mencapai nisab dan sudah dimiliki satu tahun (haul).',
            style: TextStyle(color: context.c.faint, fontSize: 12),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    r.settings.goldPrice = parseAmount(gold.text);
                    await r.saveSettings();
                    if (context.mounted) toast(context, 'Harga emas disimpan');
                  },
                  child: const Text('Simpan harga emas'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: z.due <= 0
                      ? null
                      : () => once(context, () async {
                          final acc = await chooseAccount(
                            context,
                            'Bayar dari akun',
                            r.accounts
                                .where((a) => a.type == AccountType.asset)
                                .toList(),
                          );
                          if (acc == null || !context.mounted) return;
                          final cat = r
                              .categoriesOf(TxKind.expense)
                              .where(
                                (c) => c.name.toLowerCase().startsWith('zakat'),
                              )
                              .firstOrNull;
                          r.settings.goldPrice = parseAmount(gold.text);
                          await r.saveSettings();
                          await r.upsert(
                            Txn(
                              id: newId(),
                              bookId: _defaultBook(r),
                              kind: TxKind.expense,
                              amount: z.due,
                              categoryId: cat?.id,
                              accountId: acc.id,
                              occurredAt: DateTime.now(),
                              memo: 'Zakat maal',
                            ),
                          );
                          if (context.mounted) {
                            Navigator.pop(context);
                            toast(context, 'Pembayaran zakat dicatat');
                          }
                        }),
                  child: const Text('Catat pembayaran'),
                ),
              ),
            ],
          ),
        ]),
      ],
    );
  }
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

  /// Kolom tambahan (mis. dari Ekspor CSV Catatku sendiri): jenis, kategori, akun.
  int? colKind, colCat, colAcc;

  /// Kolom "Jam" dan "Buku" dari Ekspor CSV Catatku (dicocokkan persis).
  int? colTime, colBook;
  late String? accountId = context.repo.accounts.firstOrNull?.id;

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) _parse();
  }

  void _parse() {
    rows = parseCsv(text.text);
    colDate = colAmount = colMemo = colCredit = null;
    colKind = colCat = colAcc = colTime = colBook = null;
    if (rows.isEmpty) return setState(() {});
    final h = rows.first.map((e) => e.toLowerCase()).toList();
    int? find(List<String> keys) {
      for (var i = 0; i < h.length; i++) {
        if (keys.any(h[i].contains)) return i;
      }
      return null;
    }

    colDate = find(['tanggal', 'date', 'tgl', 'waktu']);
    colAmount = find([
      'jumlah',
      'amount',
      'nominal',
      'mutasi',
      'debet',
      'debit',
      'nilai',
    ]);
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
    ]);
    colKind = find(['jenis', 'tipe', 'type']);
    int? exact(List<String> keys) {
      final i = h.indexWhere((x) => keys.contains(x.trim()));
      return i < 0 ? null : i;
    }

    colTime = exact(['jam', 'time', 'pukul']);
    colBook = exact(['buku', 'book']);
    colCat = find(['kategori', 'category']);
    colAcc = find(['akun', 'account', 'dompet']);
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
  List<Txn> _built = const [];

  /// Hasil baca CSV, dihitung ulang hanya bila isi atau pilihan kolom berubah.
  List<Txn> _preview() {
    final from = (
      rows,
      context.repo.categories,
      (header, accountId),
      (colDate, colAmount, colMemo, colCredit),
    );
    if (from != _builtFrom) {
      _built = _build();
      _builtFrom = from;
    }
    return _built;
  }

  List<Txn> _build() {
    final r = context.repo;
    final out = <Txn>[];
    final cats = r.categories;
    final body = rows.skip(header ? 1 : 0).toList();
    String at(List<String> row, int? i) =>
        i != null && i < row.length ? row[i] : '';
    // Bila ada angka negatif di kolom jumlah, angka positif dianggap pemasukan.
    final signed = body.any(
      (row) => (parseLooseAmount(at(row, colAmount)) ?? 0) < 0,
    );
    for (final row in body) {
      final d = parseLooseDate(at(row, colDate));
      if (d == null) continue;
      final raw = at(row, colAmount);
      final v = parseLooseAmount(raw) ?? 0;
      final cr = (parseLooseAmount(at(row, colCredit)) ?? 0).abs();
      TxKind kind;
      int amount;
      if (colCredit != null) {
        if (v != 0) {
          kind = TxKind.expense;
          amount = v.abs();
        } else {
          kind = TxKind.income;
          amount = cr;
        }
      } else {
        amount = v.abs();
        final isCr = RegExp(r'\bCR\b', caseSensitive: false).hasMatch(raw);
        kind = isCr || (signed && v > 0) ? TxKind.income : TxKind.expense;
      }
      if (amount == 0) continue;
      // Kolom "Jenis" (Ekspor CSV Catatku): jangan jadikan pendapatan sebagai
      // pengeluaran. Transfer dilewati karena butuh dua akun.
      final jenis = at(row, colKind).toLowerCase();
      if (jenis.contains('transfer')) continue;
      if (RegExp(r'pendapatan|pemasukan|income').hasMatch(jenis)) {
        kind = TxKind.income;
      } else if (RegExp(r'pengeluaran|expense').hasMatch(jenis)) {
        kind = TxKind.expense;
      }
      final memo = at(row, colMemo);
      final guess = parseQuick('$memo 1', cats);
      final catName = at(row, colCat);
      final hm = RegExp(r'^(\d{1,2})[:.](\d{2})').firstMatch(at(row, colTime));
      final hour = hm == null ? 12 : int.parse(hm[1]!).clamp(0, 23);
      final minute = hm == null ? 0 : int.parse(hm[2]!).clamp(0, 59);
      final bookName = at(row, colBook).toLowerCase();
      final book = bookName.isEmpty
          ? null
          : r.books.where((b) => b.name.toLowerCase() == bookName).firstOrNull;
      final accName = at(row, colAcc).toLowerCase();
      out.add(
        Txn(
          id: newId(),
          bookId: book?.id ?? _defaultBook(r),
          kind: kind,
          amount: amount,
          categoryId:
              (catName.isEmpty ? null : r.byPath(kind, catName)?.id) ??
              (guess?.kind == kind ? guess?.categoryId : null),
          accountId:
              (accName.isEmpty
                  ? null
                  : r.accounts
                        .where((a) => a.name.toLowerCase() == accName)
                        .firstOrNull
                        ?.id) ??
              accountId,
          occurredAt: DateTime(d.year, d.month, d.day, hour, minute),
          memo: memo,
        ),
      );
    }
    for (final t in out) {
      t.categoryId ??=
          r
              .categoriesOf(t.kind)
              .where((c) => c.name == 'Lainnya')
              .firstOrNull
              ?.id ??
          r.fallbackCategory(t.kind)?.id;
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final cols = rows.isEmpty
        ? 0
        : rows.map((e) => e.length).reduce((a, b) => a > b ? a : b);
    final preview = rows.isEmpty ? <Txn>[] : _preview();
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
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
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
              decoration: const InputDecoration(labelText: 'Masukkan ke akun'),
              items: [
                for (final a in r.accounts)
                  DropdownMenuItem(value: a.id, child: Text(a.name)),
              ],
              onChanged: (v) => setState(() => accountId = v),
            ),
            const SizedBox(height: 12),
            Text(
              '${preview.length} transaksi terbaca · keluar ${m(sumKind(preview, TxKind.expense))} · masuk ${m(sumKind(preview, TxKind.income))}',
              style: TextStyle(
                color: context.c.mute,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
            for (final t in preview.take(4)) TxnTile(t),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: preview.isEmpty
                ? null
                : () => once(context, () async {
                    await r.upsertAll(preview);
                    if (context.mounted) {
                      Navigator.pop(context);
                      toast(context, '${preview.length} transaksi diimpor');
                    }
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
Future<(String, double, double)?> askForeign(
  BuildContext context, {
  String? code,
  double? amount,
  double? rate,
}) {
  var cur = code ?? 'USD';
  final amt = TextEditingController(text: amount == null ? '' : _num(amount));
  final rt = TextEditingController(text: rate == null ? '' : _num(rate));
  return showDialog<(String, double, double)>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        // "16.250" adalah enam belas ribu, bukan enam belas koma dua.
        final a = parseUnits(amt.text) ?? 0;
        final k = parseUnits(rt.text) ?? 0;
        final m = moneyOf(ctx);
        return AlertDialog(
          title: const Text('Mata uang asing'),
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
                onChanged: (v) => set(() => cur = v ?? cur),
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
                onChanged: (_) => set(() {}),
              ),
              const SizedBox(height: 12),
              Text(
                '= ${m((a * k).round())}',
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
          TxSplit(cats.length > 1 ? cats[1].id : cats.first.id, 0),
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
              subtitle: 'Total ${m(total)} dibagi ke beberapa kategori',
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
                          initialValue: items[i].categoryId,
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
                        ? 'Sisa ${m(left)}'
                        : 'Lebih ${m(-left)}',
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

Future<void> showReceipt(BuildContext context, String ref) => showDialog(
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
