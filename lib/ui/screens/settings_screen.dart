import '../../core/look.dart';
import '../../core/ph.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/errors.dart';
import '../../domain/calc.dart';
import '../../platform/device.dart';
import '../../platform/backup.dart';
import '../../platform/biometric.dart';
import '../../platform/xlsx.dart';
import '../../data/db_factory.dart' show DbStatus;
import 'security.dart';
import '../../platform/files.dart';
import '../../platform/notify.dart';
import '../../platform/services.dart';
import '../../domain/bank_notice.dart';
import '../../platform/incoming.dart';
import '../sheets/device_sheet.dart';
import '../sheets/bank_sheet.dart';
import '../sheets/error_sheet.dart';
import '../sheets/extras.dart';
import '../sheets/home_layout.dart';
import '../sheets/feature_hub.dart';
import '../sheets/forecast_sheet.dart';
import '../sheets/managers.dart';
import '../sheets/plans.dart';
import 'assets_screen.dart';
import 'invest_screen.dart';
import '../sheets/profile.dart';
import '../sheets/user_profile_sheet.dart';
import 'business_screen.dart';
import '../sheets/privacy_sheet.dart';
import '../sheets/sync_sheet.dart';
import '../sheets/drive_sheet.dart';
import '../sheets/statement_sheet.dart';
import '../sheets/telegram_sheet.dart';
import '../../platform/telegram.dart' show TelegramService, telegramLabel;
import '../sheets/assistant_sheet.dart' show AiSettingsSheet;
import '../../platform/ai.dart' show AiSettings;
import '../../core/version.dart';
import '../../platform/sync.dart';
import '../../platform/update_check.dart' show Updater;
import '../sheets/update_sheet.dart';
import '../sheets/patungan_sheet.dart';
import '../sheets/struk_sheet.dart';
import '../sheets/tax_sheet.dart';
import '../sheets/wish_sheet.dart';
import '../sheets/arisan_sheet.dart';
import '../sheets/compare_sheet.dart';
import '../sheets/event_sheet.dart';
import '../sheets/future_sheet.dart';
import '../sheets/kas_sheet.dart';
import '../sheets/sedekah_sheet.dart';
import '../sheets/shop_sheet.dart';
import '../sheets/health_sheet.dart';
import '../sheets/level_sheet.dart';
import '../sheets/loan_sheet.dart';
import '../sheets/salary_sheet.dart';
import '../sheets/wealth_sheet.dart';
import '../sheets/zakat_sheet.dart';
import '../sheets/restore_sheet.dart';
import '../widgets/common.dart';
import '../widgets/painting.dart';
import '../widgets/guard.dart';
import '../sheets/trash_sheet.dart';
import 'history_screen.dart';
import 'recap_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String q = '';
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Kartu yang baris lanjutannya sedang dibuka.
  final open = <String>{};

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final s = r.settings;
    void set(void Function() f) {
      f();
      r.saveSettings();
    }

    // Pencarian: baris yang tidak cocok disembunyikan, dan bagian tanpa
    // hasil ikut hilang ([take] menghitung hasil sejak bagian sebelumnya).
    final words = q.toLowerCase().split(' ').where((w) => w.isNotEmpty);
    var hits = 0;
    bool match(String title, String sub) {
      final hay = '$title $sub'.toLowerCase();
      return words.every(hay.contains);
    }

    // Baris yang dibangun belakangan (menunggu status layanan).
    void later(String title, String sub) {
      if (match(title, sub)) hits++;
    }

    bool take() {
      final any = hits > 0;
      hits = 0;
      return any;
    }

    Widget item(
      String icon,
      int color,
      String title,
      String sub, {
      Widget? trailing,
      VoidCallback? onTap,
    }) {
      if (!match(title, sub)) return const SizedBox.shrink();
      hits++;
      return ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 2),
        leading: IconTile(icon: icon, color: color, size: 40),
        title: Text(title),
        subtitle: Text(sub),
        trailing:
            trailing ?? Icon(PhB.caretRight, size: 16, color: context.c.faint),
        onTap: onTap,
      );
    }

    Widget sw(
      String icon,
      int color,
      String title,
      String sub,
      bool v,
      ValueChanged<bool> on,
    ) => item(
      icon,
      color,
      title,
      sub,
      trailing: Switch(value: v, onChanged: on),
      onTap: () => on(!v),
    );
    Widget val(String v) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          v,
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: context.c.mute,
            fontSize: 14,
          ),
        ),
        const SizedBox(width: 6),
        Icon(PhB.caretRight, size: 16, color: context.c.faint),
      ],
    );

    // Tombol lipat menutup kartu: ruang sentuhnya sudah menjadi jarak bawah.
    final folded = EdgeInsets.fromLTRB(20, 16, 20, words.isEmpty ? 6 : 20);

    // Baris yang jarang dipakai dilipat; saat mencari semuanya ikut dicari.
    List<Widget> more(String key, String label, List<Widget> Function() rows) {
      if (words.isNotEmpty) return rows();
      final on = open.contains(key);
      return [
        Reveal(
          open: on,
          child: Column(children: rows()),
        ),
        LinkRow(
          child: LinkButton(
            on ? 'Ringkas' : label,
            icon: on ? PhB.caretUp : PhB.caretDown,
            onPressed: () =>
                setState(() => on ? open.remove(key) : open.add(key)),
          ),
        ),
      ];
    }

    final look = SectionCard(
      padding: folded,
      title: 'Tampilan',
      child: Column(
        children: [
          sw(
            'leaf',
            0xFF0CA678,
            'Mode sederhana',
            'Sembunyikan usaha, kendaraan, zakat, tantangan, bot, dan asisten',
            s.simple,
            (v) => set(() => s.simple = v),
          ),
          item(
            'home',
            0xFF0F5C4D,
            'Atur Beranda',
            'Pilih dan urutkan kartu di Beranda',
            onTap: () => openHomeLayout(context),
          ),
          item(
            'sun',
            0xFFF59F00,
            'Tema',
            'Terang, gelap, atau ikut sistem',
            trailing: val(
              {
                'system': 'Otomatis',
                'light': 'Terang',
                'dark': 'Gelap',
              }[s.theme]!,
            ),
            onTap: () async {
              final v = await choose(context, 'Tema', [
                ('system', 'Ikuti sistem'),
                ('light', 'Terang'),
                ('dark', 'Gelap'),
              ], s.theme);
              if (v != null) set(() => s.theme = v);
            },
          ),
          item(
            'sparkle',
            paletteOf(s.palette).light.brand.toARGB32(),
            'Gaya tema',
            'Lukisan, warna, bentuk, dan ikon',
            trailing: val(paletteOf(s.palette).label),
            onTap: () => showPanel(context, (_) => const PalettePicker()),
          ),
          sw(
            'eye',
            0xFF495057,
            'Sembunyikan jumlah',
            'Untuk privasi di tempat umum',
            s.hideAmounts,
            (v) => set(() => s.hideAmounts = v),
          ),
          if (Device.supported) ...[
            item(
              'phone',
              0xFF0F6B57,
              'Ikon aplikasi',
              'Zamrud, kertas, malam, atau Cipi',
              onTap: () => openAppIcons(context),
            ),
            item(
              'pencil',
              0xFFE8590C,
              'Tombol catat di pengaturan cepat',
              'Tarik layar dari atas, ketuk, langsung mencatat',
              onTap: () => once(context, () => addQuickTile(context)),
            ),
          ],
          ...more(
            'look',
            'Ikon, mata uang, getaran, dan suara',
            () => [
              sw(
                'brief',
                0xFF7048E8,
                'Harga dalam jam kerja',
                'Tampil saat mencatat, dihitung dari pemasukan bulananmu',
                s.extra['work_price'] != false,
                (v) => set(() => s.extra['work_price'] = v),
              ),
              sw(
                'heart',
                0xFFE64980,
                'Tanya puas atau menyesal',
                'Untuk belanja besar, beberapa hari setelahnya',
                s.extra['worth_off'] != true,
                (v) => set(() => s.extra['worth_off'] = !v),
              ),
              sw(
                'sparkle',
                0xFFF59F00,
                'Suasana hari raya',
                'Hiasan dan ucapan di Ramadan, Lebaran, Agustus, dan ulang tahunmu',
                s.extra['season_off'] != true,
                (v) => set(() => s.extra['season_off'] = !v),
              ),
              sw(
                'image',
                0xFF1C7ED6,
                'Kenangan di Beranda',
                'Catatan di tanggal yang sama tahun lalu',
                s.extra['memory_off'] != true,
                (v) => set(() => s.extra['memory_off'] = !v),
              ),
              sw(
                'palette',
                0xFFE8590C,
                'Warna tiap tab',
                'Statistik, Rencana, dan Dompet punya warna sendiri',
                s.tabColors,
                (v) => set(() => s.tabColors = v),
              ),
              sw(
                'eye',
                0xFF212529,
                'Latar hitam pekat',
                'Untuk tema gelap di layar AMOLED',
                s.amoled,
                (v) => set(() => s.amoled = v),
              ),
              item(
                'grid',
                0xFFE64980,
                'Gaya ikon',
                'Ikon kategori dan dompet',
                trailing: val(switch (s.iconStyle) {
                  'emoji' => 'Emoji 3D',
                  'line' => 'Garis',
                  _ => 'Ikut tema',
                }),
                onTap: () async {
                  final v = await choose(context, 'Gaya ikon', [
                    ('illus', 'Ikut tema (kertas atau cetak kayu)'),
                    ('emoji', 'Emoji 3D (lucu)'),
                    ('line', 'Garis (polos)'),
                  ], s.iconStyle);
                  if (v != null) set(() => s.iconStyle = v);
                },
              ),
              item(
                'coins',
                0xFF0CA678,
                'Simbol mata uang',
                'Ditampilkan sebelum jumlah',
                trailing: val(s.currencySymbol),
                onTap: () async {
                  final v = await choose(context, 'Simbol mata uang', [
                    ('Rp', 'Rp (Rupiah)'),
                    (r'$', r'$ (Dolar)'),
                    ('€', '€ (Euro)'),
                    ('£', '£ (Pound)'),
                    ('¥', '¥ (Yen/Yuan)'),
                    ('RM', 'RM (Ringgit)'),
                    (r'S$', r'S$ (Dolar Singapura)'),
                    ('₹', '₹ (Rupee)'),
                  ], s.currencySymbol);
                  if (v != null) set(() => s.currencySymbol = v);
                },
              ),
              sw(
                'cash',
                0xFF1C7ED6,
                'Tampilkan simbol',
                'Contoh: ${s.currencySymbol} 25.000',
                s.showSymbol,
                (v) => set(() => s.showSymbol = v),
              ),
              sw(
                'list',
                0xFF7048E8,
                'Pemisah ribuan',
                'Titik di antara ribuan',
                s.thousandsSeparator,
                (v) => set(() => s.thousandsSeparator = v),
              ),
              sw(
                'vibrate',
                0xFF5C940D,
                'Getaran keypad',
                'Bergetar halus saat mengetik jumlah',
                s.haptics,
                (v) => set(() => s.haptics = v),
              ),
              sw(
                'music',
                0xFFF59F00,
                'Efek suara',
                'Bunyi koin saat menyimpan dan sorak saat target tercapai',
                s.sounds,
                (v) {
                  set(() => s.sounds = v);
                  if (v) Sfx.coin.play();
                },
              ),
            ],
          ),
        ],
      ),
    );
    final lookAny = take();
    final period = SectionCard(
      title: 'Periode & keamanan',
      child: Column(
        children: [
          item(
            'cal',
            0xFF1C7ED6,
            'Tanggal mulai bulan',
            'Cocokkan dengan tanggal gajian',
            trailing: val('${s.monthStart}'),
            onTap: () async {
              final v = await choose(context, 'Tanggal mulai bulan', [
                for (var i = 1; i <= 28; i++) (i, 'Tanggal $i'),
              ], s.monthStart);
              if (v != null) set(() => s.monthStart = v);
            },
          ),
          item(
            'calcheck',
            0xFF0B7285,
            'Hari pertama minggu',
            'Dipakai di statistik mingguan',
            trailing: val(hariPanjang[s.weekStart - 1]),
            onTap: () async {
              final v = await choose(context, 'Hari pertama', [
                (DateTime.monday, 'Senin'),
                (DateTime.sunday, 'Minggu'),
                (DateTime.saturday, 'Sabtu'),
              ], s.weekStart);
              if (v != null) set(() => s.weekStart = v);
            },
          ),
          item(
            'lock',
            0xFFD6336C,
            'Kunci PIN',
            'Minta PIN saat membuka aplikasi',
            trailing: val(s.pin.isEmpty ? 'Mati' : 'Aktif'),
            onTap: () async {
              if (s.pin.isNotEmpty &&
                  !await confirmIdentity(
                    context,
                    'Ubah atau matikan PIN',
                    always: true,
                  )) {
                return;
              }
              if (context.mounted) {
                unawaited(showPanel(context, (_) => const PinSetup()));
              }
            },
          ),
          if (s.pin.isNotEmpty)
            item(
              'clock',
              0xFFE8590C,
              'Kunci otomatis',
              'Kunci lagi setelah aplikasi ditinggal',
              trailing: val(lockAfterLabel(s.lockAfter)),
              onTap: () async {
                final v = await choose(context, 'Kunci otomatis', [
                  for (final o in lockAfterOptions)
                    (o, lockAfterLabel(o, long: true)),
                ], s.lockAfter);
                if (v == null || v == s.lockAfter) return;
                // Memperlama kunci otomatis melemahkan perlindungan: minta PIN.
                final weaker = s.lockAfter >= 0 && (v < 0 || v > s.lockAfter);
                if (weaker &&
                    context.mounted &&
                    !await confirmIdentity(
                      context,
                      'Ubah kunci otomatis',
                      always: true,
                    )) {
                  return;
                }
                set(() => s.lockAfter = v);
              },
            ),
          if (s.pin.isNotEmpty)
            sw(
              'shield',
              0xFF0B7285,
              'Konfirmasi tindakan penting',
              'Minta PIN sebelum ekspor, hapus semua data, atau ganti kata sandi',
              s.confirmSensitive,
              (v) async {
                if (!v &&
                    !await confirmIdentity(
                      context,
                      'Matikan konfirmasi tindakan penting',
                    )) {
                  return;
                }
                set(() => s.confirmSensitive = v);
              },
            ),
          sw(
            'warn',
            0xFFF59F00,
            'Peringatan data rahasia',
            'Ingatkan bila catatan berisi PIN, kata sandi, atau nomor kartu',
            s.secretWarn,
            (v) => set(() => s.secretWarn = v),
          ),
          item(
            'vault',
            DbStatus.encrypted ? 0xFF0CA678 : 0xFF868E96,
            'Enkripsi data',
            DbStatus.encrypted
                ? 'Data di perangkat ini terenkripsi AES-256'
                : 'Belum terenkripsi di perangkat ini',
            trailing: val(DbStatus.encrypted ? 'Aktif' : 'Mati'),
            onTap: () => showPanel(context, (_) => const EncryptionInfo()),
          ),
          if (s.pin.isNotEmpty && Biometric.platformOk)
            sw(
              'finger',
              0xFF7048E8,
              'Sidik jari / wajah',
              'Buka kunci tanpa mengetik PIN',
              s.biometric,
              (v) async {
                if (v && !await Biometric.available()) {
                  if (context.mounted) {
                    toast(
                      context,
                      'Perangkat ini belum mengatur sidik jari atau wajah',
                    );
                  }
                  return;
                }
                if (v && !await Biometric.authenticate()) return;
                set(() => s.biometric = v);
              },
            ),
        ],
      ),
    );
    final periodAny = take();
    final remind = SectionCard(
      title: 'Pengingat',
      subtitle: !Notifier.supported
          ? 'Notifikasi pengingat tersedia di aplikasi HP dan desktop'
          : Notifier.whileOpenOnly
          ? 'Di Linux, pengingat muncul selama Catatku terbuka (yang terlewat '
                'hari ini muncul saat dibuka)'
          : null,
      child: Column(
        children: [
          sw(
            'bell',
            0xFFF59F00,
            'Pengingat harian',
            'Ingatkan mencatat setiap pukul ${two(s.remindHour)}.00',
            s.remindDaily,
            (v) async {
              if (v &&
                  Notifier.supported &&
                  !await Notifier.requestPermission()) {
                if (context.mounted) {
                  toast(context, 'Izinkan notifikasi Catatku di pengaturan HP');
                }
                return;
              }
              set(() => s.remindDaily = v);
              unawaited(rescheduleReminders(r));
            },
          ),
          if (s.remindDaily)
            item(
              'clock',
              0xFF1C7ED6,
              'Jam pengingat',
              'Waktu notifikasi harian',
              trailing: val('${two(s.remindHour)}.00'),
              onTap: () async {
                final v = await choose(context, 'Jam pengingat', [
                  for (var h = 6; h <= 23; h++) (h, '${two(h)}.00'),
                ], s.remindHour);
                if (v != null) {
                  set(() => s.remindHour = v);
                  unawaited(rescheduleReminders(r));
                }
              },
            ),
          sw(
            'calcheck',
            0xFFE8590C,
            'Tagihan & utang jatuh tempo',
            'Tagihan, utang, kartu kredit, arisan, dan garansi',
            s.remindBills,
            (v) async {
              if (v &&
                  Notifier.supported &&
                  !await Notifier.requestPermission()) {
                if (context.mounted) {
                  toast(context, 'Izinkan notifikasi Catatku di pengaturan HP');
                }
                return;
              }
              set(() => s.remindBills = v);
              unawaited(rescheduleReminders(r));
            },
          ),
          sw(
            'target',
            0xFF0CA678,
            'Anggaran hampir habis',
            'Saat terpakai 80% dan saat batasnya terlewati',
            s.remindBudget,
            (v) async {
              if (v &&
                  Notifier.supported &&
                  !await Notifier.requestPermission()) {
                if (context.mounted) {
                  toast(context, 'Izinkan notifikasi Catatku di pengaturan HP');
                }
                return;
              }
              // Dinyalakan lagi: yang sudah lewat batas dianggap diketahui.
              s.extra.remove('budget_shown');
              set(() => s.remindBudget = v);
            },
          ),
          sw(
            'medal',
            0xFFF59F00,
            'Laporan akhir bulan',
            'Level boros atau hemat, hari terakhir bulan pukul 19.00',
            s.remindLevel,
            (v) async {
              if (v &&
                  Notifier.supported &&
                  !await Notifier.requestPermission()) {
                if (context.mounted) {
                  toast(context, 'Izinkan notifikasi Catatku di pengaturan HP');
                }
                return;
              }
              set(() => s.remindLevel = v);
              unawaited(rescheduleReminders(r));
            },
          ),
          sw(
            'scales',
            0xFF1C7ED6,
            'Batas lapor SPT',
            'Tanggal 1 dan 24 Maret, sampai ditandai sudah lapor',
            s.remindTax,
            (v) async {
              if (v &&
                  Notifier.supported &&
                  !await Notifier.requestPermission()) {
                if (context.mounted) {
                  toast(context, 'Izinkan notifikasi Catatku di pengaturan HP');
                }
                return;
              }
              set(() => s.remindTax = v);
              unawaited(rescheduleReminders(r));
            },
          ),
        ],
      ),
    );
    final remindAny = take();
    final manage = SectionCard(
      padding: folded,
      title: 'Kelola',
      child: Column(
        children: [
          item(
            'grid',
            0xFF64748B,
            'Semua fitur',
            'Patungan, cicilan, arisan, laporan, dan alat lain',
            onTap: () => openFeatures(context),
          ),
          item(
            'tag',
            0xFFE8590C,
            'Kategori',
            'Tambah, ubah, dan urutkan kategori',
            onTap: () => openCategories(context),
          ),
          item(
            'sync',
            0xFF1C7ED6,
            'Sinkronisasi',
            syncLabel(SyncService.instance),
            onTap: () => openSync(context),
          ),
          if (BankNotices.supported)
            item(
              'bank',
              0xFF0B7285,
              'Notifikasi bank',
              s.bankOn
                  ? (s.bankTrusted.isEmpty
                        ? 'Transaksi dari aplikasi bank ditawarkan untuk dicatat'
                        : 'Bank yang dipercaya langsung dicatat')
                  : 'Mati',
              onTap: () => openBankInbox(context),
            ),
          if (!s.simple) ...[
            ListenableBuilder(
              listenable: TelegramService.instance ?? ValueNotifier(0),
              builder: (context, _) => item(
                'phone',
                0xFF229ED9,
                'Bot Telegram',
                telegramLabel(TelegramService.instance),
                onTap: () => openTelegram(context),
              ),
            ),
            item(
              'sparkle',
              0xFF7048E8,
              'Asisten AI',
              s.aiReady
                  ? 'AI daring: ${s.aiProvider.label}'
                  : 'Mode offline · catat lewat chat dan insight',
              onTap: () async {
                await showPanel(context, (_) => const AiSettingsSheet());
                set(() {});
              },
            ),
          ],
          item(
            'book',
            0xFFF59F00,
            'Buku',
            'Pisahkan catatan pribadi, usaha, atau liburan',
            onTap: () => openBooks(context),
          ),
          item(
            'repeat',
            0xFF1C7ED6,
            'Tagihan & langganan',
            'Yang berulang otomatis: sewa, internet, gaji',
            onTap: () => openBills(context),
          ),
          item(
            'trash',
            0xFFD92D20,
            'Tempat sampah',
            'Kembalikan catatan yang terhapus dalam 90 hari',
            onTap: () => openTrash(context),
          ),
          ...more(
            'manage',
            'Bookmark, arsip, dan profil awal',
            () => [
              item(
                'user',
                0xFF0CA678,
                'Profil awal',
                'Mahasiswa, pekerja, keluarga, atau usaha',
                onTap: () => openStarter(context),
              ),
              item(
                'bookmark',
                0xFFB7892B,
                'Bookmark',
                'Catatan yang kamu tandai',
                onTap: () => openTxnSheet(
                  context,
                  'Bookmark',
                  (r) => r.allTxns.where((t) => t.bookmarked).toList(),
                ),
              ),
              item(
                'archive',
                0xFF64748B,
                'Arsip',
                'Catatan yang diarsipkan (tetap dihitung di saldo)',
                onTap: () => openTxnSheet(
                  context,
                  'Arsip',
                  (r) => r.allTxns.where((t) => t.archived).toList(),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    if (!s.simple) later('Bot Telegram', '');
    final manageAny = take();
    // Alat dibuka dari "Semua fitur". Di sini hanya muncul saat dicari, supaya
    // Pengaturan tidak panjang tetapi tetap bisa menemukannya.
    final tools = words.isEmpty
        ? const SizedBox.shrink()
        : SectionCard(
            title: 'Alat',
            child: Column(
              children: [
                item(
                  'user',
                  0xFF0F5C4D,
                  'Profil saya',
                  'Foto, nama, tanggal lahir, umur, dan jenis kelamin',
                  onTap: () => openUserProfile(context),
                ),
                item(
                  'piggy',
                  0xFF0CA678,
                  'Target',
                  'Tabungan untuk tujuan tertentu',
                  onTap: () => openGoals(context),
                ),
                item(
                  'pie',
                  0xFF0F5C4D,
                  'Anggaran',
                  'Batas belanja harian, mingguan, atau bulanan',
                  onTap: () => openBudgets(context),
                ),
                item(
                  'handcoins',
                  0xFFE8590C,
                  'Utang & piutang',
                  'Pinjaman, cicilan, dan yang meminjam darimu',
                  onTap: () => openDebts(context),
                ),
                item(
                  'home',
                  0xFF7048E8,
                  'Aset & liabilitas',
                  'Barang, properti, penyusutan, dan utang',
                  onTap: () => openAssets(context),
                ),
                item(
                  'crown',
                  0xFFF59F00,
                  'Level kekayaan',
                  'Julukan, perkiraan desil, dan kelas pengeluaran',
                  onTap: () => openWealth(context),
                ),
                item(
                  'invest',
                  0xFF0CA678,
                  'Investasi',
                  'Emas, reksa dana, saham, dan deposito',
                  onTap: () => openInvestments(context),
                ),
                item(
                  'trend',
                  0xFF0CA678,
                  'Perkiraan saldo',
                  'Saldo beberapa minggu ke depan',
                  onTap: () => openForecast(context),
                ),
                item(
                  'brief',
                  0xFF7048E8,
                  'Reimburse',
                  'Biaya kantor yang menunggu diganti',
                  onTap: () => openReimburse(context),
                ),
                item(
                  'people',
                  0xFFE64980,
                  'Patungan',
                  'Bagi tagihan bersama dan catat yang ditalangi',
                  onTap: () => openPatungan(context),
                ),
                item(
                  'bag',
                  0xFFE64980,
                  'Daftar keinginan',
                  'Tahan dulu beberapa hari sebelum membeli',
                  onTap: () => openWishes(context),
                ),
                item(
                  'health',
                  0xFFE64980,
                  'Cek kesehatan keuangan',
                  'Skor dari tabungan, dana darurat, cicilan, dan utang',
                  onTap: () => openHealth(context),
                ),
                item(
                  'medal',
                  0xFFF59F00,
                  'Level belanja',
                  'Laporan akhir bulan: boros atau hemat, dan julukanmu',
                  onTap: () => openSpendLevel(context),
                ),
                item(
                  'brief',
                  0xFF7048E8,
                  'Bagi gaji',
                  '50/30/20 dan pola lain, langsung jadi anggaran',
                  onTap: () => openSalarySplit(context),
                ),
                item(
                  'arisan',
                  0xFFAE3EC9,
                  'Arisan',
                  'Kocok, catat iuran, dan lihat giliran',
                  onTap: () => openArisans(context),
                ),
                item(
                  'cart',
                  0xFFD6336C,
                  'Daftar belanja',
                  'Centang di toko, harga terakhir diingat',
                  onTap: () => openShopping(context),
                ),
                item(
                  'party',
                  0xFFAE3EC9,
                  'Rencana acara',
                  'Nikah, mudik, syukuran, dengan biaya per pos',
                  onTap: () => openEvents(context),
                ),
                item(
                  'people',
                  0xFF1C7ED6,
                  'Kas bersama',
                  'Iuran RT, kelas, atau komunitas dan laporannya',
                  onTap: () => openKas(context),
                ),
                item(
                  'scales',
                  0xFF1C7ED6,
                  'Bandingkan bulan',
                  'Kategori yang naik dan turun',
                  onTap: () => openCompare(context),
                ),
                item(
                  'hourglass',
                  0xFFF59F00,
                  'Simulasi masa depan',
                  'Dana sekolah, pensiun, dan nabung rutin',
                  onTap: () => openFuture(context),
                ),
                item(
                  'percent',
                  0xFFE8590C,
                  'Simulasi cicilan',
                  'KPR, motor, paylater, dan cek bunga aslinya',
                  onTap: () => openLoan(context),
                ),
                item(
                  'target',
                  0xFF7048E8,
                  'Rencana lunas utang',
                  'Urutan melunasi dan kapan bebas utang',
                  onTap: () => openPayoff(context),
                ),
                item(
                  'hash',
                  0xFF7048E8,
                  'Tag',
                  'Ringkasan per #tag dari catatan',
                  onTap: () => openTags(context),
                ),
                item(
                  'list',
                  0xFF1C7ED6,
                  'Riwayat',
                  'Cari, saring, dan ubah banyak catatan sekaligus',
                  onTap: () => openHistory(context),
                ),
                item(
                  'receipt',
                  0xFF0F5C4D,
                  'Struk bulanan',
                  'Belanja sebulan dalam satu struk, bisa dibagikan',
                  onTap: () => openStruk(context),
                ),
                item(
                  'sparkle',
                  0xFFE64980,
                  'Kilas balik',
                  'Cerita keuanganmu dalam setahun',
                  onTap: () => openRecap(context),
                ),
                item(
                  'pdf',
                  0xFFD92D20,
                  'Laporan PDF',
                  'Ringkasan bulanan atau tahunan, siap dicetak',
                  onTap: () async {
                    if (await confirmIdentity(context, 'Buat laporan PDF') &&
                        context.mounted) {
                      unawaited(openReport(context));
                    }
                  },
                ),
                item(
                  'scales',
                  0xFFF59F00,
                  'Rekap SPT Tahunan',
                  'Harta, utang, dan perkiraan pajak untuk Coretax',
                  onTap: () => openTaxRecap(context),
                ),
                item(
                  'charity',
                  0xFF7048E8,
                  'Hitung sedekah',
                  'Sisihkan sebagian pemasukan untuk infak dan sedekah',
                  onTap: () => openSedekah(context),
                ),
                if (!s.simple)
                  item(
                    'mosque',
                    0xFF0CA678,
                    'Kalkulator zakat',
                    'Zakat harta, penghasilan, dan fitrah',
                    onTap: () => openZakat(context),
                  ),
                if (!s.simple)
                  item(
                    'shop',
                    0xFF0F5C4D,
                    'Mode usaha',
                    'Nota, stok, piutang, laba rugi, pajak UMKM',
                    onTap: () => openBusiness(context),
                  ),
              ],
            ),
          );
    final toolsAny = take();
    final data = SectionCard(
      padding: folded,
      title: 'Data',
      subtitle: SyncService.instance?.user == null
          ? 'Semua data tersimpan di perangkat ini, tidak dikirim ke server'
          : 'Tersimpan di perangkat ini dan disinkronkan terenkripsi',
      child: Column(
        children: [
          item(
            'bank',
            0xFF1C7ED6,
            'Impor mutasi bank',
            'E-statement PDF, Excel, CSV, atau teks',
            onTap: () => openStatementImport(context),
          ),
          item(
            'export',
            0xFF1C7ED6,
            'Cadangkan ke berkas',
            kIsWeb || s.backupPhotos
                ? 'Seluruh data dan foto struk'
                : 'Seluruh data tanpa foto struk',
            onTap: () async {
              if (!await confirmIdentity(context, 'Cadangkan ke berkas')) {
                return;
              }
              if (!context.mounted) return;
              try {
                final b = await makeBackup(r, withPhotos: s.backupPhotos);
                if (!context.mounted) return;
                final ok = await _save(
                  context,
                  'catatku-cadangan-${_stamp()}.${b.ext}',
                  () => b.bytes,
                  mime: b.ext == 'zip' ? 'application/zip' : 'application/json',
                );
                if (!ok || !context.mounted) return;
                toast(
                  context,
                  b.skipped
                      ? 'Catatan disimpan tanpa foto karena fotonya lebih dari '
                            '120 MB. Pakai Google Drive untuk fotonya.'
                      : b.photos > 0
                      ? 'Cadangan disimpan dengan ${b.photos} foto struk'
                      : 'Cadangan disimpan',
                );
              } catch (e) {
                if (context.mounted) toast(context, friendlyError(e));
              }
            },
          ),
          // Di web foto tersimpan di dalam catatannya, jadi selalu ikut.
          if (!kIsWeb)
            sw(
              'receipt',
              0xFF0F5C4D,
              'Foto struk ikut cadangan',
              'Untuk cadangan ke berkas dan Google Drive',
              s.backupPhotos,
              (v) => set(() => s.backupPhotos = v),
            ),
          if (!kIsWeb)
            sw(
              'vault',
              0xFF0B7285,
              'Cadangan otomatis',
              s.extra['backup_error'] != null
                  ? 'Gagal terakhir kali. ${s.extra['backup_error']}'
                  : s.lastBackup == null
                  ? 'Salinan harian di perangkat (5 terakhir), tanpa foto'
                  : 'Terakhir ${s.lastBackup}, 5 salinan disimpan, tanpa foto',
              s.autoBackup,
              (v) {
                set(() => s.autoBackup = v);
                if (v) runAutoBackup(r, force: true);
              },
            ),
          item(
            'vault',
            0xFF1C7ED6,
            'Cadangan Google Drive',
            driveLabel(context),
            onTap: () async {
              await openDrive(context);
              set(() {});
            },
          ),
          item(
            'restore',
            0xFF495057,
            'Pulihkan',
            kIsWeb
                ? 'Muat data dari berkas atau teks cadangan'
                : 'Dari salinan di perangkat ini, berkas, atau teks',
            onTap: () async {
              if (await confirmIdentity(context, 'Pulihkan cadangan') &&
                  context.mounted) {
                unawaited(openRestore(context));
              }
            },
          ),
          item(
            'folder',
            0xFF5C7CFA,
            '${r.txns.length} catatan tersimpan',
            r.packedCount > 0
                ? '${r.packedCount} catatan yang lebih dari setahun disimpan ringkas. Semuanya tetap ada di Riwayat.'
                : 'Yang lebih dari setahun nanti disimpan ringkas supaya aplikasi tetap ringan, dan tetap ada di Riwayat',
            onTap: () =>
                pushScreen<void>(context, (_) => const HistoryScreen()),
          ),
          ...more(
            'data',
            'Impor dan ekspor berkas',
            () => [
              item(
                'import',
                0xFF7048E8,
                'Impor CSV',
                'Dari aplikasi lain, kolomnya diatur sendiri',
                onTap: () async {
                  final choice = await choose(context, 'Impor CSV', [
                    (true, 'Pilih berkas .csv'),
                    (false, 'Tempel teks CSV'),
                  ], null);
                  if (choice == null || !context.mounted) return;
                  String? text;
                  if (choice) {
                    text = await pickTextFile(['csv', 'txt']);
                    if (text == null) return;
                  }
                  if (context.mounted) {
                    unawaited(openCsvImport(context, initial: text));
                  }
                },
              ),
              item(
                'excel',
                0xFF1D6F42,
                'Ekspor Excel',
                'Berkas .xlsx berisi transaksi, ringkasan, kategori, dompet',
                onTap: () async {
                  if (!await confirmIdentity(context, 'Ekspor Excel')) return;
                  if (!context.mounted) return;
                  final ok = await _save(
                    context,
                    'catatku-${_stamp()}.xlsx',
                    () => buildXlsx(r),
                    mime: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                  );
                  if (ok && context.mounted) {
                    toast(context, 'Berkas Excel disimpan');
                  }
                },
              ),
              item(
                'csv',
                0xFF0CA678,
                'Ekspor CSV',
                'Teks sederhana untuk aplikasi lain',
                onTap: () async {
                  if (!await confirmIdentity(context, 'Ekspor CSV')) return;
                  if (!context.mounted) return;
                  final ok = await _save(
                    context,
                    'catatku-${_stamp()}.csv',
                    () => Uint8List.fromList(utf8.encode(exportCsv(r))),
                    mime: 'text/csv',
                  );
                  if (ok && context.mounted) {
                    toast(context, 'Berkas CSV disimpan');
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
    final dataAny = take();

    final about = SectionCard(
      title: 'Tentang & privasi',
      subtitle: 'Tanpa iklan, tanpa pelacak',
      child: Column(
        children: [
          item(
            'shield',
            0xFF0B7285,
            'Kebijakan privasi',
            'Data apa yang disimpan dan cara menghapusnya',
            onTap: () => openPrivacy(context),
          ),
          if (Updater.supported)
            ListenableBuilder(
              listenable: Updater.instance,
              builder: (context, _) => item(
                'import',
                0xFF1C7ED6,
                'Pembaruan aplikasi',
                updateLabel(),
                onTap: () => openUpdate(context),
              ),
            ),
          item(
            'list',
            0xFFE8590C,
            'Catatan galat',
            r.errors.isEmpty
                ? 'Tidak ada masalah yang tercatat'
                : '${r.errors.length} masalah tercatat di perangkat ini',
            onTap: () async {
              await openErrorLog(context);
              if (mounted) setState(() {});
            },
          ),
          item(
            'scales',
            0xFF495057,
            'Lisensi',
            'Huruf, ikon, logo, dan pustaka pihak ketiga',
            onTap: () => openLicenses(context),
          ),
          item(
            'fire',
            0xFFD92D20,
            'Hapus semua data di perangkat ini',
            'Kembali ke data bawaan, tidak bisa dibatalkan',
            onTap: () async {
              if (await confirmIdentity(context, 'Hapus semua data') &&
                  context.mounted) {
                unawaited(openWipeLocal(context));
              }
            },
          ),
        ],
      ),
    );
    if (Updater.supported) later('Pembaruan aplikasi', '');
    final aboutAny = take();

    Widget column(List<(bool, Widget)> list) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (any, card) in list)
          if (any)
            Padding(padding: const EdgeInsets.only(bottom: 16), child: card),
      ],
    );
    final pad = context.wide ? 28.0 : 16.0;
    final me = r.profile;
    final line = me == null ? '' : profileLine(me, DateTime.now());
    final profile = AppCard(
      padding: const EdgeInsets.all(18),
      onTap: () => openUserProfile(context),
      child: Row(
        children: [
          ProfileAvatar(me?.name ?? '', photo: me?.photo, size: 52),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  me == null || me.name.isEmpty ? 'Profil saya' : me.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 2),
                Text(
                  line.isNotEmpty
                      ? line
                      : me == null || me.isBlank
                      ? 'Isi nama dan tanggal lahirmu'
                      : 'Lengkapi profilmu',
                  style: TextStyle(color: context.c.mute, fontSize: 14),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(PhF.shieldCheck, size: 15, color: context.c.brand),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        '${SyncService.instance?.user == null ? 'Privat & offline' : 'Privat & terenkripsi'} · ${r.allTxns.length} catatan',
                        style: TextStyle(
                          color: context.c.mute,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Icon(PhB.caretRight, size: 16, color: context.c.faint),
        ],
      ),
    );

    final cards = [
      (lookAny, look),
      (periodAny, period),
      (remindAny, remind),
      (manageAny, manage),
      (toolsAny, tools),
      (dataAny, data),
      (aboutAny, about),
    ];
    final top = [
      const PageTitle('Pengaturan'),
      FadeIn(child: profile),
      const SizedBox(height: 16),
      TextField(
        controller: _search,
        decoration: const InputDecoration(
          prefixIcon: Icon(PhR.magnifyingGlass),
          hintText: 'Cari pengaturan atau alat',
        ),
        onChanged: (v) => setState(() => q = v),
      ),
      const SizedBox(height: 16),
      if (!cards.any((x) => x.$1))
        const EmptyState(
          icon: 'gear',
          mood: Mood.think,
          title: 'Pengaturan tidak ditemukan',
          subtitle: 'Coba kata lain, mis. "tema" atau "cadangan"',
        ),
    ];
    final version = Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Center(
        child: Text(
          'Catatku $appVersion',
          style: TextStyle(color: context.c.faint, fontSize: 13),
        ),
      ),
    );
    final edge = EdgeInsets.fromLTRB(
      pad,
      context.wide ? 24 : 12,
      pad,
      context.wide ? 40 : 112,
    );
    if (!context.twoCol) {
      // Tiap kartu menjadi anak daftar sendiri, jadi yang belum terlihat
      // tidak ikut disusun saat tab ini dibuka.
      return ListView(
        padding: edge,
        children: [
          ...top,
          for (final (any, card) in cards)
            if (any)
              Padding(padding: const EdgeInsets.only(bottom: 16), child: card),
          version,
        ],
      );
    }
    return ListView(
      padding: edge,
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1144),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ...top,
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: column(cards.sublist(0, 3))),
                    const SizedBox(width: 16),
                    Expanded(child: column(cards.sublist(3))),
                  ],
                ),
                version,
              ],
            ),
          ),
        ),
      ],
    );
  }
}

String exportCsv(Repository r) {
  final rows = [
    [
      'Tanggal',
      'Jam',
      'Jenis',
      'Kategori',
      'Akun',
      'Ke akun',
      'Jumlah',
      'Buku',
      'Catatan',
    ],
  ];
  final list = [...r.allTxns]
    ..sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
  for (final t in list) {
    // Satu baris per kategori bila dibagi, sama seperti di Excel, supaya
    // jumlah per kategorinya benar.
    final parts = t.kind == TxKind.transfer
        ? [(t.categoryId, t.amount)]
        : t.parts;
    for (final (cat, amount) in parts) {
      rows.add([
        ymd(t.occurredAt),
        ftime(t.occurredAt),
        {
          TxKind.expense: 'Pengeluaran',
          TxKind.income: 'Pemasukan',
          TxKind.transfer: 'Transfer',
        }[t.kind]!,
        _catPath(r, cat),
        r.account(t.accountId)?.name ?? '',
        r.account(t.toAccountId)?.name ?? '',
        '$amount',
        r.book(t.bookId)?.name ?? '',
        t.memo,
      ]);
    }
  }
  return rows.map((x) => x.map(csvEscape).join(',')).join('\n');
}

/// "Induk/Sub" supaya bisa dibaca lagi oleh impor CSV.
String _catPath(Repository r, String? id) {
  final c = r.category(id);
  if (c == null) return '';
  final p = r.category(c.parentId);
  return p == null || p.deleted ? c.name : '${p.name}/${c.name}';
}

/// Membuat lalu menyimpan berkas ekspor. Kegagalan (penyimpanan penuh, izin
/// ditolak) disampaikan, tidak diam saja.
Future<bool> _save(
  BuildContext context,
  String name,
  Uint8List Function() bytes, {
  required String mime,
}) async {
  try {
    return await saveFile(name, bytes(), mime: mime);
  } catch (e) {
    if (context.mounted) {
      toast(context, 'Berkas belum tersimpan. ${friendlyError(e)}');
    }
    return false;
  }
}

String _stamp() {
  final n = DateTime.now();
  return '${n.year}${two(n.month)}${two(n.day)}';
}

class CopySheet extends StatelessWidget {
  const CopySheet({
    super.key,
    required this.title,
    required this.text,
    required this.note,
  });
  final String title, text, note;
  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PanelHeader(title),
      panelBody([
        Text(note, style: TextStyle(color: context.c.mute)),
        const SizedBox(height: 8),
        Container(
          height: 220,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: context.c.surface,
            borderRadius: context.look.small,
            border: Border.all(color: context.c.line),
          ),
          child: SingleChildScrollView(
            child: SelectableText(
              text,
              style: const TextStyle(fontFamily: kMono, fontSize: 12),
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (context.mounted) toast(context, 'Disalin');
          },
          icon: const Icon(PhR.copy),
          label: const Text('Salin'),
        ),
      ]),
    ],
  );
}

