import 'package:material_ui/material_ui.dart';

import '../../core/format.dart' show bulanPanjang;
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/person.dart';
import '../widgets/common.dart';
import 'managers.dart' show panelBody, saveRow;

/// Profil pemilik catatan: nama, tanggal lahir, dan jenis kelamin.
Future<void> openUserProfile(BuildContext c) =>
    showPanel(c, (_) => const UserProfileSheet());

/// "27 tahun · Perempuan"; kosong bila keduanya belum diisi.
String profileLine(UserProfile p, DateTime now) {
  final age = p.birth == null ? null : ageOn(p.birth!, now);
  return [if (age != null) ageLabel(age), ?p.gender?.label].join(' · ');
}

/// Lingkaran berisi inisial, atau ikon orang bila nama belum diisi.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar(this.name, {super.key, this.size = 52});
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final text = initialsOf(name);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.all(size * .2),
        decoration: BoxDecoration(color: c.brandSoft, shape: BoxShape.circle),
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

  late final name = TextEditingController(text: _name);
  late DateTime? birth = _birth;
  late Gender? gender = _gender;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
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
    if (n != _name || birth != _birth || gender != _gender) await r.upsert(p);
    nav.pop();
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
              builder: (_, _) => ProfileAvatar(name.text, size: 72),
            ),
          ),
          const SizedBox(height: 16),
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
                    borderRadius: BorderRadius.circular(14),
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
