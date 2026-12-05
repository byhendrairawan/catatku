import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/sync.dart';
import '../../domain/calc.dart';
import '../sheets/managers.dart';
import '../widgets/common.dart';
import '../widgets/txn_list.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final s = r.settings;
    final sync = context.sync;
    void set(void Function() f) {
      f();
      r.saveSettings();
    }

    Widget item(IconData icon, String title, String sub, {Widget? trailing, VoidCallback? onTap}) => ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          leading: Container(width: 40, height: 40, decoration: BoxDecoration(color: context.c.soft, borderRadius: BorderRadius.circular(12)), child: Icon(icon, size: 22)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(sub, style: TextStyle(color: context.c.mute, fontSize: 13)),
          trailing: trailing ?? const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        );
    Widget sw(IconData icon, String title, String sub, bool v, ValueChanged<bool> on) =>
        item(icon, title, sub, trailing: Switch(value: v, onChanged: on), onTap: () => on(!v));
    Widget val(String v) => Text(v, style: TextStyle(fontWeight: FontWeight.w800, color: context.c.mute));

    final custom = SectionCard(
      title: 'Kustom',
      child: Column(children: [
        item(Icons.dark_mode_rounded, 'Tema', {'system': 'Ikuti sistem', 'light': 'Terang', 'dark': 'Gelap'}[s.theme]!, trailing: val({'system': 'Otomatis', 'light': 'Terang', 'dark': 'Gelap'}[s.theme]!), onTap: () async {
          final v = await choose(context, 'Tema', [('system', 'Ikuti sistem'), ('light', 'Terang'), ('dark', 'Gelap')], s.theme);
          if (v != null) set(() => s.theme = v);
        }),
        item(Icons.calendar_month_rounded, 'Tanggal mulai bulan', 'Tanggal ${s.monthStart} setiap bulan', trailing: val('${s.monthStart}'), onTap: () async {
          final v = await choose(context, 'Tanggal mulai bulan', [for (var i = 1; i <= 28; i++) (i, 'Tanggal $i')], s.monthStart);
          if (v != null) set(() => s.monthStart = v);
        }),
        item(Icons.view_week_rounded, 'Hari pertama dalam seminggu', hariPanjang[s.weekStart - 1], trailing: val(hariPanjang[s.weekStart - 1]), onTap: () async {
          final v = await choose(context, 'Hari pertama', [(DateTime.monday, 'Senin'), (DateTime.sunday, 'Minggu'), (DateTime.saturday, 'Sabtu')], s.weekStart);
          if (v != null) set(() => s.weekStart = v);
        }),
        item(Icons.monetization_on_rounded, 'Simbol mata uang', 'Ditampilkan sebelum jumlah', trailing: val(s.currencySymbol), onTap: () async {
          final v = await choose(context, 'Simbol mata uang', [('Rp', 'Rp (Rupiah)'), (r'$', r'$ (Dolar)'), ('€', '€ (Euro)'), ('£', '£ (Pound)'), ('¥', '¥ (Yen/Yuan)'), ('RM', 'RM (Ringgit)'), (r'S$', r'S$ (Dolar Singapura)'), ('₹', '₹ (Rupee)')], s.currencySymbol);
          if (v != null) set(() => s.currencySymbol = v);
        }),
        sw(Icons.attach_money_rounded, 'Tampilkan simbol', 'Contoh: ${s.currencySymbol} 25.000', s.showSymbol, (v) => set(() => s.showSymbol = v)),
        sw(Icons.tag_rounded, 'Pemisah ribuan', 'Tampilkan titik pemisah ribuan', s.thousandsSeparator, (v) => set(() => s.thousandsSeparator = v)),
        item(Icons.lock_rounded, 'Kunci PIN', 'Minta PIN saat membuka aplikasi', trailing: val(s.pin.isEmpty ? 'Mati' : 'Aktif'), onTap: () => showPanel(context, (_) => const PinSetup())),
        sw(Icons.visibility_off_rounded, 'Sembunyikan jumlah', 'Sembunyikan angka di layar', s.hideAmounts, (v) => set(() => s.hideAmounts = v)),
        sw(Icons.vibration_rounded, 'Getaran keypad', 'Bergetar saat menekan tombol', s.haptics, (v) => set(() => s.haptics = v)),
      ]),
    );

    final manage = SectionCard(
      title: 'Pengelolaan',
      child: Column(children: [
        item(Icons.sell_rounded, 'Manajemen kategori', 'Tambah, ubah, urutkan, dan hapus kategori', onTap: () => openCategories(context)),
        item(Icons.menu_book_rounded, 'Buku besar', 'Kelola buku besar', onTap: () => openBooks(context)),
        item(Icons.repeat_rounded, 'Pengulangan', 'Catatan berulang otomatis', onTap: () => openRecurring(context)),
        item(Icons.business_center_rounded, 'Reimburse', 'Kelola penggantian biaya', onTap: () => openReimburse(context)),
        item(Icons.star_rounded, 'Bookmark', 'Catatan yang ditandai', onTap: () => openTxnSheet(context, 'Bookmark', (r) => r.allTxns.where((t) => t.bookmarked).toList())),
        item(Icons.track_changes_rounded, 'Anggaran', 'Kelola anggaran kategori', onTap: () => openBudgets(context)),
        item(Icons.download_rounded, 'Ekspor CSV', 'Salin semua catatan sebagai CSV', onTap: () => showPanel(context, (_) => CopySheet(title: 'Ekspor CSV', text: exportCsv(r), note: 'Tempel ke Excel atau Google Sheets.'))),
      ]),
    );

    final backup = SectionCard(
      title: 'Cadangan & sinkronisasi',
      child: Column(children: [
        _syncTile(context, sync, item),
        item(Icons.upload_rounded, 'Cadangkan', 'Salin data sebagai teks JSON', onTap: () => showPanel(context, (_) => CopySheet(title: 'Cadangkan', text: exportJson(r), note: 'Simpan teks ini sebagai berkas .json. Gunakan Pulihkan untuk memuatnya lagi.'))),
        item(Icons.storage_rounded, 'Pulihkan cadangan', 'Tempel teks cadangan JSON', onTap: () => showPanel(context, (_) => const RestoreSheet())),
      ]),
    );

    return ListView(padding: EdgeInsets.zero, children: [
      SummaryBand(
        left: Chip2(icon: 'user', color: 0xFFFDE59A, label: sync.user?.email ?? 'Mode lokal\nbelum masuk akun', onTap: () => _openAccount(context)),
        right: const SizedBox.shrink(),
        label1: 'Total catatan',
        value1: '${r.allTxns.length}',
        value1Color: Theme.of(context).colorScheme.onSurface,
        label2: 'Buku besar',
        value2: '${r.activeBooks.length}',
      ),
      Container(
        decoration: BoxDecoration(color: context.c.bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(28))),
        transform: Matrix4.translationValues(0, -24, 0),
        padding: EdgeInsets.fromLTRB(context.wide ? 32 : 16, 20, context.wide ? 32 : 16, 40),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: context.twoCol
                ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: custom),
                    const SizedBox(width: 16),
                    Expanded(child: Column(children: [manage, const SizedBox(height: 14), backup])),
                  ])
                : Column(children: [custom, const SizedBox(height: 14), manage, const SizedBox(height: 14), backup, const SizedBox(height: 14), Text('Catatku v0.1.0', style: TextStyle(color: context.c.mute))]),
          ),
        ),
      ),
    ]);
  }

  Widget _syncTile(BuildContext context, SyncService sync, Widget Function(IconData, String, String, {Widget? trailing, VoidCallback? onTap}) item) {
    if (!sync.configured) {
      return item(Icons.cloud_off_rounded, 'Sinkronisasi antar perangkat', 'Belum dikonfigurasi. Isi SUPABASE_URL dan SUPABASE_ANON_KEY saat build.', trailing: const SizedBox.shrink());
    }
    final sub = switch (sync.current) {
      SyncState.signedOut => 'Masuk dengan email untuk sinkron HP, tablet, dan komputer',
      SyncState.syncing => 'Menyinkronkan…',
      SyncState.error => 'Gagal: ${sync.lastError}',
      _ => sync.lastSynced == null ? 'Tersambung' : 'Terakhir sinkron ${ftime(sync.lastSynced!)}',
    };
    return item(sync.user == null ? Icons.cloud_rounded : Icons.cloud_done_rounded, sync.user == null ? 'Masuk & sinkron' : 'Sinkron sekarang', sub,
        onTap: () => sync.user == null ? _openAccount(context) : sync.syncNow());
  }

  void _openAccount(BuildContext context) {
    final sync = context.sync;
    if (!sync.configured) return toast(context, 'Sinkronisasi belum dikonfigurasi di build ini');
    if (sync.user != null) {
      showPanel(context, (ctx) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const PanelHeader('Akun'),
            panelBody([
              Text(sync.user!.email ?? '', style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  await sync.signOut();
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Keluar'),
              ),
            ]),
          ]));
    } else {
      showPanel(context, (_) => const SignInSheet());
    }
  }
}

