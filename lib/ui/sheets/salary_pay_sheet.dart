import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/salary.dart';
import '../widgets/common.dart';
import 'form_parts.dart' show panelBody, parseAmount, saveRow;
import 'input_parts.dart' show dateChip, fmtInput, moneyField;
import 'txn_detail.dart' show openTxnDetail;

/// Gaji dicicil: berapa yang sudah dibayar dan berapa sisanya.
Future<void> openSalaries(BuildContext c) =>
    showPanel(c, (_) => const SalaryList());

Future<void> openSalary(BuildContext c, String id) =>
    showPanel(c, (_) => SalaryDetail(id));

Future<void> openSalaryEditor(BuildContext c) =>
    showPanel(c, (_) => const SalaryEditor());

/// Mencatat uang gaji yang masuk untuk [s].
Future<void> openSalaryReceive(BuildContext c, Salary s) =>
    showPanel(c, (_) => SalaryReceiveSheet(s), maxWidth: 520);

const _color = 0xFF0CA678;

// ---------------------------------------------------------------- daftar

class SalaryList extends StatelessWidget {
  const SalaryList({super.key});
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader(
        'Gaji dicicil',
        subtitle: 'Pantau yang sudah dibayar dan sisanya',
      ),
      panelBody([
        if (context.repo.salaries.isEmpty)
          const EmptyState(
            icon: 'brief',
            title: 'Belum ada gaji dicicil',
            subtitle: 'Misalnya gaji 2 juta yang dibayar 800 ribu, 800 ribu, lalu 400 ribu',
          )
        else
          const SalaryCards(),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => openSalaryEditor(context),
          icon: const Icon(PhB.plus, size: 18),
          label: const Text('Tambah gaji'),
        ),
      ]),
    ],
  );
}

