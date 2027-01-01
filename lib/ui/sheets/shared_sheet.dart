/// Buku bersama: membagikan buku, mengundang, bergabung, dan keluar.
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/format.dart';
import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/calc.dart';
import '../../domain/errors.dart';
import '../../domain/family.dart';
import '../../platform/share_files.dart' show canShareFiles;
import '../../platform/shared_book.dart';
import '../../platform/sync.dart';
import '../widgets/common.dart';
import 'duel_card.dart';
import 'form_parts.dart';
import 'book_sheets.dart';
import 'sync_sheet.dart' show openSync;

/// Daftar buku bersama, dan pintu untuk bergabung.
Future<void> openSharedBooks(BuildContext c) =>
    showPanel(c, (_) => const SharedBooksSheet());

Future<void> openSharedBook(BuildContext c, Book book) =>
    showPanel(c, (_) => SharedBookSheet(book.id));

SharedBooks? get _service =>
    // ignore: invalid_use_of_visible_for_testing_member
    SharedBooks.debugInstance ?? SyncService.instance?.shared;

/// Nama yang disarankan untuk ditampilkan ke anggota lain.
String _myName(Repository r) {
  final last = r.books.map((b) => b.share?.name ?? '').where((n) => n != '');
  return last.firstOrNull ??
      (r.profile?.name.trim().split(RegExp(r'\s+')).first ?? '');
}

/// Ajakan masuk ke Sinkronisasi: buku bersama lewat akun yang sama.
class _NeedSync extends StatelessWidget {
  const _NeedSync();
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const EmptyLine(
        icon: 'sync',
        text:
            'Buku bersama memakai akun Sinkronisasi. Masuk dulu, lalu kembali '
            'ke sini.',
      ),
      const SizedBox(height: 12),
      SheetAction(
        label: 'Buka Sinkronisasi',
        icon: PhB.arrowsClockwise,
        onPressed: () => openSync(context),
      ),
    ],
  );
}

class SharedBooksSheet extends StatelessWidget {
  const SharedBooksSheet({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: SyncService.instance ?? ValueNotifier(0),
    builder: (context, _) {
      final r = context.repo;
      final ready = _service != null;
      final shared = [
        for (final b in r.books)
          if (b.share != null) b,
      ];
      final others = [
        for (final b in r.books)
          if (b.share == null && !b.business && !b.archived) b,
      ];
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const PanelHeader('Buku bersama'),
          panelBody([
            Text(
              'Satu buku untuk dicatat berdua atau sekeluarga. Tiap orang '
              'mencatat dari HP dan akunnya sendiri. Yang terlihat anggota lain '
              'hanya isi buku itu: jumlah, kategori, tanggal, dan catatannya. '
              'Dompet dan saldomu tidak ikut.',
              style: TextStyle(fontSize: 14, color: context.c.mute),
            ),
            const SizedBox(height: 16),
            if (!ready)
              const _NeedSync()
            else ...[
              if (shared.isNotEmpty) ...[
                MenuCard(
                  children: [
                    for (final b in shared)
                      MenuRow(
                        icon: b.icon,
                        color: b.color,
                        title: b.name,
                        line: b.share!.owner
                            ? 'Dibagikan olehmu'
                            : 'Kamu ikut mencatat',
                        onTap: () => openSharedBook(context, b),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              SheetAction(
                label: 'Bagikan sebuah buku',
                icon: PhB.plus,
                onPressed: () async {
                  final id = await choose<String>(
                    context,
                    'Buku yang dibagikan',
                    [for (final b in others) (b.id, b.name), ('', 'Buku baru')],
                    '-',
                  );
                  if (id == null || !context.mounted) return;
                  var b = r.book(id);
                  if (b == null) {
                    final had = {for (final x in r.books) x.id};
                    await showPanel(context, (_) => const BookEditor());
                    b = r.books
                        .where((x) => !had.contains(x.id) && !x.business)
                        .firstOrNull;
                  }
                  if (b == null || !context.mounted) return;
                  unawaited(openSharedBook(context, b));
                },
              ),
              const SizedBox(height: 4),
              LinkRow(
                child: LinkButton(
                  'Punya kode undangan? Gabung',
                  onPressed: () =>
                      showPanel(context, (_) => const JoinBookSheet()),
                ),
              ),
            ],
          ]),
        ],
      );
    },
  );
}

class JoinBookSheet extends StatefulWidget {
  const JoinBookSheet({super.key});
  @override
  State<JoinBookSheet> createState() => _JoinBookSheetState();
}

class _JoinBookSheetState extends State<JoinBookSheet> {
  final code = TextEditingController();
  late final TextEditingController name;
  bool busy = false;
  String? err;

  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: _myName(AppScope.read(context)));
  }

  @override
  void dispose() {
    code.dispose();
    name.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    final s = SyncService.instance;
    final me = name.text.trim();
    if (me.isEmpty) return setState(() => err = 'Isi namamu dulu');
    setState(() {
      busy = true;
      err = null;
    });
    try {
      final shared = _service;
      if (shared == null) throw 'Masuk ke Sinkronisasi dulu';
      final b = await shared.join(code.text, me);
      unawaited(s?.syncNow(manual: true));
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, 'Bergabung ke buku ${b.name}');
    } catch (e) {
      if (mounted) setState(() => err = friendlyError(e));
    }
    if (mounted) setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const PanelHeader('Gabung buku bersama'),
      panelBody([
        TextField(
          controller: code,
          minLines: 2,
          maxLines: 4,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: 'Kode undangan',
            hintText: 'CTK1.…',
            suffixIcon: IconButton(
              tooltip: 'Tempel',
              icon: const Icon(PhR.copy, size: 18),
              onPressed: () async {
                final d = await Clipboard.getData(Clipboard.kTextPlain);
                if (d?.text case final t? when mounted) {
                  setState(() => code.text = t.trim());
                }
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: name,
          maxLength: 40,
          decoration: const InputDecoration(
            labelText: 'Namamu di buku ini',
            counterText: '',
          ),
        ),
        if (err != null) ...[
          const SizedBox(height: 10),
          Text(err!, style: TextStyle(color: context.c.expense)),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : _join,
          child: Text(busy ? 'Bergabung…' : 'Gabung'),
        ),
      ]),
    ],
  );
}

class SharedBookSheet extends StatefulWidget {
  const SharedBookSheet(this.id, {super.key});
  final String id;
  @override
  State<SharedBookSheet> createState() => _SharedBookSheetState();
}

class _SharedBookSheetState extends State<SharedBookSheet> {
  late final TextEditingController name;
  List<SharedMember>? members;
  String? err, code;
  bool busy = false;