String exportCsv(Repository r) {
  final rows = [
    ['Tanggal', 'Jam', 'Jenis', 'Kategori', 'Akun', 'Ke akun', 'Jumlah', 'Buku', 'Catatan']
  ];
  final list = [...r.allTxns]..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
  for (final t in list) {
    rows.add([
      ymd(t.occurredAt), ftime(t.occurredAt), {TxKind.expense: 'Pengeluaran', TxKind.income: 'Pendapatan', TxKind.transfer: 'Transfer'}[t.kind]!,
      r.category(t.categoryId)?.name ?? '', r.account(t.accountId)?.name ?? '', r.account(t.toAccountId)?.name ?? '', '${t.amount}', r.book(t.bookId)?.name ?? '', t.memo,
    ]);
  }
  return rows.map((x) => x.map(csvEscape).join(',')).join('\n');
}

String exportJson(Repository r) => const JsonEncoder.withIndent(' ').convert({
      'app': 'catatku',
      'version': 1,
      for (final t in syncTables) t: [for (final e in _all(r, t)) e.toJson()],
    });

Iterable<Entity> _all(Repository r, String t) => switch (t) {
      tBooks => r.books,
      tAccounts => r.accounts,
      tCategories => r.categories,
      tTxns => r.allTxns,
      tBudgets => r.budgets,
      _ => r.recurring,
    };