/// Kartu tiap gaji, yang belum lunas di atas.
class SalaryCards extends StatelessWidget {
  const SalaryCards({super.key, this.max});
  final int? max;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final all = [for (final s in r.salaries) salaryStateOf(r, s)];
    final list = [...all.where((s) => !s.done), ...all.where((s) => s.done)];
    final shown = max == null ? list : list.take(max!).toList();
    if (shown.isEmpty) {
      return const EmptyLine(
        icon: 'brief',
        text: 'Gaji yang dibayar bertahap bisa dipantau sisanya di sini',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, s) in shown.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          AppCard(
            key: ValueKey(s.salary.id),
            padding: const EdgeInsets.all(16),
            onTap: () => openSalary(context, s.salary.id),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const IconTile(icon: 'brief', color: _color, size: 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            s.salary.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            'Total ${m.tight(s.salary.amount)}',
                            style: TextStyle(color: c.mute, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Pill(
                      s.done ? 'Lunas' : '${s.percent}%',
                      color: s.done ? c.income : c.gold,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ProgressBar(value: s.ratio, color: c.income, height: 6),
                const SizedBox(height: 8),
                Text(
                  s.done
                      ? 'Sudah dibayar semua'
                      : 'Sudah dibayar ${m.tight(s.paid)}, sisa ${m.tight(s.left)}',
                  style: TextStyle(color: c.mute, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- rincian

class SalaryDetail extends StatelessWidget {
  const SalaryDetail(this.id, {super.key});
  final String id;

  Future<void> _link(BuildContext context, Salary s) async {
    final t = await showPanel<Txn>(
      context,
      (_) => _LinkSheet(s),
      maxWidth: 520,
    );
    if (t == null || !context.mounted) return;
    final r = context.repo;
    await r.upsert(r.live<Txn>(t)..salaryId = s.id);
    if (context.mounted) toast(context, 'Catatan dikaitkan ke ${s.name}');
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final s = r.byId(tSalaries, id);
    if (s is! Salary || s.deleted) return const SizedBox(height: 80);
    final m = moneyOf(context);
    final c = context.c;
    final st = salaryStateOf(r, s);
    final paid = r.salaryPayments(id);
    final mute = TextStyle(color: c.mute, fontSize: 13);
    final title = Theme.of(context).textTheme.titleSmall;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          s.name,
          subtitle: [
            'Total ${m.tight(s.amount)}',
            if (s.payer.isNotEmpty) 'dari ${s.payer}',
          ].join(' '),
          trailing: IconButton(
            tooltip: 'Ubah',
            onPressed: () =>
                showPanel(context, (_) => SalaryEditor(existing: s)),
            icon: Icon(PhR.pencilSimple, color: c.mute),
          ),
        ),
        panelBody([
          _PaidBoxes(st),
          const SizedBox(height: 12),
          ProgressBar(value: st.ratio, color: c.income, height: 10),
          const SizedBox(height: 6),
          Text(
            st.over > 0
                ? 'Lunas, dibayar lebih ${m.tight(st.over)}'
                : st.done
                ? 'Gaji ini sudah dibayar semua'
                : '${st.percent}% sudah dibayar',
            style: mute,
          ),
          if (!st.done) ...[
            const SizedBox(height: 16),
            SheetAction(
              label: 'Catat cicilan masuk',
              icon: PhB.arrowDownLeft,
              onPressed: () => openSalaryReceive(context, s),
            ),
          ],
          if (st.steps.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('Rencana cicilan', style: title),
            const SizedBox(height: 4),
            for (final x in st.steps) _StepRow(x),
            if (st.unplanned > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${m.tight(st.unplanned)} lagi belum dijadwalkan',
                  style: mute,
                ),
              ),
          ],
          const SizedBox(height: 20),
          Text('Uang yang sudah masuk', style: title),
          const SizedBox(height: 4),
          if (paid.isEmpty)
            const EmptyLine(
              icon: 'coins',
              text: 'Belum ada. Saldo dompet bertambah setelah cicilan dicatat',
            ),
          for (final t in paid)
            InkWell(
              key: ValueKey(t.id),
              borderRadius: context.look.small,
              onTap: () => openTxnDetail(context, t),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${fdate(t.occurredAt)}, ${r.account(t.accountId)?.name ?? 'tanpa dompet'}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      m(t.amount, sign: '+'),
                      style: TextStyle(
                        color: c.income,
                        fontWeight: FontWeight.w600,
                        fontFeatures: moneyFeatures,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          if (!st.done && salaryCandidates(r, s, DateTime.now()).isNotEmpty)
            LinkRow(
              child: LinkButton(
                'Kaitkan catatan yang sudah ada',
                icon: PhB.plus,
                onPressed: () => once(context, () => _link(context, s)),
              ),
            ),
          LinkRow(
            child: LinkButton(
              'Salin untuk bulan depan',
              icon: PhR.copy,
              onPressed: () => showPanel(
                context,
                (_) => SalaryEditor(template: nextSalary(s)),
              ),
            ),
          ),
        ]),
      ],
    );
  }
}

/// Dua angka utama: yang sudah dibayar dan yang belum.
class _PaidBoxes extends StatelessWidget {
  const _PaidBoxes(this.state);
  final SalaryState state;

  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final c = context.c;
    Widget box(String label, int v, Color color) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: c.dark ? .16 : .1),
        borderRadius: context.look.small,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: c.mute, fontSize: 13)),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              m(v),
              style: TextStyle(
                color: c.ink,
                fontSize: 20,
                fontWeight: FontWeight.w700,
                fontFeatures: moneyFeatures,
              ),
            ),
          ),
        ],
      ),
    );
    final done = box('Sudah dibayar', state.paid, c.income);
    final left = box('Belum dibayar', state.left, state.done ? c.mute : c.gold);
    if (isBigText(context)) {
      return Column(children: [done, const SizedBox(height: 10), left]);
    }
    return Row(
      children: [
        Expanded(child: done),
        const SizedBox(width: 10),
        Expanded(child: left),
      ],
    );
  }
}

class _StepRow extends StatelessWidget {
  const _StepRow(this.step);
  final SalaryStep step;
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final c = context.c;
    final late =
        !step.done &&
        step.date != null &&
        dayOf(step.date!).isBefore(dayOf(DateTime.now()));
    final (label, color) = step.done
        ? ('Lunas', c.income)
        : late
        ? ('Lewat tanggal', c.expense)
        : step.paid > 0
        ? ('Sebagian', c.gold)
        : ('Menunggu', c.mute);
    final info = [
      if (step.date case final d?) fdate(d) else 'Tanggal belum pasti',
      if (step.paid > 0 && !step.done) 'kurang ${m.tight(step.left)}',
    ].join(', ');
    final big = isBigText(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: step.done
                ? c.income.withValues(alpha: .16)
                : c.soft,
            child: step.done
                ? Icon(PhB.check, size: 16, color: c.income)
                : Text(
                    '${step.n}',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: c.mute,
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m(step.amount),
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontFeatures: moneyFeatures,
                  ),
                ),
                Text(info, style: TextStyle(color: c.mute, fontSize: 13)),
                if (big) ...[
                  const SizedBox(height: 4),
                  Pill(label, color: color),
                ],
              ],
            ),
          ),
          if (!big) ...[const SizedBox(width: 8), Pill(label, color: color)],
        ],
      ),
    );
  }
}

