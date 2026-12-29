import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/icons.dart';
import '../../core/ph.dart';
import '../../core/presets.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/seed.dart';
import '../../domain/invest.dart' show fmtUnits, parseUnits;
import '../../domain/pocket.dart';
import '../../domain/reconcile.dart' show keepChecked;
import '../widgets/common.dart';
import 'form_parts.dart';
import 'input_parts.dart' show fmtInput, moneyField;
import 'invest_parts.dart' show decimalField;
import 'pocket_sheet.dart' show openPockets;

class AccountEditor extends StatefulWidget {
  const AccountEditor({super.key, this.existing, this.kind = 'bank'});
  final Account? existing;

  /// Jenis awal untuk dompet baru.
  final String kind;
  @override
  State<AccountEditor> createState() => _AccountEditorState();
}

class _AccountEditorState extends State<AccountEditor> {
  late Account a = widget.existing == null
      ? (Account(
          id: newId(),
          name: '',
          icon: kindOf(widget.kind).icon,
          color: palette[3],
          sort: context.repo.accounts.length,
        )..kind = widget.kind)
      : Account.fromJson(widget.existing!.toJson());
  late final name = TextEditingController(text: a.name);
  late final init = TextEditingController(
    text: a.initialBalance == 0 ? '' : fmtInput(a.initialBalance.abs()),
  );
  late final limit = TextEditingController(
    text: a.creditLimit == 0 ? '' : fmtInput(a.creditLimit),
  );

  late final number = TextEditingController(text: groupNumber(a.number));

  late final buyFee = TextEditingController(text: _percent(a.buyFee));
  late final sellFee = TextEditingController(text: _percent(a.sellFee));
  static String _percent(double v) => v <= 0 ? '' : fmtUnits(v, digits: 3);

  late bool main = a.main;

  @override
  void dispose() {
    for (final c in [name, init, limit, number, buyFee, sellFee]) {
      c.dispose();
    }
    super.dispose();
  }

  void _setKind(String k) {
    final kind = kindOf(k);
    setState(() {
      final iconWasKind = accountKinds.any((x) => x.icon == a.icon);
      a.kind = k;
      a.type = kind.liability ? AccountType.liability : AccountType.asset;
      // Pindah ke kartu kredit: nomor lengkap tidak ikut terbawa.
      final max = numberFieldOf(k)?.max;
      final typed = cleanNumber(number.text);
      if (max != null && typed.length > max) {
        number.text = typed.substring(typed.length - max);
      }
      if (iconWasKind || widget.existing == null) a.icon = kind.icon;
    });
  }

