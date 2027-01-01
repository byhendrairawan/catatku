/// Membaca notifikasi bank dan dompet digital menjadi calon catatan. Hanya
/// aplikasi yang dipercaya sendiri yang langsung dicatat; selain itu menunggu
/// disetujui satu per satu.
library;

import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import 'auto_rule.dart';
import 'csv_text.dart' show wholeRupiah;
import 'habits.dart';

/// Aplikasi yang notifikasinya dibaca. Harus sama dengan `APPS` di
/// BankListener.kt.
const bankApps = <String, String>{
  'com.bca': 'BCA mobile',
  'com.bca.mybca.omni.android': 'myBCA',
  'com.bcadigital.blu': 'blu',
  'id.co.bri.brimo': 'BRImo',
  'id.bmri.livin': 'Livin',
  'id.bni.wondr': 'wondr',
  'co.id.bankbsi.superapp': 'BYOND',
  'com.bsm.activity2': 'BSI Mobile',
  'id.co.btn.mobilebanking.android': 'bale',
  'id.co.cimbniaga.mobile.android': 'OCTO',
  'net.myinfosys.PermataMobileX': 'Permata ME',
  'com.ocbcnisp.onemobileapp': 'OCBC',
  'com.maybank2u.life': 'MAE',
  'com.jago.digitalBanking': 'Jago',
  'id.co.bankbkemobile.digitalbank': 'SeaBank',
  'com.btpn.dc': 'Jenius',
  'com.bnc.finance': 'neobank',
  'com.alloapp.yump': 'Allo Bank',
  'id.aladinbank.mobile': 'Aladin',
  'com.krom.android': 'Krom',
  'com.gojek.gopay': 'GoPay',
  'com.gojek.app': 'GoPay',
  'ovo.id': 'OVO',
  'id.dana': 'DANA',
  'com.shopeepay.id': 'ShopeePay',
  'id.flip': 'Flip',
  'com.dwidasa.bpdbali.mb.android': 'BPD Bali Mobile',
  'com.dwidasa.bjtm.mb.android': 'JConnect',
  'id.co.bankfama.android': 'superbank',
  'com.telkom.mwallet': 'LinkAja',
  'com.ada.astrapay': 'AstraPay',
};

/// Nama lain banknya, untuk mencocokkan nama dompet.
const _bankNames = <String, List<String>>{
  'com.bca': ['bca'],
  'com.bca.mybca.omni.android': ['bca'],
  'id.co.bri.brimo': ['bri'],
  'id.bmri.livin': ['mandiri'],
  'id.bni.wondr': ['bni'],
  'co.id.bankbsi.superapp': ['bsi'],
  'com.bsm.activity2': ['bsi'],
  'id.co.btn.mobilebanking.android': ['btn'],
  'id.co.cimbniaga.mobile.android': ['cimb'],
  'net.myinfosys.PermataMobileX': ['permata'],
  'com.maybank2u.life': ['maybank'],
  'com.alloapp.yump': ['allo'],
  'com.dwidasa.bpdbali.mb.android': ['bpd bali', 'bank bpd bali'],
  'com.dwidasa.bjtm.mb.android': ['bank jatim', 'jatim'],
};

/// Calon catatan dari satu notifikasi, menunggu disetujui.
class BankNotice {
  BankNotice({
    required this.id,
    required this.app,
    required this.kind,
    required this.amount,
    required this.at,
    this.memo = '',
    this.text = '',
  });
  final String id, app, memo, text;
  final TxKind kind;
  final int amount;
  final DateTime at;

  String get appName => bankApps[app] ?? app;

  Json toJson() => {
    'id': id,
    'app': app,
    'kind': kind.name,
    'amount': amount,
    'at': at.toIso8601String(),
    'memo': memo,
    'text': text,
  };

