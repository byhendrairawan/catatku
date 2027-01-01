import '../../domain/pos.dart' show HeldOrder;
import 'entity.dart';

/// Pengaturan perangkat.
/// Kartu yang bisa diatur di Beranda (urutan bawaan), dengan namanya.
const homeCards = {
  'quick': 'Pintasan',
  'due': 'Perlu diurus',
  'watch': 'Peringatan belanja',
  'recent': 'Transaksi terbaru',
  'insight': 'Insight bulan ini',
  'forecast': 'Perkiraan saldo',
  'bills': 'Tagihan mendatang',
  'budgets': 'Anggaran',
  'nospend': 'Hari tanpa belanja',
};

class Settings {
  String theme = 'system'; // system | light | dark
  String currencySymbol = 'Rp';
  bool showSymbol = true;
  bool thousandsSeparator = true;
  int monthStart = 1;
  int weekStart = DateTime.monday; // 1..7
  String pin = '';
  bool hideAmounts = false;
  bool haptics = true;
  String? selectedBookId; // null = semua
  bool biometric = false;
  bool remindDaily = false;
  int remindHour = 20;
  bool remindBills = true;
  bool autoBackup = true;
  String? lastBackup; // yyyy-mm-dd
  int goldPrice = 0; // harga emas per gram untuk nisab zakat
  Json extra = {}; // penanda migrasi dan kolom versi lain

  /// Tema (lihat `palettes`), latar hitam pekat, dan gaya ikon. Tema yang sudah
  /// tidak ada (dari versi atau cadangan lama) menjadi tema bawaan.
  String get palette => switch (extra['palette']) {
    'jepang' => 'jepang',
    'jawa' => 'jawa',
    _ => 'lukisan',
  };
  set palette(String v) => extra['palette'] = v;
  bool get tabColors => extra['tabColors'] as bool? ?? true;
  set tabColors(bool v) => extra['tabColors'] = v;

  /// Warna aksen mengikuti wallpaper HP (Android 12 ke atas).
  bool get wallAccent => extra['wall_accent'] as bool? ?? false;
  set wallAccent(bool v) =>
      v ? extra['wall_accent'] = true : extra.remove('wall_accent');

  /// Jam pengingat harian diatur sendiri dari kebiasaan mencatat.
  bool get remindAuto => extra['remind_auto'] as bool? ?? false;
  set remindAuto(bool v) =>
      v ? extra['remind_auto'] = true : extra.remove('remind_auto');

  bool get amoled => extra['amoled'] as bool? ?? false;
  set amoled(bool v) => extra['amoled'] = v;
  String get iconStyle => extra['iconStyle'] as String? ?? 'illus';
  set iconStyle(String v) => extra['iconStyle'] = v;

  /// Mode sederhana: sembunyikan fitur lanjutan (usaha, kendaraan, zakat,
  /// tantangan, bot Telegram, asisten) supaya aplikasi terasa ringan.
  bool get simple => extra['simple'] as bool? ?? false;
  set simple(bool v) => extra['simple'] = v;

  /// Urutan kartu Beranda dan kartu yang disembunyikan.
  /// Hemat kuota: sinkron otomatis hanya lewat Wi-Fi, tidak lewat data
  /// seluler atau hotspot. Sinkron yang diminta langsung tetap jalan.
  bool get syncWifiOnly => extra['sync_wifi'] as bool? ?? false;
  set syncWifiOnly(bool v) =>
      v ? extra['sync_wifi'] = true : extra.remove('sync_wifi');

  /// Foto struk ikut disimpan ke berkas cadangan dan Google Drive.
  bool get backupPhotos => extra['backup_photos'] as bool? ?? true;
  set backupPhotos(bool v) => extra['backup_photos'] = v;

  List<String> get homeOrder {
    final saved = (extra['home_order'] as List?)?.cast<String>() ?? const [];
    return [
      ...saved.where(homeCards.containsKey),
      ...homeCards.keys.where((k) => !saved.contains(k)),
    ];
  }

  set homeOrder(List<String> v) => extra['home_order'] = v;
  Set<String> get homeHidden => {
    ...?(extra['home_hidden'] as List?)?.cast<String>(),
  };
  set homeHidden(Set<String> v) => extra['home_hidden'] = v.toList();

