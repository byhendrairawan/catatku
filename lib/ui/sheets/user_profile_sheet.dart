import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart' show Money, bulan, bulanPanjang;
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/game.dart' show recordStreak, recordedDays;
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

/// Ringkasan catatan untuk profil, tanpa data contoh: jumlah catatan, hari
/// mencatat, rangkaian hari beruntun, dan tanggal catatan pertama.
typedef ProfileStats = ({int notes, int days, int streak, DateTime? since});

ProfileStats profileStats(Repository r, DateTime now) =>
    r.memo('profile:${ymd(now)}', () => _stats(r, now));

ProfileStats _stats(Repository r, DateTime now) {
  var notes = 0;
  DateTime? since;
  // Terbaru dulu: yang terakhir dilihat adalah catatan pertama.
  for (final t in r.allTxns) {
    if (t.extra['sample'] == true) continue;
    notes++;
    since = t.occurredAt;
  }
  return (
    notes: notes,
    days: recordedDays(r.allTxns, free: r.freeDays),
    streak: recordStreak(r.allTxns, now, free: r.freeDays).current,
    since: since,
  );
}

/// Latar profil: gradasi warna tema dengan motif kawung, seperti kartu saldo.
class ProfileBanner extends StatelessWidget {
  const ProfileBanner({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(20),
  });
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final body = Padding(padding: padding, child: child);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: c.hero,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: context.look.card,
        boxShadow: c.look.shadow(c),
      ),
      child: CustomPaint(
        painter: const KawungPainter(strength: 1.3),
        child: Material(
          type: MaterialType.transparency,
          child: onTap == null
              ? body
              : InkWell(
                  onTap: onTap,
                  hoverColor: Colors.white.withValues(alpha: .06),
                  child: body,
                ),
        ),
      ),
    );
  }
}

/// Nama tebal berwarna putih di atas [ProfileBanner].
const _strong = TextStyle(color: Colors.white, fontWeight: FontWeight.w700);

/// Foto profil berbingkai cincin putih, untuk di atas [ProfileBanner].
class _Ring extends StatelessWidget {
  const _Ring(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white.withValues(alpha: .85), width: 2),
    ),
    child: child,
  );
}

/// Keterangan kecil berbentuk kapsul di atas [ProfileBanner].
class _Pill extends StatelessWidget {
  const _Pill(this.icon, this.text);
  final Widget icon;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: Colors.white.withValues(alpha: .18)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        icon,
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Ulang tahun yang tinggal sebulan lagi atau kurang, null bila masih lama.
String? _birthdaySoon(UserProfile? p, DateTime now) {
  final b = p?.birth;
  if (b == null) return null;
  final d = daysToBirthday(b, now);
  return d <= 30 ? birthdayLabel(d) : null;
}

/// Kartu profil di atas Pengaturan: foto, nama, umur, dan ringkasan catatan.
/// [privacy]: "Privat & offline" atau "Privat & terenkripsi".
class ProfileCard extends StatelessWidget {
  const ProfileCard({super.key, required this.privacy});
  final String privacy;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final me = r.profile;
    final now = DateTime.now();
    final s = profileStats(r, now);
    final line = me == null ? '' : profileLine(me, now);
    final soon = _birthdaySoon(me, now);
    const white = Colors.white;
    final dim = white.withValues(alpha: .82);
    final title = Theme.of(context).textTheme.titleLarge;
    return ProfileBanner(
      onTap: () => openUserProfile(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _Ring(ProfileAvatar(me?.name ?? '', photo: me?.photo, size: 56)),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      me == null || me.name.isEmpty ? 'Profil saya' : me.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: title?.merge(_strong),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      line.isNotEmpty
                          ? line
                          : me == null || me.isBlank
                          ? 'Isi nama dan tanggal lahirmu'
                          : 'Lengkapi profilmu',
                      style: TextStyle(color: dim, fontSize: 14),
                    ),
                  ],
                ),
              ),
              Icon(PhB.caretRight, size: 16, color: dim),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (soon != null)
                _Pill(const Glyph('cake', size: 14, color: white), soon),
              _Pill(
                const Icon(PhB.notebook, size: 14, color: white),
                '${Money(r.settings).num(s.notes)} catatan',
              ),
              if (s.streak > 1)
                _Pill(
                  const Icon(PhF.fire, size: 14, color: white),
                  '${s.streak} hari beruntun',
                ),
              _Pill(
                const Icon(PhF.shieldCheck, size: 14, color: white),
                privacy,
              ),
            ],
          ),
        ],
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

  /// Kepala lembar: foto yang bisa diketuk, nama dan umur yang ikut berubah
  /// selagi diisi, lalu ringkasan catatan.
  Widget _banner(BuildContext context) {
    final r = context.repo;
    final now = DateTime.now();
    final n = name.text.trim();
    final draft = UserProfile(name: n, birth: birth, gender: gender);
    final line = profileLine(draft, now);
    final soon = _birthdaySoon(draft, now);
    final s = profileStats(r, now);
    const white = Colors.white;
    final dim = white.withValues(alpha: .8);
    final title = Theme.of(context).textTheme.titleLarge;
    Widget stat(String value, String label) => Expanded(
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: white,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: TextStyle(color: dim, fontSize: 12)),
        ],
      ),
    );
    final since = s.since;
    final photoButton = TextButton(
      onPressed: () => once(this, _pickPhoto),
      style: TextButton.styleFrom(
        foregroundColor: white,
        backgroundColor: white.withValues(alpha: .14),
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        shape: const StadiumBorder(),
      ),
      child: Text(photo == null ? 'Tambah foto' : 'Ubah foto'),
    );
    return ProfileBanner(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GestureDetector(
                onTap: () => once(this, _pickPhoto),
                excludeFromSemantics: true,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    _Ring(ProfileAvatar(n, photo: photo, size: 72)),
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        width: 28,
                        height: 28,
                        decoration: BoxDecoration(
                          color: white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: context.c.hero.first,
                            width: 2,
                          ),
                        ),
                        child: Icon(
                          PhB.camera,
                          size: 14,
                          color: context.c.brand,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      n.isEmpty ? 'Nama belum diisi' : n,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: title?.merge(_strong),
                    ),
                    if (line.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          line,
                          style: TextStyle(color: dim, fontSize: 14),
                        ),
                      ),
                    const SizedBox(height: 6),
                    photoButton,
                  ],
                ),
              ),
            ],
          ),
          if (soon != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _Pill(const Glyph('cake', size: 14, color: white), soon),
            ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: .14),
              borderRadius: context.look.small,
            ),
            child: Row(
              children: [
                stat(Money(r.settings).num(s.notes), 'Catatan'),
                stat('${s.days}', 'Hari mencatat'),
                stat(
                  since == null
                      ? '–'
                      : '${bulan[since.month - 1]} ${since.year}',
                  'Mulai mencatat',
                ),
              ],
            ),
          ),
        ],
      ),
    );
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
          ListenableBuilder(
            listenable: name,
            builder: (_, _) => _banner(context),
          ),
          const SizedBox(height: 12),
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