  static BankNotice? fromJson(Object? j) {
    if (j is! Map) return null;
    final at = DateTime.tryParse('${j['at']}');
    final kind = TxKind.values.asNameMap()['${j['kind']}'];
    final amount = j['amount'];
    if (at == null || kind == null || amount is! int) return null;
    return BankNotice(
      id: '${j['id']}',
      app: '${j['app']}',
      kind: kind,
      amount: amount,
      at: at,
      memo: '${j['memo'] ?? ''}',
      text: '${j['text'] ?? ''}',
    );
  }
}

final _money = RegExp(
  // Kelompok 1 angkanya, 2 satuannya: "Rp50rb" = 50.000, "Rp1,5jt" = 1,5 juta.
  r'\b(?:rp|idr)\.?\s*(\d[\d.,]*\d|\d)(?![\d.,])(?:\s*(rb|ribu|jt|juta|k)\b)?',
  caseSensitive: false,
);

/// Nominal yang bukan nilai transaksinya.
final _notAmount = RegExp(
  // Kata utuh: "COFFEE" bukan "fee". "Top up saldo" dan "isi saldo" justru
  // nilai transaksinya.
  r'(?:(?<!top ?up |topup |isi )\bsaldo|\b(?:biaya|admin|fee|limit|sisa|poin|'
  r'cashback))\b[^.\n]{0,20}$',
  caseSensitive: false,
);

int? _amount(String raw, [String? unit]) {
  final mult = switch (unit?.toLowerCase()) {
    'rb' || 'ribu' || 'k' => 1000,
    'jt' || 'juta' => 1000000,
    _ => 1,
  };
  final int? n;
  if (mult > 1) {
    // "1,5jt" dan "2.5rb": koma atau titik dengan 1–2 angka di belakangnya
    // adalah pecahan; selain itu pemisah ribuan ("1.500rb").
    final frac = RegExp(r'^(\d+)[.,](\d{1,2})$').firstMatch(raw);
    final v = frac != null
        ? double.tryParse('${frac[1]}.${frac[2]}')
        : double.tryParse(raw.replaceAll(RegExp('[.,]'), ''));
    n = v == null ? null : (v * mult).round();
  } else {
    // Dua angka di belakang tanda terakhir adalah sen: 50.000,50 atau
    // 50,000.50. Sen dibulatkan, sama dengan catat cepat.
    n = raw.contains(RegExp(r'[.,]\d{2}$'))
        ? wholeRupiah(raw)
        : int.tryParse(raw.replaceAll(RegExp('[.,]'), ''));
  }
  return n == null || n <= 0 || n > 1000000000000 ? null : n;
}

RegExp _words(String s) => RegExp('\\b(?:$s)\\b', caseSensitive: false);

final _topUp = _words(r'top ?up|topup|isi saldo');
final _outFirst = _words(
  r'pembayaran(?:mu|anda| anda| kamu)? (?:ke|di|untuk|kepada)|'
  r'transfer (?:ke|kepada)|bayar ke',
);
final _in = _words(
  r'masuk|diterima|menerima|terima dari|dapat transfer|refund|'
  r'pengembalian dana|received|credited|dana masuk|uang masuk|dikembalikan',
);
final _out = _words(
  r'pembayaran|bayar|membayar|dibayar|transaksi|transfer|pembelian|belanja|'
  r'debit|didebet|debet|tarik tunai|penarikan|keluar|dikirim|mengirim|kirim|'
  r'qris|payment|paid|purchase|sent|debited',
);
final _promo = _words(
  r'promo|diskon|voucher|hingga|s\.?/?d|menang|hadiah|gratis|undian|'
  r'pinjaman|paylater|yuk|ayo|buruan|spesial|mulai dari|minimal|min',
);
final _done = _words(r'berhasil|sukses|successful|success|telah|sudah');
final _failed = _words(
  r'gagal|ditolak|dibatalkan|tidak berhasil|failed|declined|menunggu|segera(?! (?:hubungi|lapor|cek|ganti|blokir))|'
  r'jatuh tempo|tagihan (?:kamu|anda|mu)',
);