  /// Tahun kilas balik yang ajakannya sudah ditutup di Beranda.
  int get recapHidden => (extra['recap_hidden'] as num?)?.toInt() ?? 0;
  set recapHidden(int v) => extra['recap_hidden'] = v;

  /// Awal bulan (yyyy-mm-dd) yang laporan levelnya sudah ditutup di Beranda.
  String get levelHidden => extra['level_hidden'] as String? ?? '';
  set levelHidden(String v) => extra['level_hidden'] = v;

  /// Notifikasi laporan level boros atau hemat di hari terakhir bulan.
  bool get remindLevel => extra['remind_level'] as bool? ?? true;
  set remindLevel(bool v) => extra['remind_level'] = v;

  /// Foto struk ikut sinkron antar perangkat.
  bool get syncPhotos => extra['sync_photos'] == true;
  set syncPhotos(bool v) => extra['sync_photos'] = v;

  /// Notifikasi saat anggaran terpakai 80% dan saat habis.
  bool get remindBudget => extra['remind_budget'] as bool? ?? true;
  set remindBudget(bool v) => extra['remind_budget'] = v;

  /// Notifikasi saat satu jenis belanja terlalu tinggi (lihat spend_watch.dart).
  bool get remindWatch => extra['remind_watch'] as bool? ?? true;
  set remindWatch(bool v) => extra['remind_watch'] = v;

  /// Batas yang diubah pengguna: nama kelompok ke persen pemasukan, 0 = tidak
  /// diawasi. Yang tidak ada di sini memakai batas bawaan.
  Map<String, int> get watchLimits => {
    for (final e in (extra['watch_limits'] as Map? ?? const {}).entries)
      if (e.value case final num v when v >= 0 && v <= 100)
        '${e.key}': v.toInt(),
  };
  set watchLimits(Map<String, int> v) =>
      v.isEmpty ? extra.remove('watch_limits') : extra['watch_limits'] = {...v};

  /// Sewa sekali bayar untuk berapa bulan, 0 = ditebak dari catatan.
  int get rentMonths =>
      ((extra['rent_months'] as num?)?.toInt() ?? 0).clamp(0, 12);
  set rentMonths(int v) =>
      v <= 0 ? extra.remove('rent_months') : extra['rent_months'] = v;

  /// Peringatan belanja yang sudah ditutup di Beranda.
  List<String> get watchClosed => [
    ...?(extra['watch_closed'] as List?)?.whereType<String>(),
  ];
  set watchClosed(List<String> v) => extra['watch_closed'] = v;

  /// Pengingat yang ditunda: kunci pengingat -> tanggal tampil lagi.
  Map<String, DateTime> get snoozed => {
    for (final e in ((extra['snoozed'] as Map?) ?? const {}).entries)
      '${e.key}': ?DateTime.tryParse('${e.value}'),
  };
  set snoozed(Map<String, DateTime> v) => v.isEmpty
      ? extra.remove('snoozed')
      : extra['snoozed'] = {for (final e in v.entries) e.key: ymd(e.value)};

  /// Susunan investasi yang diinginkan: jenis aset ke persen, jumlahnya 100.
  /// Kosong = belum diatur.
  Map<String, int> get investMix => {
    for (final e in (extra['invest_mix'] as Map? ?? const {}).entries)
      if (e.value case final num v when v > 0) '${e.key}': v.toInt(),
  };
  set investMix(Map<String, int> v) =>
      v.isEmpty ? extra.remove('invest_mix') : extra['invest_mix'] = {...v};

  /// Bunga pembanding (persen per tahun, setelah pajak); 0 = belum diisi.
  double get investBench => (extra['invest_bench'] as num?)?.toDouble() ?? 0;
  set investBench(double v) =>
      v <= 0 ? extra.remove('invest_bench') : extra['invest_bench'] = v;

  /// Kurs di lembar mata uang asing langsung diambil dari internet.
  bool get autoRate => extra['auto_rate'] == true;
  set autoRate(bool v) => extra['auto_rate'] = v;

