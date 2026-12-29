import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/asset.dart' show loanKindOf, loanKinds;
import '../../domain/vehicle.dart';
import '../widgets/common.dart';
import 'form_parts.dart';
import 'input_parts.dart';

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
