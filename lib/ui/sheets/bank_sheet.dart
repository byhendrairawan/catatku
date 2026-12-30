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
import '../../domain/quick_entry.dart' show parseQuick;
import '../../platform/incoming.dart';
import '../widgets/common.dart';
import 'form_parts.dart';
import 'txn_detail.dart' show openTxnDetail;
import 'txn_editor.dart';

Future<void> openBankInbox(BuildContext c) =>
    showPanel(c, (_) => const BankInboxSheet());

/// Memindahkan titipan layanan Android ke daftar yang menunggu. Yang jelas dari
/// aplikasi yang dipercaya langsung dicatat dan dikembalikan sebagai hasilnya.
Future<List<Txn>> takeBankNotices(
  Repository r, {
  Future<List<RawBankNotice>> Function() take = BankNotices.take,
}) async {
  if (!r.settings.bankOn) return const [];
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
  if (fresh.isEmpty || !r.settings.bankOn) return const [];
  final saved = <Txn>[];
  final ask = <BankNotice>[];
  final done = r.settings.bankDone;
  for (final (i, n) in fresh.indexed) {
    // Satu per satu, supaya notifikasi ganda dari dua aplikasi bank yang sama
    // dikenali. Yang belum diperiksa ikut dibandingkan.
    final t = autoTxn(r, n, [
      ...r.settings.bankInbox,
      ...ask,
      ...fresh.skip(i + 1).where((x) => x.kind != n.kind),
    ]);
    if (t == null) {
      ask.add(n);
      continue;
    }
    await r.upsert(t);
    saved.add(t);
    done.insert(0, (txn: t.id, notice: n));
  }
  r.settings
    ..bankDone = done
    ..bankInbox = [...ask.reversed, ...r.settings.bankInbox];
  await r.saveSettings();
  return saved;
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
    if (!on) {
      r.settings
        ..bankInbox = []
        ..bankDone = [];
    }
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

  Future<void> _trust(String app, bool on) async {
    final r = context.repo;
    final now = r.settings.bankTrusted;
    on ? now.addAll(sameApp(app)) : now.removeAll(sameApp(app));
    r.settings.bankTrusted = now;
    await r.saveSettings();
  }

  /// Catatan otomatis dihapus dan notifikasinya kembali menunggu.
  Future<void> _undoAuto(({String txn, BankNotice notice}) x) =>
      once(this, () async {
        final r = context.repo;
        final t = r.txn(x.txn);
        if (t != null && !t.deleted) await r.remove(t);
        r.settings
          ..bankDone = [
            for (final d in r.settings.bankDone)
              if (d.txn != x.txn) d,
          ]
          ..bankInbox = [x.notice, ...r.settings.bankInbox];
        await r.saveSettings();
      });

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final s = r.settings;
    final list = s.bankInbox;
    final done = [
      for (final x in s.bankDone)
        if (r.txn(x.txn) case final t? when !t.deleted) (t, x),
    ];
    // Satu baris per nama: GoPay punya dua id aplikasi.
    final seen = <String, String>{
      for (final app in [
        ...s.bankTrusted,
        ...?(s.extra['bank_wallet'] as Map?)?.keys.map((k) => '$k'),
        for (final n in list) n.app,
      ])
        ?bankApps[app]: app,
    };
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
              'Dibaca di HP ini saja dan menunggu kamu setujui, kecuali dari '
              'aplikasi yang kamu izinkan mencatat sendiri.',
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
          if (s.bankOn && done.isNotEmpty) ...[
            const SizedBox(height: 20),
            const SectionTitle('Baru dicatat otomatis'),
            for (final (t, x) in done)
              ListTile(
                key: ValueKey('auto-${t.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text(
                  t.memo.isEmpty ? x.notice.appName : t.memo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  [
                    moneyOf(context)(
                      t.amount,
                      sign: t.kind == TxKind.income ? '+' : '-',
                    ),
                    r.category(t.categoryId)?.name ?? 'Tanpa kategori',
                    fshort(t.occurredAt),
                  ].join(' · '),
                ),
                onTap: () => openTxnDetail(context, t),
                trailing: TextButton(
                  onPressed: () => _undoAuto(x),
                  child: const Text('Batalkan'),
                ),
              ),
          ],
          if (s.bankOn && seen.isNotEmpty) ...[
            const SizedBox(height: 20),
            const SectionTitle(
              'Langsung catat',
              subtitle:
                  'Tanpa bertanya, begitu Celengin dibuka. Yang meragukan '
                  '(kategori belum dikenal, mungkin ganda, atau pindah uang '
                  'sendiri) tetap menunggu di atas.',
            ),
            for (final e in seen.entries)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: s.bankTrusted.contains(e.value),
                onChanged: (v) => _trust(e.value, v),
                title: Text(e.key),
                subtitle: Text(switch (r.account(walletOfApp(r, e.value))) {
                  final a? => 'Dompet ${a.name}',
                  null => 'Dompetnya diingat setelah kamu mencatat satu kali',
                }),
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
          'Tinggal satu langkah: beri Celengin akses notifikasi di pengaturan HP.',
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
          'Kalau pilihannya abu-abu, buka info aplikasi Celengin, ketuk titik '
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
