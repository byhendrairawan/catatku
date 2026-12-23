import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/theme.dart';
import '../../domain/pdf_text.dart';
import '../../domain/statement.dart';
import '../../platform/files.dart';
import '../screens/statement_screen.dart';
import '../widgets/common.dart';
import 'extras.dart' show openCsvImport;
import 'managers.dart' show panelBody;

Future<void> openStatementImport(BuildContext c) =>
    showPanel(c, (_) => const StatementSheet());

typedef _Job = (Uint8List bytes, String password);
Statement _read(_Job j) => readStatement(j.$1, password: j.$2);

/// Memilih mutasi: berkas dari bank atau teks yang ditempel.
class StatementSheet extends StatefulWidget {
  const StatementSheet({super.key, this.locked});

  /// PDF berkata sandi yang sedang dibuka.
  final Uint8List? locked;
  @override
  State<StatementSheet> createState() => _StatementSheetState();
}

class _StatementSheetState extends State<StatementSheet> {
  final password = TextEditingController();
  final text = TextEditingController();
  late Uint8List? locked = widget.locked;
  bool busy = false, paste = false, show = false;
  String? error, passwordError;

  /// Tabel yang judul kolomnya tidak dikenali: kolomnya dipilih sendiri.
  List<List<String>>? manual;

  @override
  void dispose() {
    password.dispose();
    text.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final b = await pickBytes(['pdf', 'xlsx', 'xls', 'csv', 'txt', 'html']);
    if (b == null || !mounted) return;
    locked = null;
    await _open(b);
  }

  Future<void> _open(Uint8List bytes) async {
    setState(() {
      busy = true;
      error = passwordError = null;
      manual = null;
    });
    try {
      // PDF tebal perlu beberapa detik; layar tidak boleh ikut berhenti.
      final s = await compute(_read, (bytes, password.text));
      if (mounted) _done(s);
    } on PdfLocked catch (e) {
      if (!mounted) return;
      setState(() {
        locked = bytes;
        passwordError = e.wrong ? 'Kata sandinya belum cocok' : null;
      });
    } on StatementError catch (e) {
      if (mounted) setState(() => error = e.message);
    } on PdfUnreadable catch (e) {
      if (mounted) setState(() => error = e.message);
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Berkas ini tidak bisa dibaca. Coba unduh ulang dari bank, atau tempel isinya sebagai teks.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _done(Statement s) {
    final table = s.table;
    if (table != null && _ownExport(table)) return _columns(table);
    if (s.rows.isEmpty) {
      return setState(() {
        manual = table != null && table.any((r) => r.length > 2) ? table : null;
        error = manual != null
            ? 'Judul kolomnya tidak dikenali. Kolomnya bisa dipilih sendiri.'
            : 'Tidak ada transaksi yang terbaca. Pastikan ini mutasi rekening yang memuat tanggal dan nominal.';
      });
    }
    final nav = Navigator.of(context);
    nav.pop();
    unawaited(openStatementReview(nav.context, s));
  }

  /// Berkas hasil Ekspor CSV Catatku punya jenis, kategori, dan akun sendiri.
  bool _ownExport(List<List<String>> t) {
    final h = [for (final x in t.first) x.toLowerCase()];
    return h.contains('jenis') && h.contains('kategori') && h.contains('akun');
  }

  void _columns(List<List<String>> t) {
    final nav = Navigator.of(context);
    nav.pop();
    final csv = [
      for (final r in t)
        [for (final x in r) '"${x.replaceAll('"', '""')}"'].join(','),
    ].join('\n');
    unawaited(openCsvImport(nav.context, initial: csv));
  }

  @override
  Widget build(BuildContext context) {
    final note = TextStyle(color: context.c.mute, fontSize: 13, height: 1.45);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Impor mutasi bank',
          subtitle: 'E-statement PDF, Excel, CSV, atau teks',
        ),
        panelBody([
          if (locked != null) ...[
            Text(
              'PDF ini dikunci bank. Kata sandinya biasanya tanggal lahir atau angka yang disebut di email e-statement.',
              style: note,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: password,
              autofocus: true,
              obscureText: !show,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'Kata sandi PDF',
                errorText: passwordError,
                suffixIcon: IconButton(
                  tooltip: show ? 'Sembunyikan' : 'Tampilkan',
                  icon: Icon(show ? PhR.eyeSlash : PhR.eye),
                  onPressed: () => setState(() => show = !show),
                ),
              ),
              onSubmitted: (_) => busy ? null : _open(locked!),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: busy ? null : () => _open(locked!),
              child: Text(busy ? 'Membuka…' : 'Buka PDF'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: busy ? null : _pick,
              child: const Text('Pilih berkas lain'),
            ),
          ] else if (paste) ...[
            TextField(
              controller: text,
              autofocus: true,
              minLines: 6,
              maxLines: 12,
              style: const TextStyle(fontSize: 13),
              decoration: const InputDecoration(
                hintText: 'Tempel daftar transaksi dari aplikasi atau situs bank di sini',
              ),
              onChanged: (_) => setState(() => error = null),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: text.text.trim().isEmpty
                  ? null
                  : () => _done(parseStatementText(text.text)),
              child: const Text('Baca teks'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => setState(() {
                paste = false;
                error = null;
              }),
              child: const Text('Kembali'),
            ),
          ] else ...[
            FilledButton.icon(
              onPressed: busy ? null : _pick,
              icon: const Icon(PhB.paperclip, size: 18),
              label: Text(busy ? 'Membaca…' : 'Pilih berkas'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: busy ? null : () => setState(() => paste = true),
              child: const Text('Tempel teks'),
            ),
          ],
          if (error != null) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(PhF.warningCircle, size: 18, color: context.c.expense),
                const SizedBox(width: 8),
                Expanded(child: Text(error!)),
              ],
            ),
            if (manual != null)
              Align(
                alignment: Alignment.centerLeft,
                child: LinkButton(
                  'Pilih kolom',
                  onPressed: () => _columns(manual!),
                ),
              ),
          ],
          const SizedBox(height: 16),
          Text(
            'Berkas dibaca di perangkat ini dan tidak dikirim ke mana pun. Kata sandinya tidak disimpan. Sebelum masuk ke catatan, semua baris bisa ditinjau dulu.',
            style: note,
          ),
        ]),
      ],
    );
  }
}
