import 'dart:convert';

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/data/seed.dart';
import 'package:catatku/data/vault.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Vault', () {
    test('enkripsi bolak-balik dan kata sandi salah ditolak', () async {
      final salt = Vault.newSalt();
      final v = await Vault.derive('rahasia-sekali', salt, rounds: 1000);
      final blob = await v.encrypt('{"amount":15000}');
      expect(blob.contains('15000'), isFalse);
      expect(await v.decrypt(blob), '{"amount":15000}');

      final check = await v.checkBlob();
      expect(await v.verify(check), isTrue);
      final wrong = await Vault.derive('salah-sandi', salt, rounds: 1000);
      expect(await wrong.verify(check), isFalse);

      final copy = Vault.fromKey(await v.exportKey());
      expect(await copy.decrypt(blob), '{"amount":15000}');
    });

    test('nonce acak: teks sama menghasilkan blob berbeda', () async {
      final v = await Vault.derive('abcdefgh', Vault.newSalt(), rounds: 1000);
      expect(await v.encrypt('x'), isNot(await v.encrypt('x')));
    });
  });

  group('Repository sinkron', () {
    late Repository r;
    setUp(() async {
      r = Repository(null);
      await seedDefaults(r);
    });

    test('perubahan lokal kotor lalu bersih setelah terkirim', () async {
      var hits = 0;
      r.onLocalChange = () => hits++;
      final acc = r.accounts.first;
      acc.name = 'Dompet harian';
      await r.upsert(acc);
      expect(hits, 1);
      expect(r.dirtyOf(tAccounts).any((e) => e.id == acc.id), isTrue);
      await r.markClean(tAccounts, {acc.id: acc.updatedAt});
      expect(r.dirtyOf(tAccounts).any((e) => e.id == acc.id), isFalse);
    });

    test('markClean diabaikan bila diubah lagi setelah dikirim', () async {
      final acc = r.accounts.first;
      await r.upsert(acc);
      final sent = acc.updatedAt;
      await Future<void>.delayed(const Duration(milliseconds: 2));
      await r.upsert(acc);
      await r.markClean(tAccounts, {acc.id: sent});
      expect(acc.dirty, isTrue);
    });

    test('applyRemote: yang paling baru menang', () async {
      final acc = r.accounts.first;
      final older = jsonDecode(jsonEncode(acc.toJson())) as Map<String, dynamic>
        ..['name'] = 'Lama'
        ..['updated_at'] = acc.updatedAt
            .subtract(const Duration(minutes: 1))
            .toIso8601String();
      expect(await r.applyRemote(tAccounts, older), isFalse);

      final newer = Map<String, dynamic>.from(older)
        ..['name'] = 'Baru'
        ..['dirty'] = true
        ..['updated_at'] = acc.updatedAt
            .add(const Duration(minutes: 1))
            .toIso8601String();
      expect(await r.applyRemote(tAccounts, newer), isTrue);
      final got = r.allOf(tAccounts).firstWhere((e) => e.id == acc.id);
      expect((got as Account).name, 'Baru');
      expect(got.dirty, isFalse);
    });

    test('isPristine dan clearAll', () async {
      expect(r.isPristine, isTrue);
      await r.upsert(
        Txn(
          id: newId(),
          kind: TxKind.expense,
          amount: 5000,
          accountId: r.accounts.first.id,
          occurredAt: DateTime(2026, 12, 6),
          bookId: r.defaultBookId,
        ),
      );
      expect(r.isPristine, isFalse);
      await r.clearAll();
      expect(r.allTxns, isEmpty);
      expect(r.accounts, isEmpty);
    });
  });
}
