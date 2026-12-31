import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/theme.dart';
import '../../data/models.dart' show two;
import '../../domain/quick_entry.dart';
import '../../platform/sync.dart';
import '../../platform/telegram.dart';
import '../widgets/common.dart';
import '../widgets/guard.dart';
import 'account_sheets.dart' show friendlyError;
import 'form_parts.dart';
import 'sync_sheet.dart';

Future<void> openTelegram(BuildContext c) =>
    showPanel(c, (_) => const TelegramSheet());

class TelegramSheet extends StatefulWidget {
  const TelegramSheet({super.key});
  @override
  State<TelegramSheet> createState() => _TelegramSheetState();
}

class _TelegramSheetState extends State<TelegramSheet> {
  TelegramService? get t => TelegramService.instance;
  bool loading = true, busy = false;
  String? code, error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    t?.addListener(_changed);
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    t?.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final s = t;
    if (s != null && s.ready) {
      await s.refresh();
      if (s.link != null) {
        await s.processInbox().catchError((_) => InboxResult());
      }
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await f();
    } catch (e) {
      error = _friendly(e);
    }
    if (mounted) setState(() => busy = false);
  }

  String _friendly(Object e) {
    final s = '$e';
    if (s.contains('telegram_') &&
        (s.contains('PGRST202') ||
            s.contains('PGRST205') ||
            s.contains('404'))) {
      return 'Server bot belum disiapkan (supabase/telegram.sql belum '
          'dijalankan). Lihat docs/telegram.md.';
    }
    return friendlyError(e);
  }

  Future<void> _createCode() async {
    if (!await confirmIdentity(context, 'Hubungkan bot Telegram') || !mounted) {
      return;
    }
    await _run(_newCode);
  }

  Future<void> _newCode() async {
    code = await t!.createCode();
    _poll?.cancel();
    var n = 0;
    // Tunggu sampai kode dikirim ke bot (maks. 15 menit).
    _poll = Timer.periodic(const Duration(seconds: 4), (timer) async {
      if (!mounted) return timer.cancel();
      if (++n > 225) {
        timer.cancel();
        return setState(() {
          code = null;
          error = 'Kodenya sudah kedaluwarsa. Buat kode baru.';
        });
      }
      final l = await t!.refresh();
      if (l != null) {
        timer.cancel();
        if (mounted) {
          setState(() => code = null);
          toast(context, 'Telegram terhubung');
        }
      }
    });
  }

  Future<void> _set(Map<String, dynamic> p) => _run(() => t!.setPrefs(p));

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final s = t;
    final children = <Widget>[];
    Widget note(String text) =>
        Text(text, style: TextStyle(color: c.mute, fontSize: 13, height: 1.4));

    if (s == null || !s.ready) {
      children.addAll([
        note(
          'Bot Telegram memakai akun Sinkronisasi supaya catatan dari chat '
          'bisa masuk ke Celengin dengan aman. Masuk dan buka sinkronisasi '
          'dulu.',
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: () async {
            await openSync(context);
            if (mounted) unawaited(_load());
          },
          child: Text('Sinkronisasi: ${syncLabel(SyncService.instance)}'),
        ),
      ]);
    } else if (loading) {
      children.add(
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    } else if (s.link == null) {
      children.addAll(_linkSteps(s, note));
    } else {
      children.addAll(_linked(s, s.link!, note));
    }
    if (error != null) {
      children.addAll([
        const SizedBox(height: 12),
        Text(error!, style: TextStyle(color: c.expense)),
      ]);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Bot Telegram',
          subtitle: 'Catat lewat chat, cek saldo, pengingat',
        ),
        panelBody(children),
      ],
    );
  }

  List<Widget> _linkSteps(TelegramService s, Widget Function(String) note) {
    final c = context.c;
    final bot = s.botName;
    final deep = bot == null || code == null
        ? null
        : Uri.parse('https://t.me/$bot?start=$code');
    return [
      note(
        'Kirim "makan siang 25rb" atau foto struk ke bot, lalu catatannya '
        'masuk ke Celengin saat aplikasi dibuka. Pesanmu disimpan terenkripsi '
        'untuk aplikasi ini; server tidak bisa membacanya.',
      ),
      const SizedBox(height: 14),
      if (code == null)
        FilledButton.icon(
          onPressed: busy ? null : _createCode,
          icon: const Icon(PhR.chatCircleText, size: 18),
          label: const Text('Buat kode penghubung'),
        )
      else
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: c.soft,
            borderRadius: context.look.small,
          ),
          child: Column(
            children: [
              Text(
                bot == null
                    ? '1. Buka bot Celengin di Telegram'
                    : '1. Buka @$bot di Telegram',
              ),
              const SizedBox(height: 6),
              const Text('2. Kirim pesan ini (berlaku 15 menit):'),
              const SizedBox(height: 8),
              SelectableText(
                '/start $code',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                children: [
                  if (deep != null)
                    FilledButton.icon(
                      onPressed: () =>
                          launchUrl(deep, mode: LaunchMode.externalApplication),
                      icon: const Icon(PhR.chatCircleText, size: 18),
                      label: const Text('Buka Telegram'),
                    ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: '/start $code'),
                      );
                      if (mounted) toast(context, 'Disalin');
                    },
                    icon: const Icon(PhR.copy, size: 18),
                    label: const Text('Salin'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Menunggu pesan dari Telegram…',
                style: TextStyle(color: c.mute, fontSize: 12),
              ),
            ],
          ),
        ),
    ];
  }

  List<Widget> _linked(
    TelegramService s,
    TelegramLink l,
    Widget Function(String) note,
  ) {
    final c = context.c;
    final res = s.lastResult;
    return [
      Row(
        children: [
          Icon(PhF.checkCircle, color: c.income),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Terhubung${l.name.isEmpty ? '' : ' dengan ${l.name}'}'
              '${s.botName == null ? '' : ' · @${s.botName}'}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      if (res != null && res.saved > 0) ...[
        const SizedBox(height: 6),
        note('${res.saved} catatan dari Telegram baru saja disimpan.'),
      ],
      if (res != null && res.failed > 0) ...[
        const SizedBox(height: 6),
        note(
          '${res.failed} kiriman lama tidak bisa dibuka (dikirim sebelum kata '
          'sandi sinkron diganti). Kiriman itu terhapus sendiri setelah 60 hari.',
        ),
        if (res.failedIds.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: busy ? null : () => _run(s.dropUnreadable),
              child: const Text('Hapus sekarang'),
            ),
          ),
      ],
      for (final p in s.pending)
        // Kunci per struk: total yang diketik tidak pindah ke struk berikutnya.
        _PendingTile(key: ValueKey(p.inboxId), p: p),
      const SizedBox(height: 10),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Ringkasan untuk bot'),
        subtitle: const Text(
          'Untuk /saldo, /hariini, /budget, /tagihan, ringkasan harian, '
          'peringatan anggaran, dan pengingat tagihan. Server menyimpan angka '
          'total, nama dompet, kategori, anggaran, dan tagihan (tanpa catatan '
          'transaksi). Dihapus saat dimatikan.',
        ),
        value: l.summary,
        onChanged: busy ? null : (v) => _set({'summary_enabled': v}),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Pesan harian'),
        subtitle: Text(
          l.summary
              ? 'Ringkasan hari ini pukul ${two(l.dailyHour)}.00'
              : 'Pengingat mencatat pukul ${two(l.dailyHour)}.00',
        ),
        value: l.daily,
        onChanged: busy ? null : (v) => _set({'daily': v}),
      ),
      if (l.daily)
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Jam pesan harian'),
          trailing: DropdownButton<int>(
            value: l.dailyHour,
            icon: const Icon(PhB.caretDown, size: 14),
            underline: const SizedBox(),
            items: [
              for (var h = 5; h <= 23; h++)
                DropdownMenuItem(value: h, child: Text('${two(h)}.00')),
            ],
            onChanged: busy ? null : (h) => _set({'daily_hour': h}),
          ),
        ),
      if (l.summary) ...[
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Ringkasan mingguan'),
          subtitle: const Text('Tiap Senin, bersama pesan harian'),
          value: l.weekly,
          onChanged: busy ? null : (v) => _set({'weekly': v}),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Peringatan anggaran'),
          subtitle: const Text('Saat terpakai 80% dan saat terlampaui'),
          value: l.budgetAlert,
          onChanged: busy ? null : (v) => _set({'budget_alert': v}),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Pengingat tagihan'),
          subtitle: const Text(
            'Pukul 08.00 untuk tagihan, cicilan, dan utang yang jatuh tempo '
            'hari ini atau besok',
          ),
          value: l.billAlert,
          onChanged: busy ? null : (v) => _set({'bill_alert': v}),
        ),
      ],
      const SizedBox(height: 6),
      note(
        'Catatan dari bot masuk ke buku utama dan dompet pertama. Ringkasan '
        'diperbarui setiap kali aplikasi sinkron.',
      ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: busy
            ? null
            : () => _run(() async {
                await s.unlink();
                if (mounted) toast(context, 'Telegram diputuskan');
              }),
        icon: const Icon(PhR.x, size: 18),
        label: const Text('Putuskan Telegram'),
      ),
    ];
  }
}