class CopySheet extends StatelessWidget {
  const CopySheet({super.key, required this.title, required this.text, required this.note});
  final String title, text, note;
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PanelHeader(title),
        panelBody([
          Text(note, style: TextStyle(color: context.c.mute)),
          const SizedBox(height: 8),
          Container(
            height: 220,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: context.c.surface, borderRadius: BorderRadius.circular(12), border: Border.all(color: context.c.line)),
            child: SingleChildScrollView(child: SelectableText(text, style: const TextStyle(fontFamily: 'monospace', fontSize: 12))),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text));
              if (context.mounted) toast(context, 'Disalin');
            },
            icon: const Icon(Icons.copy_rounded),
            label: const Text('Salin'),
          ),
        ]),
      ]);
}

class RestoreSheet extends StatefulWidget {
  const RestoreSheet({super.key});
  @override
  State<RestoreSheet> createState() => _RestoreSheetState();
}

class _RestoreSheetState extends State<RestoreSheet> {
  final ctl = TextEditingController();
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const PanelHeader('Pulihkan cadangan'),
        panelBody([
          Text('Tempel isi cadangan .json. Data dengan id yang sama akan ditimpa.', style: TextStyle(color: context.c.mute)),
          const SizedBox(height: 8),
          TextField(controller: ctl, maxLines: 8, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () async {
              final r = context.repo;
              try {
                final j = jsonDecode(ctl.text) as Map<String, dynamic>;
                if (j['app'] != 'catatku') throw const FormatException();
                final list = <Entity>[];
                for (final t in syncTables) {
                  for (final row in (j[t] as List? ?? [])) {
                    list.add(entityFromJson(t, Map<String, dynamic>.from(row)));
                  }
                }
                await r.upsertAll(list);
                if (context.mounted) {
                  Navigator.pop(context);
                  toast(context, '${list.length} data dipulihkan');
                }
              } catch (_) {
                if (context.mounted) toast(context, 'Teks cadangan tidak valid');
              }
            },
            icon: const Icon(Icons.restore_rounded),
            label: const Text('Pulihkan'),
          ),
        ]),
      ]);
}

class SignInSheet extends StatefulWidget {
  const SignInSheet({super.key});
  @override
  State<SignInSheet> createState() => _SignInSheetState();
}

class _SignInSheetState extends State<SignInSheet> {
  final email = TextEditingController();
  final code = TextEditingController();
  bool sent = false, busy = false;