  SharedBooks? get _shared => _service;
  Book? get _book => context.repo.book(widget.id);

  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: _myName(AppScope.read(context)));
    if (AppScope.read(context).book(widget.id)?.share != null) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final s = _shared, b = AppScope.read(context).book(widget.id);
    if (s == null || b == null) return;
    try {
      final m = await s.members(b);
      if (mounted) setState(() => members = m);
    } catch (e) {
      if (mounted) setState(() => err = friendlyError(e));
    }
  }

  Future<void> _run(Future<void> Function(SharedBooks s, Book b) fn) async {
    final s = _shared, b = _book;
    if (busy || s == null || b == null) return;
    setState(() {
      busy = true;
      err = null;
    });
    try {
      await fn(s, b);
    } catch (e) {
      if (mounted) setState(() => err = friendlyError(e));
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _start() async {
    final me = name.text.trim();
    if (me.isEmpty) return setState(() => err = 'Isi namamu dulu');
    await _run((s, b) async {
      await s.create(b, me);
      unawaited(SyncService.instance?.syncNow(manual: true));
      if (mounted) await _load();
    });
  }

  Future<void> _invite() => _run((s, b) async {
    final c = await s.invite(b);
    if (mounted) setState(() => code = c);
  });

  Future<bool> _ask(String title, String body, String yes) async =>
      await showPop<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: c.c.expense),
              onPressed: () => Navigator.pop(c, true),
              child: Text(yes),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _remove(SharedMember m) async {
    if (!await _ask(
      'Keluarkan ${m.name}?',
      'Catatan baru di buku ini tidak akan sampai lagi ke ${m.name}. Yang '
          'sudah ada di HP-nya tetap di sana.',
      'Keluarkan',
    )) {
      return;
    }
    await _run((s, b) async {
      await s.removeMember(b, m.userId);
      await _load();
    });
  }

  Future<void> _leave(bool owner) async {
    if (!await _ask(
      owner ? 'Berhenti berbagi?' : 'Keluar dari buku ini?',
      owner
          ? 'Isi buku di server dihapus dan tidak ada lagi catatan baru yang '
                'dibagikan. Catatan yang sudah ada tetap tersimpan di HP '
                'masing-masing.'
          : 'Kamu tidak lagi menerima catatan baru. Catatan yang sudah ada '
                'tetap di HP-mu, dan yang pernah kamu bagikan tetap terlihat '
                'oleh anggota lain.',
      owner ? 'Berhenti berbagi' : 'Keluar',
    )) {
      return;
    }
    await _run((s, b) async {
      await s.leave(b);
      if (!mounted) return;
      Navigator.pop(context);
      toast(context, owner ? 'Buku tidak dibagikan lagi' : 'Kamu sudah keluar');
    });
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final b = r.book(widget.id);
    final s = b?.share;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PanelHeader(
          b?.name ?? 'Buku bersama',
          subtitle: s == null ? 'Belum dibagikan' : 'Buku bersama',
        ),
        panelBody([
          if (b == null || b.deleted)
            const EmptyLine(icon: 'book', text: 'Bukunya sudah dihapus.')
          else if (_shared == null)
            const _NeedSync()
          else if (s == null)
            ..._offer(context, r, b)
          else
            ..._status(context, r, b, s),
          if (err != null) ...[
            const SizedBox(height: 10),
            Text(err!, style: TextStyle(color: context.c.expense)),
          ],
        ]),
      ],
    );
  }

  List<Widget> _offer(BuildContext context, Repository r, Book b) {
    final n = r.allTxns.where((t) => sharable(t, b)).length;
    return [
      Text(
        n == 0
            ? 'Catatan yang kamu tulis di buku ini akan terlihat oleh orang '
                  'yang kamu undang.'
            : '$n catatan yang sudah ada di buku ini, dan catatan berikutnya, '
                  'akan terlihat oleh orang yang kamu undang.',
        style: TextStyle(fontSize: 14, color: context.c.ink),
      ),
      const SizedBox(height: 14),
      TextField(
        controller: name,
        maxLength: 40,
        decoration: const InputDecoration(
          labelText: 'Namamu di buku ini',
          counterText: '',
        ),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: busy ? null : _start,
        child: Text(busy ? 'Menyiapkan…' : 'Bagikan buku ini'),
      ),
    ];
  }

  List<Widget> _status(
    BuildContext context,
    Repository r,
    Book b,
    BookShare s,
  ) {
    final m = moneyOf(context);
    final now = DateTime.now();
    final month = periodRange(
      PeriodType.month,
      0,
      now,
      monthStart: r.settings.monthStart,
    );
    final spent = spentByPerson(
      r.txnsOfBook(b.id).where((t) => month.contains(t.occurredAt)),
    );
    final late = SyncService.instance?.sharedError;
    return [
      if (spent.isNotEmpty) ...[
        SectionCard(
          title: 'Belanja periode ini',
          child: Column(
            children: [
              for (final (who, sum) in spent)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          who.isEmpty ? 'Kamu' : who,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        m(sum),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
      ],
      DuelCard(b.id),
      const SizedBox(height: 12),
      SectionCard(
        title: 'Anggota',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (members == null && err == null)
              Text('Memuat…', style: TextStyle(color: context.c.mute)),
            for (final x in members ?? const <SharedMember>[])
              Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        [
                          x.name,
                          if (x.me) 'kamu',
                          if (x.owner) 'pemilik',
                        ].join(' · '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                  ),
                  if (s.owner && !x.me)
                    TextButton(
                      onPressed: busy ? null : () => _remove(x),
                      child: const Text('Keluarkan'),
                    ),
                ],
              ),
          ],
        ),
      ),
      if (late != null) ...[
        const SizedBox(height: 10),
        Text(late, style: TextStyle(fontSize: 13, color: context.c.gold)),
      ],
      const SizedBox(height: 16),
      if (code case final c?) ...[
        _Code(c, book: b.name),
        const SizedBox(height: 12),
      ] else if (s.owner) ...[
        SheetAction(label: 'Undang anggota', onPressed: busy ? () {} : _invite),
        const SizedBox(height: 4),
      ],
      LinkRow(
        child: LinkButton(
          s.owner ? 'Berhenti berbagi' : 'Keluar dari buku ini',
          color: context.c.expense,
          onPressed: () => _leave(s.owner),
        ),
      ),
    ];
  }
}

class _Code extends StatelessWidget {
  const _Code(this.code, {required this.book});
  final String code, book;

  String get _message =>
      'Ikut mencatat di buku "${clipText(book, 40)}" lewat Celengin: buka '
      'Semua fitur, Buku bersama, Gabung, lalu tempel kode ini.\n\n$code';

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: context.c.brandSoft,
      borderRadius: context.look.small,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Kode undangan untuk satu orang, berlaku 24 jam. Kirim hanya ke '
          'orangnya: siapa pun yang memegang kode ini bisa bergabung.',
          style: TextStyle(fontSize: 13, color: context.c.ink),
        ),
        const SizedBox(height: 10),
        SelectableText(
          code,
          maxLines: 3,
          style: TextStyle(fontSize: 12, color: context.c.mute),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: _message));
                if (context.mounted) toast(context, 'Undangan disalin');
              },
              icon: const Icon(PhR.copy, size: 18),
              label: const Text('Salin undangan'),
            ),
            if (canShareFiles)
              OutlinedButton(
                onPressed: () =>
                    SharePlus.instance.share(ShareParams(text: _message)),
                child: const Text('Kirim'),
              ),
          ],
        ),
      ],
    ),
  );
}
