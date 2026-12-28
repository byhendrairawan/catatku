/// Catat dari notifikasi bank: pengaturannya dan daftar yang menunggu.
library;

import 'dart:async';

import 'package:flutter/services.dart' show Uint8List;
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/bank_notice.dart';
import '../../domain/extras.dart' show parseQuick;
import '../../platform/incoming.dart';
import '../widgets/common.dart';
import 'managers.dart';
import 'txn_editor.dart';

Future<void> openBankInbox(BuildContext c) =>
    showPanel(c, (_) => const BankInboxSheet());

/// Memindahkan titipan layanan Android ke daftar yang menunggu.
Future<void> takeBankNotices(
  Repository r, {
  Future<List<RawBankNotice>> Function() take = BankNotices.take,
}) async {
  if (!r.settings.bankOn) return;
  final fresh = <BankNotice>[];
  for (final x in await take()) {
    final p = parseBankText(x.text);
    if (p == null || !bankApps.containsKey(x.app)) continue;
    fresh.add(
      BankNotice(
        id: newId(),
        app: x.app,
        kind: p.kind,
        amount: p.amount,
        memo: p.memo,
        at: x.at,
        text: clipText(x.text, 240),
      ),
    );
  }
  if (fresh.isEmpty || !r.settings.bankOn) return;
  r.settings.bankInbox = [...fresh.reversed, ...r.settings.bankInbox];
  await r.saveSettings();
}

/// Membuka lembar catat dari foto atau teks yang dibagikan aplikasi lain.
void openShared(BuildContext context, SharedItem item) {
  if (item.image case final Uint8List photo) {
    openTxnEditor(context, kind: TxKind.expense, photo: photo);
    return;
  }
  final r = context.repo;
  final text = item.text?.trim() ?? '';
  if (text.isEmpty) return;
  final bank = parseBankText(text);
  final quick = bank == null ? parseQuick(text, r.categories) : null;
  openTxnEditor(
    context,
    preset: Txn(
      id: newId(),
      bookId: r.defaultBookId,
      kind: bank?.kind ?? quick?.kind ?? TxKind.expense,
      amount: bank?.amount ?? quick?.amount ?? 0,
      categoryId: quick?.categoryId,
      occurredAt: DateTime.now(),
      memo: clipText(
        (bank?.memo ?? quick?.memo ?? text).replaceAll(RegExp(r'\s+'), ' '),
        120,
      ),
    ),
  );
}

class BankInboxSheet extends StatefulWidget {
  const BankInboxSheet({super.key});
  @override
  State<BankInboxSheet> createState() => _BankInboxSheetState();
}

class _BankInboxSheetState extends State<BankInboxSheet> {
  late final AppLifecycleListener _life;
  bool allowed = true;

  @override
  void initState() {
    super.initState();
    // Kembali dari pengaturan HP: izinnya mungkin baru diberikan.
    _life = AppLifecycleListener(onResume: _check);
    _check();
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final ok = await BankNotices.allowed();
    if (mounted && ok != allowed) setState(() => allowed = ok);
  }

  Future<void> _switch(bool on) => once(this, () async {
    final r = context.repo;
    await BankNotices.setOn(on);
    r.settings.bankOn = on;
    if (!on) r.settings.bankInbox = [];
    await r.saveSettings();
    await _check();
  });

  Future<void> _drop(BankNotice n) async {
    final r = context.repo;
    final all = r.settings.bankInbox;
    r.settings.bankInbox = [
      for (final x in all)
        if (x.id != n.id) x,
    ];
    await r.saveSettings();
  }

  void _saved(BankNotice n, Txn t) {
    final wallet = n.kind == TxKind.transfer ? t.toAccountId : t.accountId;
    if (wallet != null) rememberWallet(context.repo.settings, n.app, wallet);
    unawaited(_drop(n));
  }

  Future<void> _edit(BankNotice n) => openTxnEditor(
    context,
    preset: draftOf(context.repo, n, newId()),
    onSaved: (t) => _saved(n, t),
  );