// ---------------------------------------------------------------- PIN
class PinPad extends StatelessWidget {
  const PinPad({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 4; i++)
              Container(
                width: 16,
                height: 16,
                margin: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(width: 2, color: context.c.brand),
                  color: i < value.length ? context.c.brand : null,
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: 280,
          child: GridView.count(
            padding: EdgeInsets.zero,
            crossAxisCount: 3,
            shrinkWrap: true,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.6,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (final k in [
                '1',
                '2',
                '3',
                '4',
                '5',
                '6',
                '7',
                '8',
                '9',
                '',
                '0',
                '⌫',
              ])
                k.isEmpty
                    ? const SizedBox.shrink()
                    : Material(
                        color: context.c.surface,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: context.look.small,
                          side: BorderSide(color: context.c.line),
                        ),
                        child: InkWell(
                          borderRadius: context.look.small,
                          onTap: () => onChanged(
                            k == '⌫'
                                ? (value.isEmpty
                                      ? ''
                                      : value.substring(0, value.length - 1))
                                : (value.length < 4 ? value + k : value),
                          ),
                          child: Center(
                            child: k == '⌫'
                                ? const Icon(
                                    PhR.backspace,
                                    semanticLabel: 'Hapus',
                                  )
                                : Text(
                                    k,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),
                      ),
            ],
          ),
        ),
      ],
    );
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
                r.settings
                  ..pin = ''
                  ..biometric = false;
                r.saveSettings();
                Navigator.pop(context);
                toast(context, 'PIN dimatikan');
              },
              child: const Text('Matikan PIN'),
            ),
        ]),
      ],
    );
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
  Timer? _tick;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Perbarui hitung mundur saat harus menunggu karena PIN salah berkali-kali.
    final r = AppScope.read(context);
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && PinGuard(r).waitUntil != null) setState(() {});
    });
    if (r.settings.biometric) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _bio());
    }
  }

  bool _asking = false;

  Future<void> _bio() async {
    if (_asking) return;
    _asking = true;
    final ok = await Biometric.authenticate();
    _asking = false;
    // PIN bisa sudah dimasukkan selagi dialog sidik jari terbuka.
    if (ok && mounted) widget.onUnlock();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.c.bg,
    body: Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const BrandMark(size: 64),
            const SizedBox(height: 16),
            Text('Masukkan PIN', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Catatanmu terkunci untuk privasi',
              style: TextStyle(color: context.c.mute),
            ),
            const SizedBox(height: 20),
            if (PinGuard(context.repo).remaining() case final w?)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'Terlalu banyak PIN salah. ${waitText(w)}.',
                  style: TextStyle(color: context.c.expense),
                ),
              ),
            PinPad(
              value: a,
              onChanged: (v) {
                final g = PinGuard(context.repo);
                if (g.remaining() != null) return;
                setState(() => a = v);
                if (v.length == 4) {
                  if (g.check(v)) {
                    widget.onUnlock();
                  } else {
                    setState(() => a = '');
                    toast(context, 'PIN salah');
                  }
                }
              },
            ),
            if (context.repo.settings.biometric && Biometric.platformOk) ...[
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: _bio,
                icon: const Icon(PhB.fingerprint),
                label: const Text('Pakai sidik jari / wajah'),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// Pemilih tema dengan contoh kecil: latar, sampul, dan kartu tiap tema.
class PalettePicker extends StatelessWidget {
  const PalettePicker({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final s = r.settings;
    final dark = context.c.dark;
    final big = isBigText(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Gaya tema',
          subtitle: 'Mengubah lukisan, warna, bentuk, huruf judul, dan ikon',
        ),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 24),
            child: LayoutBuilder(
              builder: (context, box) {
                final w = (box.maxWidth - 12) / 2;
                final h = w / (big ? .62 : .92);
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final (i, p) in palettes.indexed)
                      SizedBox(
                        // Yang terakhir selebar layar bila tidak berpasangan.
                        width: i.isEven && i == palettes.length - 1
                            ? box.maxWidth
                            : w,
                        height: h,
                        child: _ThemeSample(
                          p,
                          dark ? p.dark : p.light,
                          on: s.palette == p.key,
                          onTap: () {
                            haptic(context);
                            s.palette = p.key;
                            r.saveSettings();
                          },
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// Contoh kecil satu tema: latar, sampul dengan jilidnya, kartu, dan huruf
/// judulnya, digambar dengan bagian yang sama dengan aplikasinya.
class _ThemeSample extends StatelessWidget {
  const _ThemeSample(this.p, this.ac, {required this.on, required this.onTap});
  final Palette p;
  final AppColors ac;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: on,
      label: '${p.label}. ${p.tagline}',
      excludeSemantics: true,
      onTap: onTap,
      child: Pressable(
        onTap: onTap,
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.base),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: ac.bg,
            borderRadius: BorderRadius.circular(16),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: on ? ac.brand : context.c.line,
              width: on ? 2.4 : 1,
            ),
          ),
          child: Theme(
            data: Theme.of(context).copyWith(extensions: [ac]),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: PaintedPage(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                      child: ClipRect(
                        child: LayoutBuilder(
                          builder: (context, box) => FittedBox(
                            fit: BoxFit.contain,
                            alignment: Alignment.topCenter,
                            child: SizedBox(
                              width: box.maxWidth > box.maxHeight * 2
                                  ? 470
                                  : 230,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const NotebookCover(
                                    vivid: true,
                                    child: SizedBox(
                                      width: double.infinity,
                                      child: Text(
                                        'Rp 125.000',
                                        textScaler: TextScaler.noScaling,
                                        style: TextStyle(
                                          letterSpacing: -.5,
                                          fontSize: 28,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  // Beberapa ikon dari paketnya.
                                  AppCard(
                                    padding: const EdgeInsets.all(12),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        for (final (icon, color)
                                            in const [
                                              ('home', 0xFF2F9E6E),
                                              ('noodle', 0xFFE07A2F),
                                              ('plane', 0xFF2B7BD6),
                                              ('cat', 0xFFD6409F),
                                              ('bell', 0xFFC0392B),
                                              ('rice', 0xFF2F9E6E),
                                              ('cap', 0xFF7752E2),
                                              ('umbrella', 0xFF12A39B),
                                            ].take(
                                              box.maxWidth > box.maxHeight * 2
                                                  ? 8
                                                  : 4,
                                            ))
                                          IconTile(
                                            icon: icon,
                                            color: color,
                                            size: 42,
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Tulisannya di atas warna polos, bukan di atas lukisan.
                Container(
                  color: ac.surface,
                  padding: const EdgeInsets.fromLTRB(12, 8, 10, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              p.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: ac.look.font,
                                color: ac.ink,
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          if (p.special)
                            Container(
                              margin: const EdgeInsets.only(right: 6),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: ac.brandSoft,
                                borderRadius: ac.look.small,
                              ),
                              child: Text(
                                'Edisi khusus',
                                style: TextStyle(color: ac.ink, fontSize: 12),
                              ),
                            ),
                          if (on)
                            Icon(PhF.checkCircle, size: 18, color: ac.brand),
                        ],
                      ),
                      Text(
                        p.tagline,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: ac.mute, fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
