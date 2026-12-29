import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/auto_rule.dart';
import '../../domain/habits.dart';
import '../../domain/quick_entry.dart';
import '../../domain/secrets.dart';
import '../../domain/spoken.dart';
import '../../platform/voice.dart';
import '../widgets/common.dart';
import '../widgets/txn_list.dart';
import 'csv_import_sheet.dart';
import 'form_parts.dart';
import 'voice_sheet.dart';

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
      bookId: defaultImportBook(r),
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
