// Versi 1.52: profil pengguna (nama, tanggal lahir, jenis kelamin).
import 'dart:convert';

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/person.dart';
import 'package:catatku/main.dart';
import 'package:catatku/platform/backup.dart';
import 'package:catatku/ui/shell.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

import 'fixtures/surfaces.dart';

Future<Repository> _open([DatabaseFactory? f]) async {
  final r = await Repository.open(
    () => (f ?? newDatabaseFactoryMemory()).openDatabase('p.db'),
  );
  r.settings.onboarded = true;
  return r;
}

UserProfile _siti({DateTime? at}) => UserProfile(
  name: 'Siti Aini',
  birth: DateTime(1999, 3, 5),
  gender: Gender.female,
  updatedAt: at,
);

(String, Json) _row(Entity e) =>
    (tableOf(e), jsonDecode(jsonEncode(e.toJson())) as Json);

void main() {
  setUpAll(() async {
    await initializeDateFormatting('id_ID');
    await loadAppFonts();
  });

  test('umur dihitung per ulang tahun', () {
    final b = DateTime(1999, 3, 5);
    expect(ageOn(b, DateTime(2026, 3, 4)), 26);
    expect(ageOn(b, DateTime(2026, 3, 5)), 27);
    expect(ageOn(DateTime(2004, 2, 29), DateTime(2026, 2, 28)), 21);
    expect(ageOn(DateTime(2004, 2, 29), DateTime(2026, 3, 1)), 22);
    expect(ageOn(DateTime(2027), DateTime(2026)), isNull);
    expect(ageLabel(0), 'Belum setahun');
  });

  test('inisial', () {
    expect(initialsOf('  '), '');
    expect(initialsOf('hendra'), 'H');
    expect(initialsOf(' Siti  Nur Aini '), 'SA');
  });

  test('bertahan dibuka ulang dan bisa dikosongkan', () async {
    final f = newDatabaseFactoryMemory();
    var r = await _open(f);
    expect(r.profile, isNull);
    await r.upsert(_siti());
    r = await _open(f);
    expect(r.profile!.fields(), _siti().fields());
    await r.upsert(
      r.profile!
        ..name = ''
        ..birth = null
        ..gender = null,
    );
    expect((await _open(f)).profile!.isBlank, isTrue);
  });

  test('ikut cadangan, dan terhapus oleh hapus semua data', () async {
    final a = await _open(), b = await _open();
    await a.upsert(_siti());
    await restoreData(b, BackupData(exportJson(a)));
    expect(b.profile!.fields(), _siti().fields());
    await b.wipeLocal();
    expect(b.profile, isNull);
  });

  test('cadangan tanpa profil tidak menghapus profil di sini', () async {
    final a = await _open(), b = await _open();
    await b.upsert(_siti());
    await restoreData(b, BackupData(exportJson(a)));
    expect(b.profile!.name, 'Siti Aini');
  });

  test('sinkron: dua perangkat jadi satu, yang terbaru menang', () async {
    final r = await _open();
    await r.upsert(_siti());
    await r.applyRemoteAll([
      _row(UserProfile(name: 'Lama', updatedAt: DateTime.utc(2020))),
    ]);
    expect(r.profile!.name, 'Siti Aini');
    await r.applyRemoteAll([
      _row(UserProfile(name: 'Baru', updatedAt: DateTime.utc(2100))),
    ]);
    expect(r.profile!.name, 'Baru');
    expect(r.all(tProfile).length, 1);
  });

  test('perangkat baru: profil akun menang, kalau tidak ada dikirim', () async {
    final r = await _open();
    await r.upsert(_siti());
    final book = _row(r.books.first);
    await r.replaceAll([book]);
    expect(r.profile!.name, 'Siti Aini');
    expect(r.profile!.dirty, isTrue);
    await r.replaceAll([
      book,
      _row(UserProfile(name: 'Akun', updatedAt: DateTime.utc(2020))),
    ]);
    expect(r.profile!.name, 'Akun');
  });

  testWidgets('diisi dari kartu di Pengaturan', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final r = (await t.runAsync(_open))!;
    Future<void> settle() async {
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await t.pumpWidget(CatatkuApp(repo: r));
    await settle();
    Shell.goTo(t.element(find.byType(Scaffold).first), 4);
    await settle();
    await t.tap(find.text('Isi nama dan tanggal lahirmu'));
    await settle();
    await t.enterText(find.widgetWithText(TextField, 'Nama'), ' Siti Aini ');
    await t.tap(find.text('Perempuan'));
    await settle();
    // Sinkron membawa tanggal lahir selagi lembar terbuka: tidak tertimpa.
    await t.runAsync(
      () => r.applyRemoteAll([
        _row(
          UserProfile(birth: DateTime(1999, 3, 5), updatedAt: DateTime.now()),
        ),
      ]),
    );
    await t.tap(find.text('Simpan'));
    await t.runAsync(() => Future<void>.delayed(Duration.zero));
    await settle();
    expect(r.profile!.fields(), _siti().fields());
    expect(find.text('Siti Aini'), findsOneWidget);
    expect(find.textContaining('tahun · Perempuan'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });
}
