import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/txn_links.dart';
import '../widgets/common.dart';
import 'form_parts.dart' show panelBody, parseAmount;
import 'input_parts.dart' show fmtInput, moneyField;

/// Mengelompokkan [list] menurut siapa yang mengganti (huruf besar/kecil
/// dianggap sama), urutannya mengikuti daftar. Yang tanpa nama paling bawah.
List<(String?, List<Txn>)> reimburseByPayer(Iterable<Txn> list) {
  final named = <String, (String?, List<Txn>)>{};
  final none = <Txn>[];
  for (final t in list) {
    final name = t.reimburseFrom;
    name == null
        ? none.add(t)
        : named.putIfAbsent(name.toLowerCase(), () => (name, [])).$2.add(t);
  }
  return [...named.values, if (none.isNotEmpty) (null, none)];
}

// ---------------------------------------------------------------- siapa yang mengganti

/// Menanyakan siapa yang akan mengganti. Null bila lembarnya ditutup saja.
/// [locked]: uangnya sudah masuk, jadi reimburse tidak bisa dilepas.
Future<({bool on, String? from})?> askReimbursePayer(
  BuildContext c, {
  String? from,
  bool active = false,
  bool locked = false,
}) => showPanel(
  c,
  (_) => ReimbursePayerSheet(from: from, active: active, locked: locked),
  maxWidth: 520,
);

class ReimbursePayerSheet extends StatefulWidget {
  const ReimbursePayerSheet({
    super.key,
    this.from,
    this.active = false,
    this.locked = false,
  });
  final String? from;
  final bool active, locked;
  @override
  State<ReimbursePayerSheet> createState() => _ReimbursePayerSheetState();
}

class _ReimbursePayerSheetState extends State<ReimbursePayerSheet> {
  late final name = TextEditingController(text: widget.from);

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  void _done(String? from) => Navigator.pop(context, (on: true, from: from));

  @override
  Widget build(BuildContext context) {
    final used = context.repo.reimbursePayers.take(8).toList();
    if (!used.any((x) => x.toLowerCase() == 'kantor')) used.add('Kantor');
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Reimburse', subtitle: 'Siapa yang akan mengganti?'),
        panelBody([
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final x in used)
                ActionChip(
                  label: Text(x, overflow: TextOverflow.ellipsis),
                  onPressed: () => _done(x),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: name,
            maxLength: 40,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onSubmitted: _done,
            decoration: const InputDecoration(
              labelText: 'Nama orang atau kantor (boleh kosong)',
              counterText: '',
            ),
          ),
          const SizedBox(height: 16),
          SheetAction(
            label: widget.active ? 'Simpan' : 'Jadikan reimburse',
            icon: PhB.check,
            onPressed: () => _done(name.text),
          ),
          if (widget.active && !widget.locked)
            Center(
              child: LinkButton(
                'Bukan reimburse',
                onPressed: () =>
                    Navigator.pop(context, (on: false, from: null)),
              ),
            ),
        ]),
      ],
    );
  }
}

// ---------------------------------------------------------------- catat penggantian

/// Mencatat uang penggantian untuk [t], seluruhnya atau dicicil.
Future<void> openReimbursePay(BuildContext c, Txn t) =>
    showPanel(c, (_) => ReimbursePaySheet(t), maxWidth: 520);

class ReimbursePaySheet extends StatefulWidget {
  const ReimbursePaySheet(this.txn, {super.key});
  final Txn txn;
  @override
  State<ReimbursePaySheet> createState() => _ReimbursePaySheetState();
}

class _ReimbursePaySheetState extends State<ReimbursePaySheet> {
  final amount = TextEditingController();
  String? account;
  bool _filled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    final r = context.repo;
    final t = widget.txn;
    amount.text = fmtInput(r.reimburseLeft(r.live(t)));
    // Dompet cicilan sebelumnya, kalau tidak dompet yang dipakai membayar.
    final list = _wallets;
    account =
        [
          r.reimbursementsOf(t.id).firstOrNull?.accountId,
          t.accountId,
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
    final t = r.txn(widget.txn.id);
    if (t == null || t.deleted || t.reimburse == 0) {
      toast(context, 'Catatan reimburse ini sudah tidak ada');
      return Navigator.pop(context);
    }
    final left = r.reimburseLeft(t);
    if (left == 0) {
      // Uangnya sudah tercatat semua; cukup tandai lunas.
      if (r.reimbursementsOf(t.id).isNotEmpty) {
        await settleReimburse(r, t, null);
      }
      if (!mounted) return;
      toast(context, 'Reimburse ini sudah diganti');
      return Navigator.pop(context);
    }
    final v = parseAmount(amount.text);
    if (v <= 0) return toast(context, 'Isi jumlahnya');
    if (v > left) return toast(context, 'Sisanya tinggal ${m.tight(left)}');
    await settleReimburse(r, t, account, amount: v);
    if (!mounted) return;
    toast(
      context,
      v == left ? 'Reimburse lunas' : 'Tercatat, sisa ${m.tight(left - v)}',
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final t = r.live(widget.txn);
    final paid = r.reimbursementsOf(t.id);
    final left = r.reimburseLeft(t);
    final mute = TextStyle(color: context.c.mute, fontSize: 13);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          'Catat penggantian',
          subtitle: [
            t.memo.isEmpty
                ? (r.category(t.categoryId)?.name ?? 'Reimburse')
                : t.memo,
            if (t.reimburseFrom != null) 'dari ${t.reimburseFrom}',
          ].join(', '),
        ),
        panelBody([
          if (paid.isNotEmpty) ...[
            for (final x in paid.reversed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${fdate(x.occurredAt)}, ${r.account(x.accountId)?.name ?? 'tanpa dompet'}',
                        overflow: TextOverflow.ellipsis,
                        style: mute,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      m(x.amount, sign: '+'),
                      style: TextStyle(
                        color: context.c.income,
                        fontWeight: FontWeight.w600,
                        fontFeatures: moneyFeatures,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
          ],
          Text(
            paid.isEmpty
                ? 'Belum diganti ${m.tight(left)}'
                : 'Sisa ${m.tight(left)} dari ${m.tight(t.amount)}',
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
                v > left
                    ? 'Lebih besar dari sisanya'
                    : v > 0 && v < left
                    ? 'Dicicil, masih sisa ${m.tight(left - v)} setelah ini'
                    : 'Dibayar sebagian? Ubah jumlahnya, sisanya tetap menunggu.',
                style: mute,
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
                DropdownMenuItem(value: a.id, child: Text(a.name)),
            ],
            onChanged: (v) => account = v,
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
