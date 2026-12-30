/// Mendeteksi catatan yang tampaknya berisi data rahasia: PIN, kata sandi,
/// kode OTP/CVV, atau nomor kartu. Hanya peringatan; catatan tetap bisa disimpan.
library;

final _pin = RegExp(
  r'\b(m-?pin|pin|otp|cvv|cvc|kode\s*(?:otp|rahasia|akses|verifikasi))\b'
  r'(?:\s*(?:atm|bank|kartu|hp|m-?banking|bca|bri|bni|mandiri|btn|bsi|cimb|permata|danamon|jago|seabank|blu|livin|brimo|dana|ovo|gopay|shopeepay|linkaja))?'
  r'\s*(?:[:=]|adalah|nya|ku)?\s*(\d[\d\s-]{1,9}\d)',
  caseSensitive: false,
);
final _pass = RegExp(
  r'\b(password|passwd|pwd|pass|sandi|kata\s*sandi|katasandi|passcode)\b\s*(?:[:=]|adalah|nya|ku)?\s*(\S{4,})',
  caseSensitive: false,
);
// "sandi email: xxx" / "password ig = xxx": label bebas asal ada tanda : atau =.
final _passLabeled = RegExp(
  r'\b(?:password|passwd|pwd|pass|sandi|kata\s*sandi|katasandi|passcode)\b(?:\s+[\w.@-]+){1,2}\s*[:=]\s*(\S{4,})',
  caseSensitive: false,
);
final _card = RegExp(r'(?<!\d)(?:\d[ -]?){12,18}\d(?!\d)');

/// Kata yang lazim sesudah "pass"/"sandi" tapi bukan kata sandi.
const _notSecret = {
  'baru',
  'lama',
  'wifi',
  'lupa',
  'ganti',
  'diganti',
  'reset',
  'salah',
  'aplikasi',
  'akun',
  'email',
  'bulanan',
  'tahunan',
  'masuk',
};

/// Jenis data rahasia yang ditemukan (mis. "PIN"), atau null bila aman.
String? secretKind(String text) {
  if (text.trim().isEmpty) return null;
  final p = _pin.firstMatch(text);
  if (p != null) {
    final w = p.group(1)!.toLowerCase();
    if (w.contains('otp') || w.contains('verifikasi')) return 'kode OTP';
    if (w == 'cvv' || w == 'cvc') return 'kode CVV';
    return 'PIN';
  }
  if (_passLabeled.hasMatch(text)) return 'kata sandi';
  for (final m in _pass.allMatches(text)) {
    final v = m.group(2)!.toLowerCase().replaceAll(RegExp(r'[.,;!?]+$'), '');
    if (v.length < 4 || _notSecret.contains(v)) continue;
    return 'kata sandi';
  }
  for (final m in _card.allMatches(text)) {
    final digits = m.group(0)!.replaceAll(RegExp(r'\D'), '');
    if (digits.length >= 13 && digits.length <= 19 && luhn(digits)) {
      return 'nomor kartu';
    }
  }
  return null;
}

/// Pemeriksaan Luhn untuk nomor kartu debit/kredit.
bool luhn(String digits) {
  var sum = 0;
  var alt = false;
  for (var i = digits.length - 1; i >= 0; i--) {
    var n = digits.codeUnitAt(i) - 48;
    if (alt) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    sum += n;
    alt = !alt;
  }
  return sum % 10 == 0;
}

String secretWarning(String kind) =>
    'Catatan ini sepertinya berisi $kind. Sebaiknya jangan simpan data rahasia di Celengin.';