  Future<void> run(Future<void> Function() f) async {
    setState(() => busy = true);
    try {
      await f();
    } catch (e) {
      if (mounted) toast(context, 'Gagal: $e');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sync = context.sync;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const PanelHeader('Masuk & sinkron'),
      panelBody([
        Text('Masuk dengan email supaya catatanmu tersinkron di HP, tablet, dan komputer. Kami kirim kode 6 digit ke emailmu.', style: TextStyle(color: context.c.mute)),
        const SizedBox(height: 12),
        TextField(controller: email, enabled: !sent, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email], decoration: const InputDecoration(labelText: 'Email')),
        if (sent) ...[
          const SizedBox(height: 10),
          TextField(controller: code, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'Kode dari email', counterText: '')),
        ],
        const SizedBox(height: 12),
        FilledButton(
          onPressed: busy
              ? null
              : () => run(() async {
                    if (!sent) {
                      if (!email.text.contains('@')) throw 'Email tidak valid';
                      await sync.sendCode(email.text.trim());
                      setState(() => sent = true);
                    } else {
                      final messenger = ScaffoldMessenger.of(context);
                      final nav = Navigator.of(context);
                      await sync.verifyCode(email.text.trim(), code.text.trim());
                      if (mounted) {
                        nav.pop();
                        messenger.showSnackBar(const SnackBar(content: Text('Masuk berhasil, data disinkronkan')));
                      }
                    }
                  }),
          child: Text(busy ? 'Memproses…' : (sent ? 'Masuk' : 'Kirim kode')),
        ),
        if (sent) TextButton(onPressed: busy ? null : () => setState(() => sent = false), child: const Text('Ganti email')),
      ]),
    ]);
  }
}

// ---------------------------------------------------------------- PIN
class PinPad extends StatelessWidget {
  const PinPad({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < 4; i++)
          Container(
            width: 16,
            height: 16,
            margin: const EdgeInsets.all(6),
            decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(width: 2, color: Theme.of(context).colorScheme.onSurface), color: i < value.length ? Theme.of(context).colorScheme.onSurface : null),
          ),
      ]),
      const SizedBox(height: 16),
      SizedBox(
        width: 280,
        child: GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.6,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            for (final k in ['1', '2', '3', '4', '5', '6', '7', '8', '9', '', '0', '⌫'])
              k.isEmpty
                  ? const SizedBox.shrink()
                  : Material(
                      color: context.c.surface,
                      borderRadius: BorderRadius.circular(14),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => onChanged(k == '⌫' ? (value.isEmpty ? '' : value.substring(0, value.length - 1)) : (value.length < 4 ? value + k : value)),
                        child: Center(child: k == '⌫' ? const Icon(Icons.backspace_rounded, semanticLabel: 'Hapus') : Text(k, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900))),
                      ),
                    ),
          ],
        ),
      ),
    ]);
  }
}

class PinSetup extends StatefulWidget {
  const PinSetup({super.key});
  @override
  State<PinSetup> createState() => _PinSetupState();
}

class _PinSetupState extends State<PinSetup> {
  String a = '', first = '';
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PanelHeader(first.isEmpty ? 'Atur PIN baru' : 'Ulangi PIN'),
      panelBody([
        PinPad(
          value: a,
          onChanged: (v) {
            setState(() => a = v);
            if (v.length < 4) return;
            if (first.isEmpty) {
              setState(() {
                first = v;
                a = '';
              });
            } else if (v == first) {
              r.settings.pin = v;
              r.saveSettings();
              Navigator.pop(context);
              toast(context, 'PIN aktif');
            } else {
              setState(() {
                first = '';
                a = '';
              });
              toast(context, 'PIN tidak sama, ulangi');
            }
          },
        ),
        if (r.settings.pin.isNotEmpty)
          TextButton(
            onPressed: () {
              r.settings.pin = '';
              r.saveSettings();
              Navigator.pop(context);
              toast(context, 'PIN dimatikan');
            },
            child: const Text('Matikan PIN'),
          ),
      ]),
    ]);
  }
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onUnlock});
  final VoidCallback onUnlock;
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String a = '';
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: context.c.band,
        body: Center(
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Mascot(size: 110),
              Text('Masukkan PIN', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              PinPad(
                value: a,
                onChanged: (v) {
                  setState(() => a = v);
                  if (v.length == 4) {
                    if (v == context.repo.settings.pin) {
                      widget.onUnlock();
                    } else {
                      setState(() => a = '');
                      toast(context, 'PIN salah');
                    }
                  }
                },
              ),
            ]),
          ),
        ),
      );
}
