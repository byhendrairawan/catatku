/// Mengubah galat teknis menjadi pesan yang bisa dipahami pengguna, dengan
/// langkah yang bisa dicoba. Teks aslinya tetap dicatat di log.
String friendlyError(Object e) {
  final m = '$e';
  final l = m.toLowerCase();
  bool has(String s) => l.contains(s.toLowerCase());

  // ---- foto
  if (has('camera_access_denied')) {
    return 'Izin kamera ditolak. Nyalakan di pengaturan HP, atau pilih fotonya '
        'dari galeri.';
  }
  if (has('Invalid image data') || has('Failed to decode image')) {
    return 'Berkas itu bukan gambar yang didukung. Pakai JPG, PNG, atau WebP.';
  }

  // ---- akun sinkron (Supabase Auth)
  if (has('Invalid login credentials')) {
    return 'Email atau kata sandi akun salah.';
  }
  if (has('Email not confirmed')) {
    return 'Email belum dikonfirmasi. Buka tautan di email dulu.';
  }
  if (has('already registered')) {
    return 'Email ini sudah terdaftar. Silakan masuk.';
  }
  if (has('email rate limit')) {
    return 'Terlalu banyak email terkirim. Coba lagi sekitar satu jam lagi.';
  }
  if (has('code verifier') || m.contains('PKCE')) {
    return 'Tautan harus dibuka di perangkat yang sama dengan tempat meminta '
        'atur ulang. Kirim ulang email dari perangkat ini.';
  }
  if (has('invalid flow state') || has('link is invalid or has expired')) {
    return 'Tautan sudah kedaluwarsa atau sudah dipakai. Kirim ulang email.';
  }
  if (has('should be different')) {
    return 'Kata sandi baru harus berbeda dari yang lama.';
  }
  if (has('JWT expired') || has('refresh token') || has('session expired')) {
    return 'Sesi masuk sudah berakhir. Keluar lalu masuk lagi di '
        'Pengaturan › Sinkronisasi.';
  }

  // ---- koneksi
  if (has('SocketException') ||
      has('Failed host lookup') ||
      has('Network is unreachable') ||
      has('Connection refused') ||
      has('Connection reset') ||
      has('Connection closed') ||
      has('ClientException') ||
      has('XMLHttpRequest error') ||
      has('Failed to fetch')) {
    return 'Tidak ada koneksi internet atau server tidak terjangkau. '
        'Periksa Wi-Fi/data seluler lalu coba lagi.';
  }
  if (has('TimeoutException') || has('timed out')) {
    return 'Server terlalu lama menjawab. Coba lagi sebentar lagi.';
  }
  if (has('HandshakeException') || has('CERTIFICATE_VERIFY_FAILED')) {
    return 'Sambungan aman gagal. Periksa tanggal dan jam di perangkat, '
        'atau coba jaringan lain.';
  }

  // ---- jawaban server
  final code = RegExp(
    r'(?:status(?:\s*code)?|code|HTTP)[:=\s]*([1-5]\d\d)',
    caseSensitive: false,
  ).firstMatch(m)?[1];
  final status = int.tryParse(code ?? '');
  // Kuota per akun di server sinkron (lihat vault_quota di sync.sql).
  if (has('Kuota sinkron penuh')) {
    return 'Ruang sinkron akun ini sudah penuh. Data di perangkat aman, tetapi '
        'perubahan baru tidak terkirim.';
  }
  if (status == 429 || has('rate limit') || has('quota')) {
    return 'Batas pemakaian layanan tercapai. Tunggu beberapa menit lalu '
        'coba lagi.';
  }
  if (status == 401 || status == 403) {
    return 'Akses ditolak server. Coba keluar lalu sambungkan lagi.';
  }
  if (status != null && status >= 500) {
    return 'Server sedang bermasalah ($status). Data di perangkat aman; '
        'coba lagi nanti.';
  }

  // ---- berkas
  if (e is FormatException || has('FormatException')) {
    return 'Isi berkas tidak dikenali. Pastikan memilih berkas cadangan '
        'Celengin yang benar.';
  }
  if (has('No space left') || has('ENOSPC')) {
    return 'Penyimpanan perangkat penuh. Kosongkan sedikit ruang lalu coba '
        'lagi.';
  }
  if (has('Permission denied') || has('permission')) {
    return 'Aplikasi tidak punya izin. Izinkan akses di pengaturan perangkat '
        'lalu coba lagi.';
  }

  // Tidak dikenali: tampilkan ringkas, tanpa nama kelas teknis.
  var s = m
      .replaceFirst(RegExp(r'^Bad state:\s*'), '')
      .replaceFirst(
        RegExp(r'^[A-Za-z]*(Exception|Error|Failure)(\(.*?\))?:?\s*'),
        '',
      )
      .split('\n')
      .first
      .trim();
  if (s.length > 140) s = '${s.substring(0, 140)}…';
  return s.isEmpty ? 'Terjadi kesalahan. Coba lagi.' : s;
}
