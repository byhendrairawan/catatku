import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart' show bulanPanjang;
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/person.dart';
import '../../platform/attach.dart' show canUseCamera;
import '../../platform/profile_photo.dart';
import '../widgets/common.dart';
import 'form_parts.dart' show choose, panelBody, saveRow;

/// Profil pemilik catatan: foto, nama, tanggal lahir, dan jenis kelamin.
Future<void> openUserProfile(BuildContext c) =>
    showPanel(c, (_) => const UserProfileSheet());

/// "27 tahun · Perempuan"; kosong bila keduanya belum diisi.
String profileLine(UserProfile p, DateTime now) {
  final age = p.birth == null ? null : ageOn(p.birth!, now);
  return [if (age != null) ageLabel(age), ?p.gender?.label].join(' · ');
}

/// Lingkaran berisi foto, inisial, atau ikon orang bila nama belum diisi.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar(this.name, {super.key, this.photo, this.size = 52});
  final String name;
  final Uint8List? photo;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final text = initialsOf(name);
    final letters = Padding(
      padding: EdgeInsets.all(size * .2),
      child: FittedBox(
        child: text.isEmpty
            ? Glyph('user', color: c.brand)
            : Text(
                text,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: c.brand,
                ),
              ),
      ),
    );
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: c.brandSoft, shape: BoxShape.circle),
        child: photo == null
            ? letters
            : Image.memory(
                photo!,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => letters,
              ),
      ),
    );
  }
}

class UserProfileSheet extends StatefulWidget {
  const UserProfileSheet({super.key});
  @override
  State<UserProfileSheet> createState() => _UserProfileSheetState();
}

class _UserProfileSheetState extends State<UserProfileSheet> {
  late final UserProfile? _old = context.repo.profile;
  late final _name = _old?.name ?? '';
  late final _birth = _old?.birth;
  late final _gender = _old?.gender;
  late final _photo = _old?.photo;

  late final name = TextEditingController(text: _name);
  late DateTime? birth = _birth;
  late Gender? gender = _gender;
  late Uint8List? photo = _photo;
  bool photoError = false;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    var src = 'galeri';
    if (canUseCamera || photo != null) {
      final v = await choose(context, 'Foto profil', [
        if (canUseCamera) ('kamera', 'Ambil foto'),
        ('galeri', 'Pilih dari galeri'),
        if (photo != null) ('hapus', 'Hapus foto'),
      ], '');
      if (v == null || !mounted) return;
      src = v;
    }
    if (src == 'hapus') return setState(() => photo = null);
    try {
      final p = await pickProfilePhoto(camera: src == 'kamera');
      if (p == null || !mounted) return;
      setState(() {
        photo = p;
        photoError = false;
      });
    } catch (e) {
      debugPrint('Foto profil gagal: $e');
      if (mounted) setState(() => photoError = true);
    }
  }

  Future<void> _pickBirth() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final first = DateTime(1900);
    final b = birth;
    final p = await showDatePicker(
      context: context,
      helpText: 'Tanggal lahir',
      initialDate: b != null && !b.isBefore(first) && !b.isAfter(today)
          ? b
          : DateTime(2000),
      firstDate: first,
      lastDate: today,
      // Tahun dulu: menggeser bulan satu per satu ke tahun lahir terlalu lama.
      initialDatePickerMode: DatePickerMode.year,
    );
    if (p != null && mounted) setState(() => birth = p);
  }

  Future<void> _save() async {
    final r = context.repo;
    final nav = Navigator.of(context);
    // Sinkron bisa mengganti profil selagi lembar terbuka: hanya isian yang
    // diubah di sini yang ditulis.
    final p = r.profile ?? UserProfile();
    final n = name.text.trim();
    if (n != _name) p.name = n;
    if (birth != _birth) p.birth = birth;
    if (gender != _gender) p.gender = gender;
    if (photo != _photo) p.photo = photo;
    if (n != _name || birth != _birth || gender != _gender || photo != _photo) {
      await r.upsert(p);
    }
    if (mounted) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final b = birth;
    final age = b == null ? null : ageOn(b, DateTime.now());
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader('Profil saya', subtitle: 'Semua boleh dikosongkan'),
        panelBody([
          Center(
            child: ListenableBuilder(
              listenable: name,
              builder: (_, _) => GestureDetector(
                onTap: () => once(this, _pickPhoto),
                excludeFromSemantics: true,
                child: ProfileAvatar(name.text, photo: photo, size: 72),
              ),
            ),
          ),
          Center(
            child: TextButton(
              onPressed: () => once(this, _pickPhoto),
              child: Text(photo == null ? 'Tambah foto' : 'Ubah foto'),
            ),
          ),
          if (photoError)
            Text(
              'Foto tidak bisa dibuka. Coba foto lain, atau izinkan Celengin memakai kamera dan galeri.',
              textAlign: TextAlign.center,
              style: TextStyle(color: c.expense, fontSize: 13),
            ),
          const SizedBox(height: 8),
          TextField(
            controller: name,
            maxLength: 40,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            decoration: const InputDecoration(
              labelText: 'Nama',
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  child: InkWell(
                    borderRadius: context.look.small,
                    onTap: _pickBirth,
                    child: InputDecorator(
                      isEmpty: b == null,
                      decoration: const InputDecoration(
                        labelText: 'Tanggal lahir',
                        suffixIcon: Icon(PhR.calendarBlank),
                      ),
                      child: b == null
                          ? null
                          : Text(
                              '${b.day} ${bulanPanjang[b.month - 1]} ${b.year}',
                            ),
                    ),
                  ),
                ),
              ),
              if (b != null)
                IconButton(
                  tooltip: 'Kosongkan tanggal lahir',
                  onPressed: () => setState(() => birth = null),
                  icon: Icon(PhR.x, color: c.mute),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            age == null
                ? 'Umurmu dihitung otomatis dari tanggal ini'
                : 'Umur: ${ageLabel(age)}',
            style: TextStyle(color: c.mute, fontSize: 13),
          ),
          const SizedBox(height: 16),
          Text('Jenis kelamin', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final g in Gender.values)
                ChoiceChip(
                  label: Text(g.label),
                  showCheckmark: false,
                  selected: gender == g,
                  // Ketuk lagi untuk mengosongkan.
                  onSelected: (on) => setState(() => gender = on ? g : null),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Profil tersimpan di perangkat ini dan ikut cadangan. Bila sinkronisasi menyala, isinya dienkripsi dulu sebelum dikirim.',
            style: TextStyle(color: c.mute, fontSize: 13, height: 1.45),
          ),
          saveRow(context, onSave: _save),
        ]),
      ],
    );
  }
}
