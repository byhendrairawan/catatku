import 'dart:convert';
import 'dart:typed_data';

import 'package:uuid/uuid.dart';

import 'entity.dart';

enum Gender {
  male('Laki-laki'),
  female('Perempuan');

  const Gender(this.label);
  final String label;
}

/// Profil pemilik catatan. Hanya ada satu per akun dan semua isiannya opsional.
/// Umur tidak disimpan, dihitung dari [birth] (lihat `ageOn`).
class UserProfile extends Entity {
  UserProfile({
    this.name = '',
    this.birth,
    this.gender,
    this.photo,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : super(id: theId);

  /// Id tetap, supaya profil yang diisi di dua perangkat menjadi satu.
  static const theId = '5d0f3a52-6a0e-4c0b-9c55-0a7c1b8e4f10';

  String name;
  DateTime? birth;
  Gender? gender;

  /// Foto kecil (JPEG). Disimpan di baris ini, bukan sebagai berkas, supaya ikut
  /// sinkron dan cadangan.
  Uint8List? photo;

  /// Batas ukuran [photo]: setelah dienkripsi satu baris harus di bawah 64 KB.
  static const maxPhoto = 30 * 1024;

  bool get isBlank =>
      name.isEmpty && birth == null && gender == null && photo == null;

  static const _k = ['name', 'birth', 'gender', 'photo'];
  @override
  Json fields() => {
    'name': name,
    'birth': birth == null ? null : ymd(birth!),
    'gender': gender?.name,
    'photo': photo == null ? null : base64Encode(photo!),
  };

  /// Foto yang rusak atau terlalu besar dilewati; isian lain tetap terbaca.
  static Uint8List? readPhoto(Object? v) {
    if (v is! String || v.isEmpty || v.length > maxPhoto * 4 ~/ 3 + 4) {
      return null;
    }
    try {
      return base64Decode(v);
    } on FormatException {
      return null;
    }
  }

  factory UserProfile.fromJson(Json j) => UserProfile(
    name: '${j['name'] ?? ''}',
    birth: j['birth'] == null ? null : parseYmd(j['birth']),
    gender: Gender.values.asNameMap()[j['gender']],
    photo: readPhoto(j['photo']),
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}

/// Isian SPT satu tahun pajak: status PTKP, angka dari bukti potong, dan
/// daftar periksa yang sudah selesai.
class TaxYear extends Entity {
  TaxYear({
    required this.year,
    this.ptkp = 'TK/0',
    Map<String, int>? figures,
    Set<String>? done,
    super.updatedAt,
    super.deleted,
    super.dirty,
    super.extra,
  }) : figures = figures ?? {},
       done = done ?? {},
       super(id: idOf(year));

  /// Id tetap per tahun, supaya isian dari dua perangkat menjadi satu.
  static String idOf(int year) =>
      const Uuid().v5(Namespace.url.value, 'catatku:spt:$year');

  final int year;

  /// TK/0 sampai K/I/3, keadaan pada 1 Januari tahun itu.
  String ptkp;

  /// Angka yang diisi sendiri, lihat TaxField di domain/tax_calc.dart. Yang
  /// tidak ada di sini memakai angka dari catatan.
  Map<String, int> figures;
  Set<String> done;

  static const _k = ['year', 'ptkp', 'figures', 'done'];
  @override
  Json fields() => {
    'year': year,
    'ptkp': ptkp,
    'figures': figures,
    'done': done.toList()..sort(),
  };
  factory TaxYear.fromJson(Json j) => TaxYear(
    year: (j['year'] as num?)?.toInt() ?? 0,
    ptkp: j['ptkp'] as String? ?? 'TK/0',
    figures: {
      for (final e in (j['figures'] as Map? ?? const {}).entries)
        if (e.value is num) '${e.key}': (e.value as num).toInt(),
    },
    done: {...(j['done'] as List? ?? const []).whereType<String>()},
    updatedAt: jsonTime(j['updated_at']),
    deleted: j['deleted'] ?? false,
    dirty: j['dirty'] ?? false,
    extra: jsonExtra(j, _k),
  );
}