  /// Notifikasi batas lapor SPT Tahunan.
  bool get remindTax => extra['remind_tax'] as bool? ?? false;
  set remindTax(bool v) => extra['remind_tax'] = v;

  /// Pesanan kasir yang ditahan di perangkat ini.
  List<HeldOrder> get heldOrders => [
    for (final h in (extra['pos_held'] as List?) ?? const [])
      HeldOrder.fromJson(Map<String, dynamic>.from(h as Map)),
  ];
  set heldOrders(List<HeldOrder> v) => v.isEmpty
      ? extra.remove('pos_held')
      : extra['pos_held'] = [for (final h in v) h.toJson()];

  /// Akun pembayaran yang terakhir dipakai di kasir.
  String? get posAccount => extra['pos_account'] as String?;
  set posAccount(String? v) =>
      v == null ? extra.remove('pos_account') : extra['pos_account'] = v;

  /// Modal awal laci kasir per buku usaha.
  int posFloat(String bookId) =>
      ((extra['pos_float'] as Map?)?[bookId] as num?)?.toInt() ?? 0;
  void setPosFloat(String bookId, int v) =>
      extra['pos_float'] = {...?(extra['pos_float'] as Map?), bookId: v};

  /// Efek suara kecil (koin saat menyimpan, sorak saat target tercapai).
  bool get sounds => extra['sounds'] as bool? ?? true;
  set sounds(bool v) => extra['sounds'] = v;
  bool get onboarded => extra['onboarded'] as bool? ?? false;
  set onboarded(bool v) => extra['onboarded'] = v;

  /// Kunci otomatis setelah ditinggal sekian detik (0 = segera,
  /// -1 = hanya saat aplikasi dibuka). Bawaan 1 menit.
  int get lockAfter => (extra['lockAfter'] as num?)?.toInt() ?? 60;
  set lockAfter(int v) => extra['lockAfter'] = v;

  /// Minta PIN/biometrik lagi sebelum ekspor, hapus semua data, dsb.
  bool get confirmSensitive => extra['confirmSensitive'] as bool? ?? true;
  set confirmSensitive(bool v) => extra['confirmSensitive'] = v;

  /// Peringatkan bila catatan tampak berisi PIN atau kata sandi.
  bool get secretWarn => extra['secretWarn'] as bool? ?? true;
  set secretWarn(bool v) => extra['secretWarn'] = v;

  Json toJson() => {
    ...extra,
    'theme': theme,
    'currencySymbol': currencySymbol,
    'showSymbol': showSymbol,
    'thousandsSeparator': thousandsSeparator,
    'monthStart': monthStart,
    'weekStart': weekStart,
    'pin': pin,
    'hideAmounts': hideAmounts,
    'haptics': haptics,
    'selectedBookId': selectedBookId,
    'biometric': biometric,
    'remindDaily': remindDaily,
    'remindHour': remindHour,
    'remindBills': remindBills,
    'autoBackup': autoBackup,
    'lastBackup': lastBackup,
    'goldPrice': goldPrice,
  };
  static Settings fromJson(Json? j) {
    final s = Settings();
    if (j == null) return s;
    s.extra = Map<String, dynamic>.from(j);
    s.theme = j['theme'] ?? s.theme;
    s.currencySymbol = j['currencySymbol'] ?? s.currencySymbol;
    s.showSymbol = j['showSymbol'] ?? s.showSymbol;
    s.thousandsSeparator = j['thousandsSeparator'] ?? s.thousandsSeparator;
    s.monthStart = j['monthStart'] ?? s.monthStart;
    s.weekStart = j['weekStart'] ?? s.weekStart;
    s.pin = j['pin'] ?? '';
    s.hideAmounts = j['hideAmounts'] ?? false;
    s.haptics = j['haptics'] ?? true;
    s.selectedBookId = j['selectedBookId'];
    s.biometric = j['biometric'] ?? false;
    s.remindDaily = j['remindDaily'] ?? false;
    s.remindHour = j['remindHour'] ?? 20;
    s.remindBills = j['remindBills'] ?? true;
    s.autoBackup = j['autoBackup'] ?? true;
    s.lastBackup = j['lastBackup'];
    s.goldPrice = j['goldPrice'] ?? 0;
    return s;
  }
}