  /// Langsung dicatat bila dompet dan kategorinya sudah dikenali.
  Future<void> _note(BankNotice n) => once(this, () async {
    final r = context.repo;
    final t = draftOf(r, n, newId());
    if (t.accountId == null || t.categoryId == null) return _edit(n);
    final messenger = ScaffoldMessenger.of(context);
    await r.upsert(t);
    if (!mounted) return;
    haptic(context);
    _saved(n, t);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('Tercatat'),
          action: SnackBarAction(
            label: 'Batalkan',
            onPressed: () {
              r.remove(r.live(t));
              r.settings.bankInbox = [n, ...r.settings.bankInbox];
              r.saveSettings();
            },
          ),
        ),
      );
  });

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final s = r.settings;
    final list = s.bankInbox;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Catat dari notifikasi bank'),
        panelBody([
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: s.bankOn,
            onChanged: _switch,
            title: const Text('Baca notifikasi bank'),
            subtitle: const Text(
              'Hanya dari aplikasi bank dan dompet digital yang dikenal. '
              'Dibaca di HP ini saja dan baru dicatat setelah kamu setujui.',
            ),
          ),
          if (s.bankOn && !allowed) ...[
            const SizedBox(height: 8),
            _Access(onDone: _check),
          ],
          if (s.bankOn && allowed && list.isEmpty) ...[
            const SizedBox(height: 12),
            const EmptyLine(
              icon: 'phone',
              text:
                  'Belum ada yang menunggu. Transaksi berikutnya dari aplikasi '
                  'bankmu akan muncul di sini.',
            ),
          ],
          for (final n in list)
            Padding(
              key: ValueKey(n.id),
              padding: const EdgeInsets.only(top: 12),
              child: _NoticeCard(
                notice: n,
                onNote: () => _note(n),
                onEdit: () => _edit(n),
                onDrop: () => _drop(n),
              ),
            ),
          if (list.length > 1) ...[
            const SizedBox(height: 8),
            LinkRow(
              child: LinkButton(
                'Abaikan semua',
                onPressed: () {
                  s.bankInbox = [];
                  r.saveSettings();
                },
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'Aplikasi yang dibaca: ${bankApps.values.toSet().join(', ')}.',
            style: TextStyle(fontSize: 12, color: context.c.mute),
          ),
        ]),
      ],
    );
  }
}

/// Langkah memberi akses notifikasi di pengaturan HP.
class _Access extends StatelessWidget {
  const _Access({required this.onDone});
  final VoidCallback onDone;

  Future<void> _go(BuildContext context, Future<bool> Function() open) async {
    if (!await open() && context.mounted) {
      toast(context, 'Buka Pengaturan HP, lalu cari "akses notifikasi"');
    }
  }

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(
      color: context.c.brandSoft,
      borderRadius: context.look.small,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Tinggal satu langkah: beri Catatku akses notifikasi di pengaturan HP.',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: context.c.ink,
          ),
        ),
        const SizedBox(height: 10),
        SheetAction(
          label: 'Beri akses',
          icon: PhB.caretRight,
          onPressed: () => _go(context, BankNotices.openAccess),
        ),
        const SizedBox(height: 10),
        Text(
          'Kalau pilihannya abu-abu, buka info aplikasi Catatku, ketuk titik '
          'tiga di kanan atas, lalu pilih "Izinkan setelan yang dibatasi".',
          style: TextStyle(fontSize: 13, color: context.c.mute),
        ),
        LinkRow(
          child: LinkButton(
            'Buka info aplikasi',
            onPressed: () => _go(context, BankNotices.openAppInfo),
          ),
        ),
      ],
    ),
  );
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({
    required this.notice,
    required this.onNote,
    required this.onEdit,
    required this.onDrop,
  });
  final BankNotice notice;
  final VoidCallback onNote, onEdit, onDrop;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final n = notice;
    final m = moneyOf(context);
    final t = draftOf(r, n, 'usul');
    final wallet = r.account(
      n.kind == TxKind.transfer ? t.toAccountId : t.accountId,
    );
    final category = r.category(t.categoryId);
    final twin = alreadyNoted(r, n);
    final about = [
      switch (n.kind) {
        TxKind.income => 'Uang masuk',
        TxKind.expense => category?.name ?? 'Kategori belum dipilih',
        TxKind.transfer => 'Isi saldo',
      },
      wallet?.name ?? 'dompet belum dipilih',
      '${relDay(n.at)} ${ftime(n.at)}',
    ].join(' · ');
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  n.memo.isEmpty ? n.appName : n.memo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: context.c.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                m(
                  n.amount,
                  sign: switch (n.kind) {
                    TxKind.income => '+',
                    TxKind.expense => '-',
                    TxKind.transfer => '',
                  },
                ),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: context.c.ink,
                ),
              ),
              const SizedBox(width: 6),
            ],
          ),
          const SizedBox(height: 2),
          Text(about, style: TextStyle(fontSize: 13, color: context.c.mute)),
          if (n.text.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              n.text.replaceAll('\n', ' · '),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: context.c.mute),
            ),
          ],
          if (twin != null) ...[
            const SizedBox(height: 6),
            Text(
              'Mungkin sudah tercatat: ${twin.memo.isEmpty ? 'jumlah yang sama' : clipText(twin.memo, 40)}, ${fshort(twin.occurredAt)}.',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.c.gold,
              ),
            ),
          ],
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 4,
            children: [
              TextButton(onPressed: onDrop, child: const Text('Abaikan')),
              TextButton(onPressed: onEdit, child: const Text('Ubah')),
              FilledButton.tonal(onPressed: onNote, child: const Text('Catat')),
            ],
          ),
        ],
      ),
    );
  }
}