/// Memilih pemasukan yang sudah telanjur dicatat.
class _LinkSheet extends StatelessWidget {
  const _LinkSheet(this.salary);
  final Salary salary;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          'Kaitkan catatan',
          subtitle: 'Pemasukan mana yang termasuk ${salary.name}?',
        ),
        panelBody([
          for (final t in salaryCandidates(r, salary, DateTime.now()).take(30))
            ListTile(
              key: ValueKey(t.id),
              contentPadding: EdgeInsets.zero,
              title: Text(
                t.memo.isEmpty
                    ? (r.category(t.categoryId)?.name ?? 'Pemasukan')
                    : t.memo,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                '${fdate(t.occurredAt)}, ${r.account(t.accountId)?.name ?? 'tanpa dompet'}',
              ),
              trailing: Text(
                m(t.amount, sign: '+'),
                style: TextStyle(
                  color: context.c.income,
                  fontWeight: FontWeight.w600,
                  fontFeatures: moneyFeatures,
                ),
              ),
              onTap: () => Navigator.pop(context, t),
            ),
        ]),
      ],
    );
  }
}

// ---------------------------------------------------------------- catat uang masuk

class SalaryReceiveSheet extends StatefulWidget {
  const SalaryReceiveSheet(this.salary, {super.key});
  final Salary salary;
  @override
  State<SalaryReceiveSheet> createState() => _SalaryReceiveSheetState();
}

