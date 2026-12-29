import 'package:material_ui/material_ui.dart';

import '../../core/scope.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show newId;
import '../widgets/common.dart';
import 'form_parts.dart';

class ContactEditor extends StatefulWidget {
  const ContactEditor({
    super.key,
    required this.book,
    required this.kind,
    this.existing,
  });
  final Book book;
  final ContactKind kind;
  final Contact? existing;
  @override
  State<ContactEditor> createState() => _ContactEditorState();
}

class _ContactEditorState extends State<ContactEditor> {
  late final Contact c = widget.existing != null
      ? Contact.fromJson(widget.existing!.toJson())
      : Contact(
          id: newId(),
          bookId: widget.book.id,
          name: '',
          kind: widget.kind,
        );
  late final name = TextEditingController(text: c.name);
  late final phone = TextEditingController(text: c.phone);
  late final address = TextEditingController(text: c.address);
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final customer = c.kind == ContactKind.customer;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          widget.existing == null
              ? (customer ? 'Pelanggan baru' : 'Pemasok baru')
              : 'Ubah kontak',
        ),
        panelBody([
          TextField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Nama'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'No. WA',
              hintText: '08xx',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: address,
            decoration: const InputDecoration(labelText: 'Alamat (opsional)'),
          ),
          saveRow(
            context,
            onSave: () async {
              c
                ..name = name.text.trim()
                ..phone = phone.text.trim()
                ..address = address.text.trim();
              if (c.name.isEmpty) return toast(context, 'Isi nama');
              final nav = Navigator.of(context);
              await r.upsert(c);
              nav.pop(c);
            },
            onDelete: widget.existing == null
                ? null
                : () async {
                    final nav = Navigator.of(context);
                    await r.remove(widget.existing!);
                    nav.pop();
                  },
          ),
        ]),
      ],
    );
  }
}