/// Foto struk dari bot yang nominalnya belum terbaca.
class _PendingTile extends StatefulWidget {
  const _PendingTile({super.key, required this.p});
  final PendingReceipt p;
  @override
  State<_PendingTile> createState() => _PendingTileState();
}

class _PendingTileState extends State<_PendingTile> {
  final amount = TextEditingController();
  bool busy = false;

  @override
  void dispose() {
    amount.dispose();
    super.dispose();
  }

  Future<void> _do(Future<void> Function() f, {String? done}) async {
    setState(() => busy = true);
    try {
      await f();
      if (done != null && mounted) toast(context, done);
    } catch (e) {
      if (mounted) toast(context, friendlyError(e));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final p = widget.p;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.soft,
        borderRadius: context.look.small,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (p.photo != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.memory(
                base64Decode(p.photo!),
                width: 64,
                height: 84,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox(width: 64),
              ),
            ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Struk dari Telegram · ${fshort(p.at)} ${ftime(p.at)}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (p.caption.isNotEmpty || p.merchant.isNotEmpty)
                  Text(
                    [
                      p.merchant,
                      p.caption,
                    ].where((x) => x.isNotEmpty).join(' · '),
                    style: TextStyle(color: c.mute, fontSize: 12),
                  ),
                const SizedBox(height: 6),
                TextField(
                  controller: amount,
                  decoration: const InputDecoration(
                    hintText: 'Total, mis. 125rb',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => _do(
                              () => TelegramService.instance!.dropPending(p),
                            ),
                      child: const Text('Buang'),
                    ),
                    const Spacer(),
                    FilledButton(
                      onPressed: busy
                          ? null
                          : () async {
                              final v = parseQuick(
                                amount.text,
                                const [],
                              )?.amount;
                              if (v == null) {
                                return toast(context, 'Isi totalnya dulu');
                              }
                              await _do(
                                () =>
                                    TelegramService.instance!.savePending(p, v),
                                done: 'Tersimpan',
                              );
                            },
                      child: const Text('Simpan'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