class _SalaryReceiveSheetState extends State<SalaryReceiveSheet> {
  final amount = TextEditingController();
  String? account;
  DateTime? day;
  bool _filled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final r = context.repo;
    final s = r.live(widget.salary);
    final st = salaryStateOf(r, s);
    amount.text = fmtInput(st.next?.left ?? st.left);
    final list = _wallets;
    account =
        [
          r.salaryPayments(s.id).firstOrNull?.accountId,
          r.mainAccount?.id,
        ].where((id) => list.any((a) => a.id == id)).firstOrNull ??
        list.firstOrNull?.id;
  }

  List<Account> get _wallets {
    final all = context.repo.accounts;
    final assets = all.where((a) => a.type == AccountType.asset).toList();
    return assets.isEmpty ? all : assets;
  }

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> save() async {
    final r = context.repo;
    final m = moneyOf(context);
    // Bisa sudah berubah dari perangkat lain selama lembar ini terbuka.
    final s = r.byId(tSalaries, widget.salary.id);
    if (s is! Salary || s.deleted) {
      toast(context, 'Gaji ini sudah dihapus');
      return Navigator.pop(context);
    }
    final left = salaryStateOf(r, s).left;
    if (left == 0) {
      toast(context, 'Gaji ini sudah lunas');
      return Navigator.pop(context);
    }
    final v = parseAmount(amount.text);
    if (v <= 0) return toast(context, 'Isi jumlahnya');
    if (v > left) return toast(context, 'Sisanya tinggal ${m.tight(left)}');
    final now = DateTime.now();
    final d = day;
    await receiveSalary(
      r,
      s,
      v,
      accountId: account,
      at: d == null
          ? now
          : DateTime(d.year, d.month, d.day, now.hour, now.minute),
    );
    if (!mounted) return;
    toast(
      context,
      v == left ? 'Gaji lunas dibayar' : 'Tercatat, sisa ${m.tight(left - v)}',
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final s = r.live(widget.salary);
    final st = salaryStateOf(r, s);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader('Catat cicilan masuk', subtitle: s.name),
        panelBody([
          Text(
            'Sudah dibayar ${m.tight(st.paid)}, sisa ${m.tight(st.left)}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          const SizedBox(height: 12),
          moneyField(context, amount, 'Jumlah yang masuk'),
          const SizedBox(height: 6),
          ListenableBuilder(
            listenable: amount,
            builder: (context, _) {
              final v = parseAmount(amount.text);
              return Text(
                v > st.left
                    ? 'Lebih besar dari sisanya'
                    : v == st.left
                    ? 'Setelah ini gajinya lunas'
                    : 'Setelah ini masih sisa ${m.tight(st.left - v)}',
                style: TextStyle(color: context.c.mute, fontSize: 13),
              );
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            isExpanded: true,
            icon: const Icon(PhB.caretDown, size: 16),
            initialValue: account,
            decoration: const InputDecoration(labelText: 'Masuk ke dompet'),
            items: [
              for (final a in _wallets)
                DropdownMenuItem(
                  value: a.id,
                  child: Text(a.name, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => account = v,
          ),
          const SizedBox(height: 12),
          dateChip(
            context,
            'Diterima',
            day ?? DateTime.now(),
            (d) => setState(() => day = d),
            clearable: false,
          ),
          const SizedBox(height: 16),
          SheetAction(
            label: 'Simpan',
            icon: PhB.check,
            onPressed: () => once(this, save),
          ),
        ]),
      ],
    );
  }
}

// ---------------------------------------------------------------- isi dan ubah

/// Satu baris cicilan yang sedang diisi.
class _PartRow {
  _PartRow(SalaryPart p)
    : date = p.date,
      amount = TextEditingController(text: fmtInput(p.amount));
  final TextEditingController amount;
  DateTime? date;
  int get value => parseAmount(amount.text);
}

class SalaryEditor extends StatefulWidget {
  const SalaryEditor({super.key, this.existing, this.template});
  final Salary? existing;

  /// Isian awal untuk gaji baru, mis. salinan bulan lalu.
  final Salary? template;
  @override
  State<SalaryEditor> createState() => _SalaryEditorState();
}

class _SalaryEditorState extends State<SalaryEditor> {
  static const _maxParts = 24;
  late final Salary? _from = widget.existing ?? widget.template;
  late final Json _opened = widget.existing?.toJson() ?? const {};
  late final name = TextEditingController(
    text: _from?.name ?? salaryName(DateTime.now()),
  );
  late final payer = TextEditingController(text: _from?.payer);
  late final amount = TextEditingController(text: fmtInput(_from?.amount ?? 0));
  late final List<_PartRow> parts = [
    for (final p in _from?.parts ?? const <SalaryPart>[]) _PartRow(p),
  ];

  @override
  void dispose() {
    for (final x in [name, payer, amount, ...parts.map((p) => p.amount)]) {
      x.dispose();
    }
    super.dispose();
  }

  int get _total => parseAmount(amount.text);
  int get _sum => parts.fold(0, (a, p) => a + p.value);

  /// Cicilan baru diisi sisanya; tanggalnya diatur sendiri.
  void _add() {
    if (parts.length >= _maxParts) {
      return toast(context, 'Paling banyak $_maxParts cicilan');
    }
    final rest = _total - _sum;
    setState(() => parts.add(_PartRow(SalaryPart(rest > 0 ? rest : 0))));
  }

  void _drop(_PartRow p) {
    setState(() => parts.remove(p));
    // Kolomnya masih terpasang sampai gambar berikutnya.
    WidgetsBinding.instance.addPostFrameCallback((_) => p.amount.dispose());
  }

  Future<void> save() async {
    final r = context.repo;
    final n = name.text.trim();
    final total = _total;
    if (n.isEmpty) return toast(context, 'Isi nama gajinya');
    if (total <= 0) return toast(context, 'Isi gaji seluruhnya');
    final plan = [
      for (final p in parts)
        if (p.value > 0) SalaryPart(p.value, date: p.date),
    ];
    final extra = plannedSum(plan) - total;
    if (extra > 0) {
      return toast(
        context,
        'Jumlah cicilan lebih ${moneyOf(context)(extra)} dari gajinya',
      );
    }
    final old = widget.existing;
    final mine = Salary(
      id: old?.id ?? widget.template?.id ?? newId(),
      name: n,
      payer: payer.text.trim(),
      amount: total,
      parts: sortParts(plan),
      createdAt: old?.createdAt,
      extra: {...?old?.extra},
    );
    // Yang diubah dari perangkat lain selama lembar ini terbuka tidak hilang.
    final s = old == null
        ? mine
        : Salary.fromJson(
            mergeEdits(_opened, mine.toJson(), r.live(old).toJson()),
          );
    await r.upsert(s);
    if (!mounted) return;
    final nav = Navigator.of(context)..pop();
    if (old == null) openSalary(nav.context, s.id).ignore();
  }

  Future<void> _delete() async {
    final s = widget.existing!;
    final r = context.repo;
    final had = r.salaryPayments(s.id).isNotEmpty;
    final ok = await showPop<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Hapus gaji ini?'),
        content: Text(
          had
              ? 'Uang yang sudah masuk tetap tercatat di Riwayat. Hanya rencana dan sisanya yang dihapus.'
              : 'Rencana cicilannya ikut dihapus.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: c.c.expense),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await removeSalary(r, s);
    if (!mounted) return;
    // Tutup juga rinciannya.
    Navigator.of(context)
      ..pop()
      ..maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final c = context.c;
    final gaji = r.byPath(TxKind.income, 'Gaji')?.id;
    // Gaji yang juga berulang otomatis akan masuk dua kali.
    final twice =
        widget.existing == null &&
        gaji != null &&
        r.recurring.any(
          (x) =>
              x.active &&
              x.kind == TxKind.income &&
              (x.categoryId == gaji || r.parentMap[x.categoryId] == gaji),
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          widget.existing == null ? 'Gaji dicicil' : 'Ubah gaji',
          subtitle: 'Saldo baru bertambah saat cicilannya dicatat masuk',
        ),
        panelBody([
          TextField(
            controller: name,
            maxLength: 60,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Nama',
              hintText: 'Contoh: Gaji Desember',
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: payer,
            maxLength: 40,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'Dari siapa (boleh kosong)',
              hintText: 'Contoh: Kantor',
              counterText: '',
            ),
          ),
          const SizedBox(height: 10),
          moneyField(context, amount, 'Gaji seluruhnya'),
          const SizedBox(height: 18),
          Text(
            'Rencana cicilan',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 2),
          Text(
            'Boleh dikosongkan kalau belum tahu dibayar berapa kali.',
            style: TextStyle(color: c.mute, fontSize: 13),
          ),
          for (final (i, p) in parts.indexed)
            Padding(
              key: ObjectKey(p),
              padding: const EdgeInsets.only(top: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: moneyField(
                          context,
                          p.amount,
                          'Cicilan ke-${i + 1}',
                        ),
                      ),
                      IconButton(
                        tooltip: 'Hapus cicilan ke-${i + 1}',
                        onPressed: () => _drop(p),
                        icon: Icon(PhR.trash, color: c.mute),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  dateChip(
                    context,
                    'Tanggal dibayar',
                    p.date,
                    (d) => setState(() => p.date = d),
                    clear: 'Belum pasti',
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          ListenableBuilder(
            listenable: Listenable.merge([
              amount,
              for (final p in parts) p.amount,
            ]),
            builder: (context, _) {
              final rest = _total - _sum;
              if (parts.isEmpty || _total == 0) return const SizedBox.shrink();
              return Text(
                rest == 0
                    ? 'Pas, semua cicilan berjumlah ${m.tight(_total)}'
                    : rest > 0
                    ? '${m.tight(rest)} lagi belum dijadwalkan'
                    : 'Lebih ${m.tight(-rest)} dari gajinya',
                style: TextStyle(
                  color: rest < 0 ? c.expense : c.mute,
                  fontSize: 13,
                ),
              );
            },
          ),
          LinkRow(
            child: LinkButton(
              'Tambah cicilan',
              icon: PhB.plus,
              onPressed: _add,
            ),
          ),
          if (twice)
            Text(
              'Gajimu juga tercatat otomatis lewat Tagihan & langganan. Jeda dulu di sana supaya tidak masuk dua kali.',
              style: TextStyle(color: c.gold, fontSize: 13),
            ),
          saveRow(
            context,
            onSave: save,
            onDelete: widget.existing == null ? null : _delete,
          ),
        ]),
      ],
    );
  }
}
