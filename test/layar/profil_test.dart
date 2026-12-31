// Versi 1.52: profil pengguna (nama, tanggal lahir, jenis kelamin).
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:catatku/data/models.dart';
import 'package:catatku/data/repository.dart';
import 'package:catatku/domain/person.dart';
import 'package:catatku/main.dart';
import 'package:catatku/data/vault.dart';
import 'package:catatku/platform/backup.dart';
import 'package:catatku/platform/profile_photo.dart';
import 'package:catatku/platform/sync_core.dart';
import 'package:catatku/ui/shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sembast/sembast_memory.dart';

import '../fixtures/surfaces.dart';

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

  test('foto rusak atau terlalu besar dilewati, isian lain tetap', () {
    for (final bad in <Object>['%%%', 5, 'A' * 60000]) {
      final p = UserProfile.fromJson({..._siti().toJson(), 'photo': bad});
      expect(p.photo, isNull);
      expect(p.name, 'Siti Aini');
    }
  });

  testWidgets('foto dikecilkan, dipotong persegi, dan muat satu baris sinkron', (
    t,
  ) async {
    await t.runAsync(() async {
      // Bintik acak: gambar yang paling sulit dikompres.
      final rnd = Random(1);
      final noise = img.Image(width: 600, height: 900);
      for (final p in noise) {
        p.setRgb(rnd.nextInt(256), rnd.nextInt(256), rnd.nextInt(256));
      }
      final jpg = await shrinkPhoto(img.encodePng(noise));
      expect(jpg.length, lessThanOrEqualTo(UserProfile.maxPhoto));
      final back = img.decodeJpg(jpg)!;
      expect((back.width, back.height), (photoSide, photoSide));

      // Foto HP menyimpan arah putarnya sebagai keterangan: harus ikut diputar,
      // bukan gepeng. Aslinya mendatar, kiri merah; setelah diputar merah di atas.
      final turned = img.Image(width: 900, height: 600);
      for (final p in turned) {
        p.setRgb(p.x < 450 ? 255 : 0, 0, p.x < 450 ? 0 : 255);
      }
      turned.exif.imageIfd.orientation = 6;
      final up = img.decodeJpg(await shrinkPhoto(img.encodeJpg(turned)))!;
      expect(up.getPixel(20, 10).r, greaterThan(200));
      expect(up.getPixel(235, 10).r, greaterThan(200));
      expect(up.getPixel(20, 245).b, greaterThan(200));
      // Potongan mulai 35% dari sisa tinggi, jadi batas warna di titik 147.
      expect(up.getPixel(128, 140).r, greaterThan(200));
      expect(up.getPixel(128, 155).b, greaterThan(200));

      final row = (_siti()..photo = Uint8List(UserProfile.maxPhoto)).toJson();
      final v = await Vault.derive('sandi', Vault.newSalt(), rounds: 1);
      final blob = await v.encrypt(jsonEncode(row));
      expect(blob.length, lessThan(SyncCore.maxBlob));
      expect(UserProfile.fromJson(row).photo, hasLength(UserProfile.maxPhoto));

      await expectLater(shrinkPhoto(Uint8List(10)), throwsA(anything));
    });
  });

  testWidgets('foto dipilih, disimpan, lalu dihapus dari lembar profil', (
    t,
  ) async {
    final dir = Directory.systemTemp.createTempSync('catatku-foto');
    addTearDown(() => dir.deleteSync(recursive: true));
    final f = File('${dir.path}/a.png')
      ..writeAsBytesSync(img.encodePng(img.Image(width: 40, height: 60)));
    const channel = MethodChannel('plugins.flutter.io/image_picker');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => f.path,
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    final r = (await t.runAsync(_open))!;
    await t.pumpWidget(CatatkuApp(repo: r));
    Future<void> until(bool Function() ok) async {
      for (var i = 0; i < 100 && !ok(); i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(ok(), isTrue);
    }

    Future<void> open() async {
      surfaces['profil']!(t.element(find.byType(Scaffold).first), r).ignore();
      await until(() => find.text('Simpan').evaluate().isNotEmpty);
      await t.pump(const Duration(milliseconds: 500));
    }

    await open();
    await t.runAsync(() => t.tap(find.text('Tambah foto')));
    await until(() => find.text('Ubah foto').evaluate().isNotEmpty);
    // Kepala lembar profil tinggi: tombolnya digulir ke layar dulu.
    await t.ensureVisible(find.text('Simpan'));
    await t.tap(find.text('Simpan'));
    await until(() => r.profile?.photo != null);
    await until(() => find.text('Simpan').evaluate().isEmpty);

    await open();
    await t.tap(find.text('Ubah foto'));
    await until(() => find.text('Hapus foto').evaluate().isNotEmpty);
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text('Hapus foto'));
    await until(() => find.text('Tambah foto').evaluate().isNotEmpty);
    await t.pump(const Duration(milliseconds: 500));
    // Kepala lembar profil tinggi: tombolnya digulir ke layar dulu.
    await t.ensureVisible(find.text('Simpan'));
    await t.tap(find.text('Simpan'));
    await until(() => r.profile!.photo == null);
    await until(() => find.text('Simpan').evaluate().isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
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
