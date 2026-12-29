import 'dart:io';

import 'package:catatku/core/presets.dart';
import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/data/statement_ops.dart';
import 'package:catatku/domain/bank_notice.dart';
import 'package:catatku/domain/health.dart';
import 'package:catatku/domain/statement.dart';
import 'package:catatku/domain/tax_codes.dart';
import 'package:flutter_test/flutter_test.dart';

/// Dompet jenis e-money (kartu tempel seperti Flazz dan Brizzi).
void main() {
  Account acc(String id, String name, String kind) =>
      Account(id: id, name: name)..kind = kind;

  Future<Repository> repo(List<Account> accounts) async {
    final r = Repository(null);
    await seedDefaults(r);
    for (final a in r.accounts.toList()) {
      await r.remove(a);
    }
    await r.upsertAll(accounts);
    return r;
  }

  test('nama kartu tidak tertukar dengan banknya', () {
    const cases = {
      'Mandiri e-money': 'Mandiri e-money',
      'E-Money Mandiri': 'Mandiri e-money',
      'Flazz BCA': 'Flazz',
      'BCA Flazz mobil': 'Flazz',
      'Brizzi BRI': 'Brizzi',
      'BNI Tap Cash': 'TapCash',
      'Jakcard': 'JakCard',
      'KMT': 'Kartu Multi Trip',
      'Mandiri': 'Mandiri',
      'BCA': 'BCA',
    };
    cases.forEach((name, key) => expect(bankMarkOf(name)?.key, key));
    // Nama umum tidak dianggap milik satu bank.
    expect(bankMarkOf('E-money'), isNull);
  });

  test('semua pilihan e-money punya logo', () {
    final cards = accountPresets.where((p) => p.$2 == 'emoney');
    expect(cards, hasLength(6));
    for (final p in cards) {
      final asset = bankMarkOf(p.$1)?.asset;
      expect(asset != null && File(asset).existsSync(), isTrue, reason: p.$1);
    }
  });

  test('isi saldo kartu di mutasi bank jadi transfer', () async {
    final r = await repo([
      acc('bca', 'BCA', 'bank'),
      acc('flazz', 'Flazz BCA', 'emoney'),
      acc('gopay', 'GoPay', 'ewallet'),
    ]);
    StatementRow row(int amount, String memo) =>
        StatementRow(date: DateTime(2026, 12, 5), amount: amount, raw: memo);
    final plan = planImport(
      r,
      Statement(
        rows: [
          row(-100000, 'TOPUP FLAZZ 0145'),
          row(-50000, 'TOPUP GOPAY 0812'),
          row(-20000, 'KOPI'),
        ],
      ),
      'bca',
    );
    expect([for (final i in plan) i.otherId], ['flazz', 'gopay', null]);
  });

  test('notifikasi BCA tetap masuk ke rekening, bukan ke Flazz', () async {
    final r = await repo([
      acc('flazz', 'Flazz BCA', 'emoney'),
      acc('bca', 'BCA', 'bank'),
    ]);
    expect(walletOfApp(r, 'com.bca'), 'bca');
  });

  test('saldo kartu dihitung sebagai uang siap pakai', () async {
    final r = await repo([
      acc('flazz', 'Flazz', 'emoney')..initialBalance = 75000,
    ]);
    expect(financeHealth(r, DateTime(2026, 12, 28)).liquid, 75000);
    expect(taxCodeOf(r.account('flazz')!), '0105');
  });
}
