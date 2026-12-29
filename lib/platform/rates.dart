import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../domain/calc.dart' show daysBetween;
import '../data/models.dart';
import '../data/repository.dart';
import '../domain/invest.dart';
import '../domain/rates.dart';

const ratesApi = 'https://api.frankfurter.dev/v2/rate';
const coinApi = 'https://indodax.com/api/ticker';

/// Mengambil kurs dan harga emas dunia dari Frankfurter (gratis, tanpa
/// kunci). Yang dikirim hanya kode mata uangnya. Jawabannya disimpan di
/// perangkat, jadi satu mata uang paling banyak ditanyakan sekali sehari.
class RateService {
  RateService({http.Client? client}) : _http = client ?? http.Client();
  final http.Client _http;

  /// Bisa diganti di tes.
  static RateService instance = RateService();

  static const _kept = 'rates';

  /// Rupiah untuk satu [code]. Tanpa internet dipakai yang terakhir diambil,
  /// paling lama seminggu. Null bila tidak ada.
  Future<RateQuote?> quote(Repository r, String code, {DateTime? now}) async {
    final today = now ?? DateTime.now();
    final kept = _read(r, code);
    if (kept != null && kept.$2 == ymd(today)) return kept.$1;
    try {
      final res = await _http
          .get(
            Uri.parse('$ratesApi/$code/IDR'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) {
        throw Exception('Frankfurter menjawab ${res.statusCode}');
      }
      final q = RateQuote.parse(code, jsonDecode(res.body));
      if (q == null) throw const FormatException('Jawaban kurs tidak dikenal');
      r.settings.extra[_kept] = {
        ...?(r.settings.extra[_kept] as Map?),
        code: {...q.toJson(), 'got': ymd(today)},
      };
      await r.saveSettings();
      return q;
    } catch (e) {
      debugPrint('Kurs $code gagal diambil: $e');
      final old = kept?.$1;
      return old != null && daysBetween(old.date, today) <= 7 ? old : null;
    }
  }

  static (RateQuote, String)? _read(Repository r, String code) {
    final all = r.settings.extra[_kept];
    final x = all is Map ? all[code] : null;
    final q = RateQuote.parse(code, x);
    return q == null ? null : (q, '${(x as Map)['got']}');
  }

  /// Harga satu koin [code] dalam rupiah dari Indodax (data umum, tanpa
  /// kunci). Yang dikirim hanya kode koinnya. Null bila tidak bisa diambil.
  Future<double?> coin(String code) async {
    final pair = coinPair(code);
    if (pair == null) return null;
    try {
      final res = await _http
          .get(
            Uri.parse('$coinApi/$pair'),
            headers: {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) {
        throw Exception('Indodax menjawab ${res.statusCode}');
      }
      return parseTicker(jsonDecode(res.body));
    } catch (e) {
      debugPrint('Harga $code gagal diambil: $e');
      return null;
    }
  }

  /// Semua harga yang diminta mengikuti pasar.
  Future<int> updateFollowed(Repository r, {DateTime? now}) async =>
      await updateGold(r, now: now) + await updateCoins(r, now: now);

  /// Seperti [updateGold] untuk kripto ([Investment.followCoin]).
  Future<int> updateCoins(Repository r, {DateTime? now}) async {
    final today = dayOf(now ?? DateTime.now());
    bool due(Investment i) =>
        i.followCoin &&
        i.kind == 'crypto' &&
        coinPair(i.code) != null &&
        investStat(i, today).held &&
        !i.prices.any((p) => dayOf(p.at) == today);
    final codes = {
      for (final i in r.investments)
        if (due(i)) i.code,
    };
    final got = <String, double>{};
    for (final c in codes) {
      if (await coin(c) case final p?) got[c] = p;
    }
    final out = <Investment>[];
    for (final i in r.investments.where(due)) {
      final p = got[i.code];
      if (p == null) continue;
      setPrice(i, today, p);
      thinPrices(i, today);
      out.add(i);
    }
    if (out.isNotEmpty) await r.upsertAll(out);
    return out.length;
  }

  /// Mengisi harga hari ini untuk emas yang diminta mengikuti harga dunia
  /// ([Investment.followGold]). Harga yang sudah diisi hari ini tidak ditimpa.
  Future<int> updateGold(Repository r, {DateTime? now}) async {
    final today = dayOf(now ?? DateTime.now());
    bool due(Investment i) =>
        i.followGold &&
        i.kind == 'gold' &&
        investStat(i, today).held &&
        !i.prices.any((p) => dayOf(p.at) == today);
    if (!r.investments.any(due)) return 0;
    final q = await quote(r, goldCode, now: now);
    // Kurs lama tidak ditulis sebagai harga hari ini; dicoba lagi nanti.
    if (q == null || _read(r, goldCode)?.$2 != ymd(today)) return 0;
    // Disusun setelah jawabannya tiba: datanya bisa berubah selama menunggu.
    final out = r.investments.where(due).toList();
    for (final i in out) {
      setPrice(i, today, q.perGram.roundToDouble());
      thinPrices(i, today);
    }
    if (out.isNotEmpty) await r.upsertAll(out);
    return out.length;
  }
}