final _party = RegExp(
  r'\b(?:kepada|ke|di|dari|to|at|from)\s+([^\n.,;:()]{2,60})',
  caseSensitive: false,
);
final _partyEnd = RegExp(
  r'\s+(?:pada|tanggal|tgl|sebesar|senilai|sejumlah|berhasil|sukses|telah|'
  r'sudah|dengan|via|melalui|menggunakan|pakai|rp|idr|on|using|for|untuk|'
  r'diterima|masuk|ke|dari|no|nomor)\b.*$',
  caseSensitive: false,
);
final _generic = RegExp(
  r'^(?:rekening|rek|akun|saldo|kartu|dompet|nomor|no|bank)\b',
  caseSensitive: false,
);

String _memo(String text) {
  for (final m in _party.allMatches(text)) {
    final s = m[1]!
        .replaceFirst(_partyEnd, '')
        // Nomor rekening, kartu, dan HP tidak ikut disimpan.
        .replaceAll(RegExp(r'[\d*xX•-]{4,}'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (s.length < 2 ||
        _generic.hasMatch(s) ||
        !s.contains(RegExp('[A-Za-z]'))) {
      continue;
    }
    return clipText(s, 60);
  }
  return '';
}

/// Null bila notifikasinya bukan transaksi yang sudah terjadi (promo, tagihan,
/// pembayaran gagal) atau arah uangnya tidak jelas.
({TxKind kind, int amount, String memo})? parseBankText(String text) {
  if (_failed.hasMatch(text)) return null;
  if (_promo.hasMatch(text) && !_done.hasMatch(text)) return null;
  int? amount;
  for (final m in _money.allMatches(text)) {
    if (_notAmount.hasMatch(text.substring(0, m.start))) continue;
    amount = _amount(m[1]!, m[2]);
    if (amount != null) break;
  }
  if (amount == null) return null;
  final TxKind kind;
  if (_topUp.hasMatch(text)) {
    kind = TxKind.transfer;
  } else if (_outFirst.hasMatch(text)) {
    kind = TxKind.expense;
  } else if (_in.hasMatch(text)) {
    kind = TxKind.income;
  } else if (_out.hasMatch(text)) {
    kind = TxKind.expense;
  } else {
    return null;
  }
  return (kind: kind, amount: amount, memo: _memo(text));
}

extension BankInbox on Settings {
  /// Baca notifikasi bank di perangkat ini. Mati sampai dinyalakan sendiri.
  bool get bankOn => extra['bank_on'] == true;
  set bankOn(bool v) => v ? extra['bank_on'] = true : extra.remove('bank_on');

  /// Calon catatan yang menunggu disetujui, terbaru di atas.
  List<BankNotice> get bankInbox => [
    for (final j in (extra['bank_inbox'] as List?) ?? const [])
      ?BankNotice.fromJson(j),
  ];
  set bankInbox(List<BankNotice> v) => v.isEmpty
      ? extra.remove('bank_inbox')
      : extra['bank_inbox'] = [for (final x in v.take(100)) x.toJson()];

  /// Aplikasi yang transaksinya langsung dicatat.
  Set<String> get bankTrusted => {
    for (final x in (extra['bank_auto'] as List?) ?? const [])
      if (x is String) x,
  };
  set bankTrusted(Set<String> v) =>
      v.isEmpty ? extra.remove('bank_auto') : extra['bank_auto'] = v.toList();

  /// Yang baru dicatat otomatis: id catatannya dan notifikasi asalnya, terbaru
  /// di atas.
  List<({String txn, BankNotice notice})> get bankDone => [
    for (final j in (extra['bank_done'] as List?) ?? const [])
      if (j is Map)
        if (BankNotice.fromJson(j['notice']) case final n?)
          (txn: '${j['txn']}', notice: n),
  ];
  set bankDone(List<({String txn, BankNotice notice})> v) => v.isEmpty
      ? extra.remove('bank_done')
      : extra['bank_done'] = [
          for (final x in v.take(20))
            {'txn': x.txn, 'notice': x.notice.toJson()},
        ];
}

/// Id semua aplikasi yang bernama sama: GoPay punya dua.
Set<String> sameApp(String app) => {
  app,
  for (final e in bankApps.entries)
    if (e.value == bankApps[app]) e.key,
};

/// Dompet untuk aplikasi [app]: yang terakhir dipakai untuk aplikasi itu, lalu
/// yang namanya memuat nama banknya. Null bila belum diketahui.
String? walletOfApp(Repository r, String app) {
  final known = r.settings.extra['bank_wallet'];
  final id = known is Map ? known[app] : null;
  if (r.accounts.any((a) => a.id == id)) return id as String;
  final names = [
    ...?_bankNames[app],
    if (bankApps[app] case final n?) n.toLowerCase(),
  ];
  for (final n in names) {
    final re = RegExp('\\b${RegExp.escape(n)}\\b', caseSensitive: false);
    // "Flazz BCA" bukan rekening BCA: kartu e-money tidak punya aplikasi
    // yang mengirim notifikasi.
    final hit = r.accounts.where(
      (a) => a.kind != 'emoney' && re.hasMatch(a.name),
    );
    if (hit.length == 1) return hit.first.id;
  }
  return null;
}

void rememberWallet(Settings s, String app, String accountId) =>
    s.extra['bank_wallet'] = {
      ...?(s.extra['bank_wallet'] as Map?)?.cast<String, Object?>(),
      app: accountId,
    };

/// Catatan yang diusulkan untuk [n].
Txn draftOf(Repository r, BankNotice n, String id) {
  final wallet = walletOfApp(r, n.app);
  final transfer = n.kind == TxKind.transfer;
  final category = transfer ? null : guessCategory(r, n.kind, n.memo);
  return Txn(
    id: id,
    bookId: r.defaultBookId,
    kind: n.kind,
    amount: n.amount,
    categoryId: category,
    // Isi saldo masuk ke dompet aplikasinya; asalnya belum tentu diketahui.
    accountId: transfer ? null : wallet,
    toAccountId: transfer ? wallet : null,
    occurredAt: n.at,
    memo: transfer
        ? ''
        : ruleMemo(r, n.kind, n.memo.isEmpty ? n.appName : n.memo),
  );
}

/// Catatan yang sudah ada dan mungkin transaksi yang sama: jumlah dan arahnya
/// sama, dicatat dalam rentang satu hari.
Txn? alreadyNoted(Repository r, BankNotice n) => r
    .allBetween(
      n.at.subtract(const Duration(days: 1)),
      n.at.add(const Duration(days: 1)),
    )
    .where(
      (t) =>
          t.amount == n.amount &&
          (t.kind == n.kind || t.kind == TxKind.transfer),
    )
    .firstOrNull;

/// Nominal berbeda yang disebut di [text], tanpa saldo dan biaya admin.
int _amounts(String text) => {
  for (final m in _money.allMatches(text))
    if (!_notAmount.hasMatch(text.substring(0, m.start))) ?_amount(m[1]!, m[2]),
}.length;

/// Catatan untuk [n] bila cukup jelas untuk langsung dicatat, null bila harus
/// ditanyakan. [waiting] adalah notifikasi lain yang belum dicatat.
Txn? autoTxn(Repository r, BankNotice n, List<BankNotice> waiting) {
  if (!r.settings.bankTrusted.contains(n.app)) return null;
  // Isi saldo: dompet asalnya belum tentu diketahui.
  if (n.kind == TxKind.transfer || _amounts(n.text) != 1) return null;
  final t = draftOf(r, n, newId());
  if (t.accountId == null || t.categoryId == null) return null;
  if (alreadyNoted(r, n) != null) return null;
  bool near(DateTime at) => at.difference(n.at).abs() < const Duration(days: 1);
  // Jumlah sama dengan arah berlawanan: mungkin pindah uang antar dompet
  // sendiri, bukan belanja.
  if (r.allTxns.any(
        (t) => t.amount == n.amount && t.kind != n.kind && near(t.occurredAt),
      ) ||
      waiting.any((w) => w.amount == n.amount && near(w.at))) {
    return null;
  }
  return t;
}