  Widget _dayField(String label, int value, ValueChanged<int> on) =>
      DropdownButtonFormField<int>(
        isExpanded: true,
        icon: const Icon(PhB.caretDown, size: 16),
        initialValue: value,
        decoration: InputDecoration(labelText: label),
        items: [
          const DropdownMenuItem(value: 0, child: Text('Tidak diatur')),
          for (var d = 1; d <= 31; d++)
            DropdownMenuItem(value: d, child: Text('Tanggal $d')),
        ],
        onChanged: (v) => setState(() => on(v ?? 0)),
      );

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final kind = kindOf(a.kind);
    final presets = accountPresets.where((p) => p.$2 == a.kind).toList();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(widget.existing == null ? 'Dompet baru' : 'Ubah dompet'),
        panelBody([
          Text(
            'Jenis',
            style: TextStyle(
              color: context.c.mute,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in accountKinds)
                ChoiceChip(
                  avatar: Glyph(
                    k.icon,
                    size: 16,
                    color: a.kind == k.key ? context.c.brand : context.c.mute,
                  ),
                  label: Text(k.label),
                  selected: a.kind == k.key,
                  showCheckmark: false,
                  onSelected: (_) => _setKind(k.key),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: name,
            maxLength: 30,
            decoration: InputDecoration(
              labelText: 'Nama dompet',
              hintText: presets.isEmpty
                  ? 'Contoh: Dompet harian'
                  : 'Contoh: ${presets.first.$1}',
              counterText: '',
            ),
          ),
          if (presets.isNotEmpty && widget.existing == null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final p in presets)
                  ActionChip(
                    avatar: AccountBadge(
                      Account(id: '', name: p.$1, color: p.$3, icon: kind.icon),
                      size: 22,
                    ),
                    label: Text(p.$1),
                    onPressed: () => setState(() {
                      name.text = p.$1;
                      a.color = p.$3;
                    }),
                  ),
              ],
            ),
          ],
          if (numberFieldOf(a.kind) case final f?) ...[
            const SizedBox(height: 12),
            TextField(
              controller: number,
              // Nomor akun investasi atau dompet lain bisa berhuruf.
              keyboardType: a.kind == 'investment' || a.kind == 'other'
                  ? TextInputType.text
                  : TextInputType.phone,
              autocorrect: false,
              enableSuggestions: false,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[0-9A-Za-z+ .-]')),
                LengthLimitingTextInputFormatter(f.max),
              ],
              decoration: InputDecoration(
                labelText: '${f.label} (boleh kosong)',
                hintText: f.hint,
                suffixIcon: ListenableBuilder(
                  listenable: number,
                  builder: (context, _) => cleanNumber(number.text).length < 5
                      ? const SizedBox.shrink()
                      : IconButton(
                          tooltip: 'Salin nomor',
                          icon: const Icon(PhR.copy, size: 20),
                          onPressed: () async {
                            await Clipboard.setData(
                              ClipboardData(text: cleanNumber(number.text)),
                            );
                            if (context.mounted) {
                              toast(context, 'Nomor disalin');
                            }
                          },
                        ),
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          moneyField(
            context,
            init,
            kind.liability ? 'Tagihan/utang saat ini' : 'Saldo awal',
            helper: a.kind == 'investment'
                ? 'Isi uang yang belum dibelikan saja. Nilai asetnya dihitung di Investasi.'
                : null,
          ),
          if (a.kind == 'investment') ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: decimalField(buyFee, 'Biaya beli', suffix: '%'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: decimalField(sellFee, 'Biaya jual', suffix: '%'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Boleh kosong. Dipakai untuk mengisi biaya otomatis saat jual beli. Lihat angkanya di aplikasi investasimu.',
              style: TextStyle(color: context.c.mute, fontSize: 13),
            ),
          ],
          if (kind.liability) ...[
            const SizedBox(height: 10),
            moneyField(context, limit, 'Limit kredit'),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _dayField(
                    'Cetak tagihan',
                    a.statementDay,
                    (v) => a.statementDay = v,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _dayField(
                    'Jatuh tempo',
                    a.dueDay,
                    (v) => a.dueDay = v,
                  ),
                ),
              ],
            ),
          ],
          if (widget.existing != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Saldo sekarang: ${m.tight(r.balanceOf(widget.existing!))}',
                style: TextStyle(color: context.c.mute),
              ),
            ),
          if (widget.existing case final old? when canSplit(a))
            LinkRow(
              child: LinkButton(
                pocketsOf(r.live(old)).isEmpty
                    ? 'Bagi saldo ke kantong'
                    : '${pocketsOf(r.live(old)).length} kantong',
                icon: PhR.arrowsSplit,
                onPressed: () => openPockets(context, old),
              ),
            ),
          if (r.accounts.length > 1 || widget.existing == null)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Dompet utama'),
              subtitle: const Text('Dipilih lebih dulu saat mencatat'),
              value: main,
              onChanged: (v) => setState(() => main = v),
            ),
          IconColorPicker(
            icons: accountIconKeys,
            icon: a.icon,
            color: a.color,
            onIcon: (v) => setState(() => a.icon = v),
            onColor: (v) => setState(() => a.color = v),
          ),
          saveRow(
            context,
            onSave: () async {
              if (name.text.trim().isEmpty) {
                return toast(context, 'Isi nama dompet');
              }
              final v = parseAmount(init.text);
              final old = widget.existing;
              // Kolomnya tanpa tanda. Bila angkanya tidak diubah, tandanya
              // tetap (dompet minus, kartu kredit lebih bayar).
              final bal =
                  old != null &&
                      old.type == a.type &&
                      old.initialBalance.abs() == v
                  ? old.initialBalance
                  : a.type == AccountType.liability
                  ? -v
                  : v;
              if (widget.existing == null ||
                  bal != widget.existing!.initialBalance) {
                // Saldo diisi sendiri: jangan ikut dinolkan saat hapus contoh.
                a.extra.remove('sample_balance');
                if (bal != 0) a.extra['own_balance'] = true;
              }
              a
                ..name = name.text.trim()
                ..number = numberFieldOf(a.kind) == null ? '' : number.text
                ..initialBalance = bal
                ..creditLimit = kind.liability ? parseAmount(limit.text) : 0;
              final invests = a.kind == 'investment';
              a
                ..buyFee = invests ? (parseUnits(buyFee.text) ?? 0) : 0
                ..sellFee = invests ? (parseUnits(sellFee.text) ?? 0) : 0;
              if (a.buyFee > 100 || a.sellFee > 100) {
                return toast(context, 'Biaya paling banyak 100%');
              }
              a.main = main;
              // Kantong diatur di lembarnya sendiri, yang bisa dibuka dari sini.
              if (old != null) {
                a.pockets = r.live(old).pockets;
                keepChecked(r.live(old), a);
              }
              await r.upsert(a);
              // Hanya satu dompet utama.
              if (main) await r.setMainAccount(a.id);
              if (context.mounted) Navigator.pop(context);
            },
            onDelete: widget.existing == null
                ? null
                : () async {
                    if (r.allTxns.any(
                          (t) => t.accountId == a.id || t.toAccountId == a.id,
                        ) ||
                        r.recurring.any(
                          (x) => x.accountId == a.id || x.toAccountId == a.id,
                        )) {
                      return toast(
                        context,
                        'Dompet dipakai catatan atau tagihan berulang, tidak bisa dihapus',
                      );
                    }
                    if (r.investments.any((i) => i.accountId == a.id)) {
                      return toast(
                        context,
                        'Masih ada aset investasi yang disimpan di dompet ini',
                      );
                    }
                    await r.remove(widget.existing!);
                    if (context.mounted) Navigator.pop(context);
                  },
          ),
        ]),
      ],
    );
  }
}
