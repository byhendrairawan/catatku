import 'dart:async';
import 'dart:convert' show jsonEncode;

import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/txn_links.dart';
import '../../domain/reflect.dart';
import '../../domain/auto_rule.dart';
import '../../domain/calc.dart';
import '../../domain/category_search.dart';
import '../../domain/quick_entry.dart';
import '../../domain/pocket.dart';
import '../../domain/habits.dart';
import '../../domain/receipt.dart';
import '../../domain/txn_draft.dart';
import '../../platform/attach.dart';
import '../../platform/ocr.dart';
import '../widgets/common.dart';
import '../../domain/secrets.dart';
import '../widgets/fx.dart';
import '../widgets/scan_summary.dart';
import 'update_sheet.dart' show appMessenger;
import '../screens/scan_screen.dart' show scanOnce;
import '../../domain/qris.dart';
import 'vehicles.dart';
import '../../domain/vehicle.dart';
import '../../domain/goal_auto.dart';
import 'guard_sheet.dart';
import 'amount_sheets.dart';
import 'proof_sheets.dart';
import 'invest_trade_sheet.dart';
import 'items_sheet.dart';
import 'form_parts.dart';
import 'category_sheets.dart';
import 'pocket_sheet.dart' show pickPocket;
import 'reimburse_sheet.dart';
import 'txn_detail.dart';
import '../../domain/budget_alert.dart' show budgetWarning;
import '../../domain/spend_watch.dart' show watchWarning;
import 'watch_sheet.dart' show openWatch;
import '../../domain/errors.dart';

Future<void> openTxnEditor(
  BuildContext context, {
  Txn? existing,
  TxKind? kind,
  DateTime? date,
  String? bookId,
  String? toAccountId,
  int amount = 0,
  Txn? preset,
  Uint8List? photo,
  bool scan = false,
  void Function(Txn saved)? onSaved,
}) {
  // Uang investasi diubah lewat catatan jual/belinya supaya tetap cocok.
  final inv = context.repo.investment(existing?.investId);
  final trade = inv?.trades.where((x) => x.id == existing!.id).firstOrNull;
  if (inv != null && !inv.deleted && trade != null) {
    return openTrade(context, inv, existing: trade);
  }
  return showPanel(
    context,
    (ctx) => TxnEditor(
      existing: existing,
      presetKind: kind,
      presetDate: date,
      presetBook: bookId,
      presetTo: toAccountId,
      presetAmount: amount,
      preset: preset,
      photo: photo,
      scan: scan,
      onSaved: onSaved,
    ),
  );
}

class TxnEditor extends StatefulWidget {
  const TxnEditor({
    super.key,
    this.existing,
    this.presetKind,
    this.presetDate,
    this.presetBook,
    this.presetTo,
    this.presetAmount = 0,
    this.preset,
    this.photo,
    this.scan = false,
    this.onSaved,
  });
  final Txn? existing;
  final String? presetBook;

  /// Transfer yang sudah terisi, mis. membayar tagihan kartu kredit.
  final String? presetTo;
  final int presetAmount;
  final TxKind? presetKind;
  final DateTime? presetDate;

  /// Catatan baru yang sudah terisi, mis. dari notifikasi bank. Kategori dan
  /// dompet yang kosong ditebak seperti biasa.
  final Txn? preset;

  /// Foto struk yang dibagikan dari aplikasi lain: dilampirkan dan dibaca.
  final Uint8List? photo;

  /// Langsung menanyakan foto struk yang mau dibaca.
  final bool scan;

  /// Dipanggil setelah catatannya tersimpan.
  final void Function(Txn saved)? onSaved;
  @override
  State<TxnEditor> createState() => _TxnEditorState();
}

class _TxnEditorState extends State<TxnEditor> {
  late Txn d;
  String expr = '';

  /// Bertambah setiap kali simpan ditolak, memicu goyangan kotak jumlah.
  int shakes = 0;
  final memo = TextEditingController();
  final focus = FocusNode();

  /// Kotak "Cari kategori".
  final catSearch = TextEditingController();
  final catSearchFocus = FocusNode();
  String catQuery = '';

  /// Kotak cari dibuka dari tombol di kepala lembar.
  bool searching = false;

  /// Baris pintasan menampilkan subkategori dari kategori yang dipilih. Sebelum
  /// ada yang dipilih, isinya kategori yang sering dipakai.
  late bool showSubs = !isNew;

  void _toggleSearch() {
    setState(() {
      searching = !searching;
      catQuery = '';
      catSearch.clear();
    });
    (searching ? catSearchFocus : focus).requestFocus();
  }

  bool get isNew => widget.existing == null;

  /// Dipilih sendiri: tebakan tidak boleh menggantinya.
  late bool _ownCategory = !isNew, _ownWallet = !isNew;

  void _pickCategory(String id) {
    d.categoryId = id;
    _ownCategory = true;
    _usualWallet();
  }

  /// Dompet mengikuti kebiasaan kategorinya selama belum dipilih sendiri.
  void _usualWallet() {
    if (_ownWallet || d.kind == TxKind.transfer) return;
    d.accountId = usualAccount(_repo, d.kind, d.categoryId, memo: memo.text);
  }

  /// Dompet dari aturan otomatis, walau kategorinya tidak berubah.
  void _ruleWallet() {
    if (_ownWallet) return;
    final id = ruleWallet(_repo, d.kind, memo.text);
    if (id != null && id != d.accountId) setState(() => d.accountId = id);
  }

  /// Menebak kategori dari catatan yang sedang diketik.
  void _guess() {
    if (d.kind == TxKind.transfer) return;
    if (_ownCategory || d.splits.isNotEmpty) return _ruleWallet();
    final id = guessCategory(_repo, d.kind, memo.text);
    if (id == null || id == d.categoryId) return _ruleWallet();
    setState(() {
      d.categoryId = id;
      showSubs = true;
      _usualWallet();
    });
  }

  late final Repository _repo;
  late final AppLifecycleListener _life;

  /// Catatan sudah disimpan atau dihapus: tidak ada lagi yang perlu diingat.
  bool _done = false;

  /// Draf di Settings berasal dari lembar ini.
  bool _ownDraft = false;

  /// Isian saat lembar dibuka, pembanding untuk tahu ada perubahan atau tidak.
  late final String _start;

  /// Isian yang belum disimpan saat lembar terakhir ditutup.
  TxnDraft? offer;

  Txn _current() => Txn.fromJson(d.toJson())
    ..amount = evalExpression(expr)
    ..memo = memo.text;

  /// Mengingat isian yang belum disimpan. Dipanggil saat lembar ditutup dengan
  /// cara apa pun, dan saat aplikasi ditinggal (mis. melihat aplikasi bank).
  bool _keepDraft() {
    final s = _repo.settings;
    final now = _current();
    final draft = _done || jsonEncode(now.toJson()) == _start
        ? null
        : TxnDraft.of(now, expr, widget.existing);
    if (draft == null) {
      if (!_ownDraft) return false;
      _ownDraft = false;
      s.txnDraft = null;
    } else {
      _ownDraft = true;
      s.txnDraft = draft;
    }
    // Bukan sekarang juga: dispose berjalan saat layar sedang ditata.
    unawaited(Future.microtask(_repo.saveSettings));
    return draft != null;
  }

  void _useDraft(TxnDraft x) {
    final r = _repo;
    haptic(context);
    setState(() {
      d = Txn.fromJson(x.txn.toJson());
      expr = x.expr;
      _ownCategory = _ownWallet = true;
      // Dompet atau buku yang sudah dihapus sejak draf disimpan diganti.
      if (r.account(d.accountId)?.deleted != false) {
        d.accountId = r.mainAccount?.id;
      }
      if (r.account(d.toAccountId)?.deleted != false) d.toAccountId = null;
      if (r.book(d.bookId)?.deleted != false) d.bookId = r.defaultBookId;
      offer = null;
      showSubs = true;
      _ownDraft = true;
    });
    memo.text = x.txn.memo;
    _fixCategory();
  }

  void _dropDraft() {
    setState(() => offer = null);
    _repo.settings.txnDraft = null;
    unawaited(_repo.saveSettings());
  }

  @override
  void dispose() {
    _life.dispose();
    if (_keepDraft()) {
      Future.microtask(
        () => appMessenger.currentState?.showSnackBar(
          const SnackBar(
            content: Text(
              'Isian disimpan sebagai draf. Buka lagi untuk lanjut.',
            ),
          ),
        ),
      );
    }
    memo.dispose();
    focus.dispose();
    catSearch.dispose();
    catSearchFocus.dispose();
    super.dispose();
  }

  void _pickFromSearch(Category c) {
    haptic(context);
    setState(() {
      _pickCategory(c.id);
      showSubs = true;
      searching = false;
      catQuery = '';
      catSearch.clear();
    });
    focus.requestFocus();
  }

  @override
  void initState() {
    super.initState();
    final r = _repo = AppScope.read(context);
    _life = AppLifecycleListener(onHide: _keepDraft);
    final e = widget.existing;
    if (e != null) {
      d = Txn.fromJson(e.toJson());
      expr = '${e.amount}';
    } else {
      final now = DateTime.now();
      final pd = widget.presetDate;
      final books = r.activeBooks;
      d = Txn(
        id: newId(),
        bookId:
            widget.presetBook ??
            (r.settings.selectedBookId != null
                ? r.defaultBookId
                : (books.isNotEmpty ? books.first.id : r.books.first.id)),
        kind: widget.presetKind ?? TxKind.expense,
        amount: 0,
        accountId: r.mainAccount?.id,
        toAccountId: r.accounts
            .where((a) => a.id != r.mainAccount?.id)
            .firstOrNull
            ?.id,
        occurredAt: pd == null
            ? now
            : DateTime(pd.year, pd.month, pd.day, now.hour, now.minute),
      );
      final to = r.account(widget.presetTo);
      if (to != null) {
        d
          ..toAccountId = to.id
          ..accountId = r.accounts
              .where((a) => a.id != to.id && a.type == AccountType.asset)
              .firstOrNull
              ?.id;
      }
      if (widget.presetAmount > 0) expr = '${widget.presetAmount}';
      if (widget.preset case final p?) {
        final wallet = p.accountId ?? d.accountId, to = p.toAccountId;
        final other = d.toAccountId;
        d = Txn.fromJson(p.toJson())
          ..accountId = wallet
          ..toAccountId = to ?? (other == wallet ? null : other);
        if (p.amount > 0) expr = '${p.amount}';
        _ownWallet = p.accountId != null;
        _ownCategory = p.categoryId != null;
      }
    }
    final draft = r.settings.txnDraft;
    if (draft != null && draft.fits(e)) offer = draft;
    memo.text = d.memo;
    memo.addListener(_checkSecret);
    memo.addListener(_guess);
    secret = r.settings.secretWarn ? secretKind(memo.text) : null;
    _fixCategory();
    if (!_ownCategory) {
      final id = guessCategory(r, d.kind, memo.text);
      if (id != null) d.categoryId = id;
    }
    _usualWallet();
    _start = jsonEncode(_current().toJson());
    if (widget.scan || widget.photo != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final photo = widget.photo;
        photo == null ? _scan() : _readPhoto(() async => photo);
      });
    }
  }

  /// Jenis data rahasia di catatan (PIN, kata sandi, ...), null bila aman.
  String? secret;
  void _checkSecret() {
    final k = context.repo.settings.secretWarn ? secretKind(memo.text) : null;
    if (k != secret) setState(() => secret = k);
  }

  void _fixCategory() {
    if (d.kind == TxKind.transfer) return;
    final r = AppScope.read(context);
    final cs = r.categoriesOf(d.kind);
    if (cs.any((c) => c.id == d.categoryId)) return;
    // Catatan lama yang kategorinya sudah dihapus masuk "Lainnya", bukan
    // diam-diam menjadi kategori pertama di daftar.
    d.categoryId = !isNew && r.liveCategory(d.categoryId) == null
        ? r.fallbackCategory(d.kind)?.id
        : (isNew ? r.frequentCategories(d.kind).firstOrNull?.id : null) ??
              r.rootsOf(d.kind).firstOrNull?.id;
  }

  void press(String k) {
    haptic(context);
    setState(() {
      if (k == '⌫') {
        if (expr.isNotEmpty) expr = expr.substring(0, expr.length - 1);
      } else if ('+−×÷'.contains(k)) {
        final op = k == '−' ? '-' : k;
        if (expr.isEmpty) return;
        if (RegExp(r'[+\-×÷]$').hasMatch(expr)) {
          expr = expr.substring(0, expr.length - 1);
        }
        expr += op;
      } else {
        if (expr.replaceAll(RegExp(r'\D'), '').length > 15) return;
        expr += k;
      }
    });
  }

  bool scanning = false;

  /// Langkah scan yang sedang berjalan, untuk keterangan di bawah jumlah.
  String scanStep = '';

  /// Hasil scan terakhir, ditampilkan ringkas supaya mudah diperiksa.
  ReceiptGuess? scanned;

  /// Tulisan struk yang sudah terbaca, disambung bila struknya panjang dan
  /// difoto dua kali.
  String _scanText = '';

  /// Foto struk → baca teks di perangkat → isi jumlah, tanggal, toko, dan kategori.
  Future<void> _scan() async {
    if (!canUseCamera) return _readPhoto(pickScan);
    final src = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: Motion.sheet,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(PhB.camera),
              title: const Text('Foto struk sekarang'),
              subtitle: const Text(
                'Rata di meja, lurus, terang, dan seluruh kertas masuk. '
                'Struk panjang bisa difoto dua kali.',
              ),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: const Icon(PhB.image),
              title: const Text('Pilih foto dari galeri'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            ListTile(
              leading: const Icon(PhB.creditCard),
              title: const Text('Scan kode QRIS toko'),
              subtitle: const Text('Nama toko terisi, nominal juga bila ada'),
              onTap: () => Navigator.pop(ctx, 'qris'),
            ),
          ],
        ),
      ),
    );
    if (src == null || !mounted) return;
    if (src == 'qris') return _scanQris();
    await _readPhoto(() => pickScan(camera: src == 'camera'));
  }

  /// QRIS di meja kasir: nama toko, nominal (QRIS dinamis), dan kategorinya.
  Future<void> _scanQris() async {
    final code = await scanOnce(context);
    if (code == null || !mounted) return;
    final q = parseQris(code);
    if (q == null) {
      return toast(
        context,
        'Kode ini bukan QRIS. Arahkan kamera ke QRIS toko.',
      );
    }
    final r = context.repo;
    final name = qrisName(q.merchant);
    setState(() {
      if (name.isNotEmpty && memo.text.trim().isEmpty) memo.text = name;
      if (q.amount != null) expr = '${q.amount}';
      final fromMcc = qrisCategory(q.mcc);
      final category =
          guessCategory(r, TxKind.expense, memo.text) ??
          guessCategory(r, TxKind.expense, name) ??
          (fromMcc == null ? null : r.byPath(TxKind.expense, fromMcc)?.id);
      if (category != null) _pickCategory(category);
    });
    toast(
      context,
      q.validCrc
          ? 'Terbaca dari QRIS: ${name.isEmpty ? 'toko tanpa nama' : name}'
                '${q.amount == null ? '' : ' · ${moneyOf(context)(q.amount!)}'}'
          : 'QRIS terbaca sebagian. Periksa nama tokonya.',
    );
  }

  /// Struk panjang: foto bagian berikutnya, lalu dibaca bersama yang tadi.
  Future<void> _scanMore() async {
    final camera = canUseCamera;
    await _readPhoto(
      () => pickScan(camera: camera),
      attached: true,
      more: true,
    );
  }

  /// Membaca foto dari [pick] lalu melampirkannya. [attached] berarti fotonya
  /// sudah terlampir.
  Future<void> _readPhoto(
    Future<Uint8List?> Function() pick, {
    bool attached = false,
    bool more = false,
  }) async {
    if (scanning) return;
    try {
      final photo = await pick();
      if (photo == null || !mounted) return;
      setState(() {
        scanning = true;
        scanStep = 'Membaca tulisan di struk…';
      });
      // Dilampirkan sambil dibaca, supaya fotonya tidak hilang bila gagal
      // dibaca dan tidak perlu saling menunggu.
      final attaching = attached
          ? Future<void>.value()
          : attachPhoto(photo, d.id).then((ref) {
              if (mounted) setState(() => d.attachment = ref);
            });
      final read = await readReceiptText(photo, d.id);
      await attaching;
      if (!mounted) return;
      setState(() => scanStep = 'Menyusun hasilnya…');
      if (read == null || read.trim().isEmpty) {
        return toast(
          context,
          'Tulisan di foto tidak terbaca. Foto lagi lebih dekat, lurus, dan '
          'di tempat terang.',
        );
      }
      // Bagian bawah struk panjang disambung ke bagian atasnya.
      final text = more && _scanText.isNotEmpty
          ? joinReceiptText(_scanText, read)
          : read;
      _scanText = text;
      final g = parseReceipt(text);
      final r = context.repo;
      setState(() {
        scanned = g;
        if (g.total != null) expr = '${g.total}';
        if (g.date != null || g.time != null) {
          final day = g.date ?? d.occurredAt;
          d.occurredAt = DateTime(
            day.year,
            day.month,
            day.day,
            g.time?.hour ?? d.occurredAt.hour,
            g.time?.minute ?? d.occurredAt.minute,
          );
        }
        if (g.merchant.isNotEmpty && memo.text.trim().isEmpty) {
          memo.text = g.merchant;
        }
        // Aturan sendiri untuk tokonya menang, lalu nama tokonya, baru kata di
        // struknya: belanja di minimarket bukan "Mi instan" hanya karena ada
        // mi di dalamnya.
        String? known(String words) {
          final g = parseQuick('$words 1', r.categories);
          return g?.kind == TxKind.expense ? g?.categoryId : null;
        }

        // Kebiasaan sendiri dulu: toko yang pernah dibetulkan kategorinya
        // ikut kategori itu lagi.
        final category =
            guessCategory(r, TxKind.expense, memo.text) ??
            guessCategory(r, TxKind.expense, g.merchant) ??
            known(g.merchant) ??
            known(text);
        if (category != null) _pickCategory(category);
        // Cara bayar di struk lebih pasti daripada kebiasaan kategorinya.
        final wallet = _ownWallet || d.kind == TxKind.transfer
            ? null
            : paymentAccount(r, g.payment);
        if (wallet != null) d.accountId = wallet;
      });
      final items = parseReceiptItems(text, total: g.total);
      if (items.length > 1) {
        guessItems(r, items);
        return await _openItems(items);
      }
      toast(
        context,
        g.total == null
            ? 'Total tidak terbaca. Foto tetap dilampirkan, isi jumlah manual.'
            : 'Terbaca ${moneyOf(context)(g.total!)}${g.merchant.isEmpty ? '' : ' · ${g.merchant}'}. Periksa lagi sebelum simpan.',
      );
    } catch (e) {
      if (mounted) {
        toast(context, 'Struk tidak bisa dibaca. ${friendlyError(e)}');
      }
    } finally {
      if (mounted) {
        setState(() {
          scanning = false;
          scanStep = '';
        });
      }
    }
  }

  /// Barang di struk: diperiksa, lalu bisa dibagi per kategori.
  Future<void> _openItems(List<BoughtItem> items) async {
    final fallback = d.categoryId ?? _repo.fallbackCategory(TxKind.expense)?.id;
    if (fallback == null) return;
    final res = await reviewItems(
      context,
      items: items,
      total: evalExpression(expr),
      category: fallback,
    );
    if (res == null || !mounted) return;
    setState(() {
      d
        ..items = res.items
        ..splits = res.splits;
      expr = '${res.total}';
      if (res.splits.isNotEmpty) {
        d.categoryId = res.splits.first.categoryId;
        _ownCategory = true;
      }
    });
  }

  /// Tombol Bukti: lampirkan bila belum ada, selain itu lihat, ganti, atau lepas.
  Future<void> _proof() async {
    final a = await askProof(
      context,
      attached: d.attachment != null,
      scan: ocrSupported && d.kind == TxKind.expense,
    );
    if (a == null || !mounted) return;
    switch (a) {
      case ProofAction.view:
        await showReceipt(context, d.attachment!);
      case ProofAction.remove:
        setState(() => d.attachment = null);
      case ProofAction.read:
        await _readPhoto(() => readReceipt(d.attachment!), attached: true);
      case ProofAction.scan:
        await _scan();
      case ProofAction.camera || ProofAction.file:
        final ref = await pickProof(
          context,
          d.id,
          camera: a == ProofAction.camera,
        );
        if (ref != null && mounted) setState(() => d.attachment = ref);
    }
  }

  Future<void> save({bool again = false}) =>
      once(this, () => _save(again: again));

  Future<void> _save({bool again = false}) async {
    final r = context.repo;
    final v = evalExpression(expr);
    if (v <= 0) {
      setState(() => shakes++);
      unawaited(HapticFeedback.mediumImpact());
      return toast(context, 'Masukkan jumlah lebih dari 0');
    }
    if (d.kind == TxKind.transfer &&
        (r.account(d.accountId) == null || r.account(d.toAccountId) == null)) {
      return toast(context, 'Pilih dompet asal dan dompet tujuan transfer');
    }
    if (d.kind == TxKind.transfer && d.accountId == d.toAccountId) {
      return toast(context, 'Dompet asal dan tujuan harus berbeda');
    }
    if (secret != null) {
      final keep = await showPop<bool>(
        context: context,
        builder: (c) => AlertDialog(
          icon: Icon(PhF.shieldWarning, color: c.c.gold, size: 32),
          title: const Text('Ada data rahasia?'),
          content: Text(
            '${secretWarning(secret!)} Siapa pun yang membuka HP atau berkas ekspormu bisa membacanya.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Tetap simpan'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Ubah catatan'),
            ),
          ],
        ),
      );
      if (keep != true || !mounted) return;
    }
    d
      ..amount = v
      ..memo = isNew ? ruleMemo(r, d.kind, memo.text.trim()) : memo.text.trim();
    if (d.kind == TxKind.transfer) {
      d.categoryId = null;
    } else {
      d.toAccountId = null;
    }
    // Kantong dari dompet yang tadi dipilih tidak ikut tersimpan.
    d
      ..pocketId = pocketIn(r.account(d.accountId), d.pocketId)?.id
      ..toPocketId = pocketIn(r.account(d.toAccountId), d.toPocketId)?.id;
    if (d.kind != TxKind.expense) {
      d
        ..reimburse = 0
        ..reimburseFrom = null
        ..items = []
        ..splits = [];
    }
    // Hanya uang masuk yang bisa menjadi cicilan gaji.
    if (d.kind != TxKind.income) d.salaryId = null;
    if (d.kind == TxKind.transfer) {
      // Transfer bukan biaya acara, kendaraan, atau modal usaha.
      d
        ..setFx(null, null)
        ..eventId = null
        ..eventItem = null
        ..equity = null;
    }
    if (d.kind != TxKind.expense) {
      d
        ..vehicleId = null
        ..km = null;
    }
    final sp = d.splits;
    if (sp.isNotEmpty) {
      final sum = sp.fold(0, (a, x) => a + x.amount);
      if (sum != v) {
        return toast(
          context,
          'Total split (${moneyOf(context)(sum)}) belum sama dengan jumlah',
        );
      }
      d.categoryId = sp.first.categoryId;
    }
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    await r.upsert(d);
    _done = true;
    _keepDraft();
    widget.onSaved?.call(d);
    if (mounted) {
      sfx(context, Sfx.coin);
      showSavedCheck(context);
    }
    await r.syncInvoicePaid(d.invoiceId);
    final auto = isNew ? await applyAutoSave(r, d) : const <(Goal, int)>[];
    if (!isNew) {
      await syncReimburseAfterEdit(r, d, before: widget.existing);
    }
    final veh = r.vehicle(d.vehicleId);
    if (isNew && veh != null && d.kind == TxKind.expense) {
      final name = r.category(d.categoryId)?.name.toLowerCase();
      final cost = switch (name) {
        'servis' => VehicleCost.service,
        'pajak kendaraan' => VehicleCost.tax,
        _ => null,
      };
      if (cost != null) {
        applyVehicleCost(veh, cost, d.occurredAt, null);
        await r.upsert(veh);
      }
    }
    if (!mounted) return;
    final odd = oddWarning(context, r, d);
    final now = DateTime.now();
    final budget = budgetWarning(r, d, now);
    final high = odd != null || budget != null
        ? null
        : watchWarning(r, d, now, moneyOf(context).tight);
    final m = moneyOf(context);
    final autoText = auto.isEmpty
        ? null
        : 'Tersimpan. Disisihkan ${auto.map((e) => '${m.tight(e.$2)} ke ${e.$1.name}').join(', ')}';
    final warn = odd ?? budget ?? high;
    if (again && isNew) {
      // Simpan & catat lagi: kosongkan jumlah dan catatan, pertahankan jenis,
      // kategori, akun, buku, dan tanggal supaya transaksi berikutnya cepat.
      final prev = d;
      setState(() {
        d = Txn(
          id: newId(),
          bookId: prev.bookId,
          kind: prev.kind,
          amount: 0,
          categoryId: prev.categoryId,
          accountId: prev.accountId,
          toAccountId: prev.toAccountId,
          occurredAt: prev.occurredAt,
        );
        expr = '';
        memo.clear();
        savedCount++;
        _done = false;
      });
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(
            warn ??
                autoText ??
                'Tersimpan ($savedCount). Lanjut catat berikutnya.',
          ),
        ),
      );
      return;
    }
    nav.pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(warn ?? autoText ?? (isNew ? 'Tersimpan' : 'Diperbarui')),
        action: warn == null && auto.isNotEmpty
            ? SnackBarAction(
                label: 'Batalkan',
                onPressed: () => undoAutoSave(r, d, auto),
              )
            : isNew && odd == twinWarning
            ? SnackBarAction(
                label: 'Hapus yang baru',
                onPressed: () {
                  if (nav.mounted) deleteTxnWithUndo(nav.context, d);
                },
              )
            : high != null
            ? SnackBarAction(
                label: 'Saran',
                onPressed: () {
                  if (nav.mounted) openWatch(nav.context);
                },
              )
            : odd == null
            ? null
            : SnackBarAction(
                label: 'Periksa',
                onPressed: () {
                  if (nav.mounted) openGuard(nav.context);
                },
              ),
      ),
    );
  }

  int savedCount = 0;

  Future<void> delete() async {
    final nav = Navigator.of(context);
    final ok = await confirmDeleteTxn(context, widget.existing!);
    if (!ok) return;
    _done = true;
    nav.pop();
  }

  KeyEventResult onKey(FocusNode n, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    // Jangan menangkap ketikan saat kolom teks (catatan, cari kategori) sedang
    // fokus: Backspace/Delete/angka harus mengubah teksnya, bukan jumlah.
    // Fokus kolom teks ada di node milik EditableText (anak dari widget itu),
    // jadi periksa leluhurnya, bukan hanya widget-nya sendiri.
    final pf = FocusManager.instance.primaryFocus;
    final ctx = pf?.context;
    if (pf != null &&
        pf != n &&
        ctx != null &&
        (ctx.widget is EditableText ||
            ctx.findAncestorStateOfType<EditableTextState>() != null)) {
      return KeyEventResult.ignored;
    }
    final ch = e.character;
    if (ch != null && RegExp(r'^[0-9]$').hasMatch(ch)) {
      press(ch);
    } else if (e.logicalKey == LogicalKeyboardKey.backspace) {
      press('⌫');
    } else if (ch == '+') {
      press('+');
    } else if (ch == '-') {
      press('−');
    } else if (ch == '*') {
      press('×');
    } else if (ch == '/') {
      press('÷');
    } else if (e.logicalKey == LogicalKeyboardKey.enter ||
        e.logicalKey == LogicalKeyboardKey.numpadEnter) {
      save();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // ---------------------------------------------------------------- aksi opsi

  String _dateLabel(DateTime t) {
    final now = DateTime.now();
    final day = DateTime(t.year, t.month, t.day);
    final today = DateTime(now.year, now.month, now.day);
    final diff = daysBetween(day, today);
    if (diff == 0) return 'Hari ini';
    if (diff == 1) return 'Kemarin';
    return fshort(t);
  }

  void _setDay(DateTime p) => setState(
    () => d.occurredAt = DateTime(
      p.year,
      p.month,
      p.day,
      d.occurredAt.hour,
      d.occurredAt.minute,
    ),
  );

  Future<void> _pickDate() async {
    final p = await showDatePicker(
      context: context,
      initialDate: d.occurredAt,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (p != null) _setDay(p);
  }

  Future<void> _pickTime() async {
    final p = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(d.occurredAt),
    );
    if (p != null) {
      setState(
        () => d.occurredAt = DateTime(
          d.occurredAt.year,
          d.occurredAt.month,
          d.occurredAt.day,
          p.hour,
          p.minute,
        ),
      );
    }
  }

  Future<void> _split() async {
    final total = evalExpression(expr);
    if (total <= 0) {
      return toast(context, 'Isi jumlah dulu, lalu bagi ke beberapa kategori');
    }
    final res = await editSplits(
      context,
      total: total,
      initial: d.splits,
      fallbackCategory: d.categoryId,
    );
    if (res == null || !mounted) return;
    setState(() {
      // Tinggal satu bagian: seluruhnya masuk kategori itu.
      if (res.length == 1) d.categoryId = res.single.categoryId;
      d.splits = res.length < 2 ? [] : res;
    });
  }

  Future<void> _foreign() async {
    final res = await askForeign(
      context,
      code: d.fxCurrency,
      amount: d.fxAmount,
      rate: d.fxAmount == null || d.fxAmount == 0
          ? null
          : evalExpression(expr) / d.fxAmount!,
    );
    if (res == null || !mounted) return;
    if (res.$1.isEmpty) return setState(() => d.setFx(null, null));
    setState(() {
      d.setFx(res.$1, res.$2);
      expr = '${(res.$2 * res.$3).round()}';
    });
  }

  Future<void> _newCategory({String? parentId}) async {
    final c = await showPanel<Category>(
      context,
      (_) => CategoryEditor(kind: d.kind, parentId: parentId),
    );
    if (c != null && mounted) setState(() => _pickCategory(c.id));
  }

  Future<void> _editCategory(Category c) async {
    await showPanel<Category>(
      context,
      (_) => CategoryEditor(existing: c, kind: d.kind),
    );
    if (mounted) setState(_fixCategory);
  }

  Future<void> _pickBook() async {
    final r = context.repo;
    final v = await choose<String>(context, 'Buku', [
      for (final b in r.books.where((b) => !b.archived || b.id == d.bookId))
        (b.id, b.name),
    ], d.bookId);
    if (v != null) setState(() => d.bookId = v);
  }

  Future<void> _pickVehicle() async {
    final r = context.repo;
    final v = await choose<String>(context, 'Kendaraan', [
      ('', 'Tidak terkait'),
      for (final o in vehicleOptions(r)) (o.$1, o.$2),
    ], d.vehicleId ?? '');
    if (v != null) setState(() => d.vehicleId = v.isEmpty ? null : v);
  }

  Future<void> _reimburse() async {
    final a = await askReimbursePayer(
      context,
      from: d.reimburseFrom,
      active: d.reimburse > 0,
      // Uangnya sudah (sebagian) masuk: jangan bisa dilepas, supaya
      // penggantian yang sudah dicatat tidak hilang.
      locked:
          d.reimburse == 2 || context.repo.reimbursementsOf(d.id).isNotEmpty,
    );
    if (a == null || !mounted) return;
    setState(() {
      if (!a.on) {
        d.reimburse = 0;
      } else if (d.reimburse == 0) {
        d.reimburse = 1;
      }
      d.reimburseFrom = a.on ? a.from : null;
    });
  }

  /// Lembar "Lainnya": opsi yang jarang dipakai supaya layar utama tetap ringkas.
  Future<void> _more() async {
    final r = context.repo;
    final book = r.book(d.bookId);
    final veh = r.vehicle(d.vehicleId);
    final exp = d.kind == TxKind.expense;
    final items = <(String, IconData, String, String?, bool)>[
      ('time', PhR.clock, 'Jam', ftime(d.occurredAt), false),
      ('date', PhR.calendarBlank, 'Pilih tanggal', fdate(d.occurredAt), false),
      if (r.books.length > 1) ('book', PhR.notebook, 'Buku', book?.name, false),
      (
        'star',
        PhR.star,
        'Bookmark',
        d.bookmarked ? 'Ditandai' : null,
        d.bookmarked,
      ),
      if (exp)
        (
          'split',
          PhR.arrowsSplit,
          'Bagi ke beberapa kategori',
          d.splits.isEmpty ? null : '${d.splits.length} kategori',
          d.splits.isNotEmpty,
        ),
      if (d.kind != TxKind.transfer)
        (
          'fx',
          PhR.currencyCircleDollar,
          'Mata uang asing',
          d.fxCurrency == null ? null : '${d.fxCurrency} ${d.fxAmount}',
          d.fxCurrency != null,
        ),
      if (exp && r.vehicles.isNotEmpty)
        ('veh', PhR.car, 'Kendaraan', veh?.name, veh != null),
      if (ocrSupported && exp) ('scan', PhR.scan, 'Scan struk', null, false),
    ];
    final a = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: Motion.sheet,
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final it in items)
                ListTile(
                  leading: Icon(
                    it.$5 && it.$1 == 'star' ? PhF.star : it.$2,
                    color: it.$5 ? ctx.c.brand : null,
                  ),
                  title: Text(it.$3),
                  trailing: it.$4 == null
                      ? null
                      : Text(
                          it.$4!,
                          style: TextStyle(
                            color: ctx.c.mute,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                  onTap: () => Navigator.pop(ctx, it.$1),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || a == null) return;
    switch (a) {
      case 'time':
        await _pickTime();
      case 'date':
        await _pickDate();
      case 'book':
        await _pickBook();
      case 'star':
        setState(() => d.bookmarked = !d.bookmarked);
      case 'split':
        await _split();
      case 'fx':
        await _foreign();
      case 'veh':
        await _pickVehicle();
      case 'scan':
        await _scan();
    }
  }

  // ---------------------------------------------------------------- cari kategori

  Widget _searchBox() => TextField(
    controller: catSearch,
    focusNode: catSearchFocus,
    textInputAction: TextInputAction.search,
    onChanged: (v) => setState(() => catQuery = v),
    onSubmitted: (_) {
      final hits = _hits(context.repo);
      if (hits.isNotEmpty) {
        _pickFromSearch(hits.first);
      } else {
        focus.requestFocus();
      }
    },
    style: const TextStyle(fontSize: 14),
    decoration: InputDecoration(
      hintText: 'Cari kategori… (mis. galon, odol, wifi)',
      isDense: true,
      prefixIcon: const Icon(PhR.magnifyingGlass, size: 18),
      suffixIcon: IconButton(
        tooltip: 'Tutup pencarian',
        icon: const Icon(PhB.x, size: 16),
        onPressed: _toggleSearch,
      ),
    ),
  );

  List<Category> _hits(Repository r) => searchCategories(
    r.categoriesOf(d.kind),
    catQuery,
    parentOf: (c) {
      final p = r.category(c.parentId);
      return p == null || p.deleted ? null : p;
    },
  );

  Widget _searchResults(Repository r) {
    final hits = _hits(r).take(12).toList();
    if (hits.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            Text(
              'Kategori "${catQuery.trim()}" belum ada',
              style: TextStyle(color: context.c.mute),
            ),
            const SizedBox(height: 6),
            FilledButton.tonalIcon(
              onPressed: () async {
                final name = catQuery.trim();
                final c = await showPanel<Category>(
                  context,
                  (_) => CategoryEditor(kind: d.kind, initialName: name),
                );
                if (c != null && mounted) _pickFromSearch(c);
              },
              icon: const Icon(PhB.plus, size: 16),
              label: Text('Buat kategori "${catQuery.trim()}"'),
            ),
          ],
        ),
      );
    }
    return Column(
      children: [
        for (final c in hits)
          Builder(
            builder: (context) {
              final p = r.category(c.parentId);
              final isSub = p != null && !p.deleted;
              return ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                leading: IconTile(icon: c.icon, color: c.color, size: 36),
                title: Text(
                  c.name,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: isSub ? Text(p.name) : const Text('Kategori utama'),
                trailing: c.id == d.categoryId
                    ? Icon(PhB.check, size: 18, color: context.c.brand)
                    : null,
                onTap: () => _pickFromSearch(c),
              );
            },
          ),
      ],
    );
  }

  // ---------------------------------------------------------------- tampilan

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final cats = r.rootsOf(d.kind);
    final often = r.frequentCategories(d.kind);
    final selRoot = r.rootId(d.categoryId);
    final root = r.category(selRoot);
    final subRow = showSubs || often.length < 3;
    final chips = subRow ? [?root, ...r.childrenOf(selRoot)] : often;
    final keyboardUp = MediaQuery.viewInsetsOf(context).bottom > 0;
    final acc = r.account(d.accountId);
    final veh = r.vehicle(d.vehicleId);
    final width = MediaQuery.sizeOf(context).width;
    final cols = context.wide ? 5 : (width < 340 ? 3 : 4);

    Widget accountPicker(
      String label,
      String? value,
      ValueChanged<String?> on,
    ) => DropdownButtonFormField<String>(
      isExpanded: true,
      icon: const Icon(PhB.caretDown, size: 16),
      initialValue: r.accounts.any((a) => a.id == value) ? value : null,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final a in r.accounts)
          DropdownMenuItem(
            value: a.id,
            child: Text(a.name, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: on,
    );

    /// Kantong di dompet [a], hanya bila saldonya memang dibagi.
    (IconData, String, VoidCallback)? pocket(
      Account? a,
      String prefix,
      String? id,
      ValueChanged<String?> on,
    ) => a == null || pocketsOf(a).isEmpty
        ? null
        : (
            PhR.wallet,
            '$prefix${pocketIn(a, id)?.name ?? mainPocket}',
            () async {
              final v = await pickPocket(context, 'Kantong ${a.name}', a, id);
              if (v != null && mounted) {
                setState(() => on(v.isEmpty ? null : v));
              }
            },
          );
    final work = d.kind == TxKind.expense
        ? workPrice(r, evalExpression(expr), DateTime.now())
        : null;
    final transfer = d.kind == TxKind.transfer;
    // Di dekat jumlahnya, supaya tidak perlu menggulir melewati kategori.
    final from = transfer
        ? null
        : pocket(
            acc,
            pocketIn(acc, d.pocketId) == null ? '' : 'Kantong ',
            d.pocketId,
            (v) => d.pocketId = v,
          );

    // Penanda opsi yang sedang aktif, supaya terlihat tanpa membuka "Lainnya".
    final active = <(IconData, String, VoidCallback)>[
      if (transfer) ?pocket(acc, 'Dari ', d.pocketId, (v) => d.pocketId = v),
      if (transfer)
        ?pocket(
          r.account(d.toAccountId),
          'Ke ',
          d.toPocketId,
          (v) => d.toPocketId = v,
        ),
      if (r.books.length > 1 && r.book(d.bookId) != null)
        (PhR.notebook, r.book(d.bookId)!.name, _pickBook),
      if (d.splits.isNotEmpty && d.kind == TxKind.expense)
        (PhR.arrowsSplit, 'Split ${d.splits.length} kategori', _split),
      if (d.items.isNotEmpty && d.kind == TxKind.expense)
        (PhR.scan, '${d.items.length} barang', () => _openItems(d.items)),
      if (d.fxCurrency != null && d.kind != TxKind.transfer)
        (PhR.currencyCircleDollar, '${d.fxCurrency} ${d.fxAmount}', _foreign),
      if (veh != null && d.kind == TxKind.expense)
        (PhR.car, veh.name, _pickVehicle),
    ];

    final top = d.kind == TxKind.transfer
        ? Row(
            children: [
              Expanded(
                child: accountPicker(
                  'Dari dompet',
                  d.accountId,
                  (v) => setState(() => d.accountId = v),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: accountPicker(
                  'Ke dompet',
                  d.toAccountId,
                  (v) => setState(() => d.toAccountId = v),
                ),
              ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (searching) ...[_searchBox(), const SizedBox(height: 10)],
              if (catQuery.trim().isNotEmpty)
                _searchResults(r)
              else ...[
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    mainAxisExtent: 96,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: cats.length + 1,
                  itemBuilder: (_, i) {
                    if (i == cats.length) {
                      return _CategoryCard(
                        name: 'Kategori baru',
                        icon: null,
                        color: 0xFF94A3B8,
                        selected: false,
                        onTap: () => _newCategory(),
                      );
                    }
                    final c = cats[i];
                    return _CategoryCard(
                      name: c.name,
                      icon: c.icon,
                      color: c.color,
                      selected: c.id == selRoot,
                      onTap: () {
                        haptic(context);
                        setState(() {
                          _pickCategory(c.id);
                          showSubs = true;
                        });
                      },
                      onLongPress: () => _editCategory(c),
                    );
                  },
                ),
              ],
            ],
          );

    final dateOpt = MenuAnchor(
      builder: (_, ctl, _) => _OptButton(
        icon: PhR.calendarBlank,
        label: _dateLabel(d.occurredAt),
        active: _dateLabel(d.occurredAt) != 'Hari ini',
        onTap: () => ctl.isOpen ? ctl.close() : ctl.open(),
      ),
      menuChildren: [
        MenuItemButton(
          onPressed: () => _setDay(DateTime.now()),
          child: const Text('Hari ini'),
        ),
        MenuItemButton(
          onPressed: () =>
              _setDay(DateTime.now().subtract(const Duration(days: 1))),
          child: const Text('Kemarin'),
        ),
        MenuItemButton(
          onPressed: _pickDate,
          child: const Text('Pilih tanggal…'),
        ),
        MenuItemButton(
          onPressed: _pickTime,
          child: Text('Jam ${ftime(d.occurredAt)}'),
        ),
      ],
    );
    final walletOpt = MenuAnchor(
      builder: (_, ctl, _) => _OptButton(
        icon: PhR.wallet,
        label: acc?.name ?? 'Dompet',
        onTap: () => ctl.isOpen ? ctl.close() : ctl.open(),
      ),
      menuChildren: [
        for (final a in r.accounts)
          MenuItemButton(
            leadingIcon: AccountBadge(a, size: 28),
            trailingIcon: a.id == d.accountId
                ? const Icon(PhB.check, size: 16)
                : null,
            onPressed: () => setState(() {
              d.accountId = a.id;
              _ownWallet = true;
            }),
            child: Text(a.name),
          ),
      ],
    );
    final options = <Widget>[
      dateOpt,
      if (d.kind != TxKind.transfer)
        walletOpt
      else
        _OptButton(
          icon: PhR.notebook,
          label: r.book(d.bookId)?.name ?? 'Buku',
          onTap: _pickBook,
        ),
      if (d.kind == TxKind.expense)
        _OptButton(
          icon: PhR.briefcase,
          label: d.reimburse > 0 && d.reimburseFrom != null
              ? 'Reimburse ${d.reimburseFrom}'
              : 'Reimburse',
          active: d.reimburse > 0,
          onTap: _reimburse,
        )
      else
        _OptButton(
          icon: d.bookmarked ? PhF.star : PhR.star,
          label: 'Bookmark',
          active: d.bookmarked,
          onTap: () => setState(() => d.bookmarked = !d.bookmarked),
        ),
      _OptButton(icon: PhB.dotsThree, label: 'Lainnya', onTap: _more),
    ];

    final header = <Widget>[
      PanelHeader(
        isNew ? 'Catat transaksi' : 'Ubah transaksi',
        trailing: d.kind == TxKind.transfer
            ? null
            : IconButton(
                tooltip: 'Cari kategori',
                isSelected: searching,
                onPressed: _toggleSearch,
                icon: Icon(PhR.magnifyingGlass, color: context.c.mute),
              ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
        child: Segmented<TxKind>(
          segments: const [
            ButtonSegment(value: TxKind.expense, label: Text('Pengeluaran')),
            ButtonSegment(value: TxKind.income, label: Text('Pemasukan')),
            ButtonSegment(value: TxKind.transfer, label: Text('Transfer')),
          ],
          selected: {d.kind},
          onSelectionChanged: (s) => setState(() {
            d.kind = s.first;
            showSubs = false;
            if (d.kind == TxKind.transfer) searching = false;
            catQuery = '';
            catSearch.clear();
            // Kategori pengeluaran tidak berlaku untuk pemasukan.
            if (isNew) _ownCategory = false;
            _fixCategory();
            _usualWallet();
          }),
        ),
      ),
    ];
    final picker = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (offer != null) ...[
          _DraftOffer(
            draft: offer!,
            onUse: () => _useDraft(offer!),
            onDrop: _dropDraft,
          ),
          const SizedBox(height: 10),
        ],
        top,
        if (active.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final a in active)
                ActionChip(
                  avatar: Icon(a.$1, size: 16),
                  label: Text(a.$2),
                  visualDensity: VisualDensity.compact,
                  onPressed: a.$3,
                ),
            ],
          ),
        ],
      ],
    );
    // Subkategori, jumlah + catatan, dan keypad.
    final inputs = <Widget>[
      if (d.kind != TxKind.transfer && root != null) ...[
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final c in chips)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    avatar: Glyph(
                      c.icon,
                      size: 15,
                      color: c.id == d.categoryId
                          ? context.c.ink
                          : toneOf(c.color, dark: context.c.dark),
                    ),
                    label: Text(
                      subRow && c.id == selRoot ? '${c.name} (umum)' : c.name,
                    ),
                    selected: c.id == d.categoryId,
                    showCheckmark: false,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) {
                      haptic(context);
                      setState(() => _pickCategory(c.id));
                    },
                  ),
                ),
              if (subRow)
                ActionChip(
                  avatar: const Icon(PhB.plus, size: 15),
                  label: const Text('Subkategori'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _newCategory(parentId: selRoot),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
      if (from != null) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: ActionChip(
            avatar: Icon(from.$1, size: 16),
            label: Text(from.$2),
            visualDensity: VisualDensity.compact,
            onPressed: from.$3,
          ),
        ),
        const SizedBox(height: 4),
      ],
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Animate(
              key: ValueKey('goyang$shakes'),
              effects: shakes == 0
                  ? const []
                  : [
                      ShakeEffect(
                        duration: 420.ms,
                        hz: 5,
                        offset: const Offset(7, 0),
                      ),
                    ],
              child: Container(
                height: 52,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: context.c.soft,
                  borderRadius: context.look.small,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    if (expr.contains(RegExp(r'[+\-×÷]')))
                      Text(
                        expr,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.c.faint,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      )
                    else if (work != null)
                      Text(
                        work,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: context.c.mute,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '${r.settings.currencySymbol} ',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: context.c.mute,
                                ),
                              ),
                              TextSpan(
                                text: m.num(evalExpression(expr)),
                                style: TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -.5,
                                  color: d.kind == TxKind.income
                                      ? context.c.income
                                      : context.c.ink,
                                ),
                              ),
                            ],
                          ),
                          style: const TextStyle(fontFeatures: moneyFeatures),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SizedBox(
              height: 52,
              child: TextField(
                controller: memo,
                maxLength: 120,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => focus.requestFocus(),
                style: const TextStyle(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Catatan…',
                  counterText: '',
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 16,
                  ),
                  suffixIcon: d.bookmarked
                      ? Icon(PhF.star, size: 16, color: context.c.gold)
                      : null,
                  suffixIconConstraints: const BoxConstraints(minWidth: 28),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _ProofButton(attachment: d.attachment, busy: scanning, onTap: _proof),
        ],
      ),
      if (scanning)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: const LinearProgressIndicator(minHeight: 3),
                ),
                const SizedBox(height: 6),
                Text(
                  scanStep.isEmpty ? 'Membaca struk…' : scanStep,
                  style: TextStyle(fontSize: 13, color: context.c.mute),
                ),
              ],
            ),
          ),
        )
      else if (scanned case final g?)
        ScanSummary(
          guess: g,
          money: moneyOf(context),
          onClose: () => setState(() => scanned = null),
          onMore: _scanMore,
        ),
      if (secret != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              Icon(PhF.shieldWarning, size: 16, color: context.c.gold),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  secretWarning(secret!),
                  style: TextStyle(fontSize: 12, color: context.c.mute),
                ),
              ),
            ],
          ),
        ),
      const SizedBox(height: 8),
      if (!keyboardUp)
        for (final (ri, row) in const [
          ['7', '8', '9', '⌫'],
          ['4', '5', '6', '+'],
          ['1', '2', '3', '−'],
          ['000', '0', '×', '÷'],
        ].indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: SizedBox(
              height: 48,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final k in row) ...[
                    Expanded(child: _Key(k, onTap: () => press(k))),
                    const SizedBox(width: 6),
                  ],
                  Expanded(flex: 2, child: options[ri]),
                ],
              ),
            ),
          ),
    ];
    final actions = Row(
      children: [
        if (!isNew)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
            onPressed: delete,
            icon: Icon(PhR.trash, color: context.c.expense),
            label: const Text('Hapus'),
          )
        else
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 50)),
            onPressed: () => save(again: true),
            icon: const Icon(PhB.plus),
            label: const Text('Catat lagi'),
          ),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
            ),
            onPressed: save,
            icon: const Icon(PhB.check),
            label: const Text('Simpan'),
          ),
        ),
      ],
    );

    // Layar pendek (HP dimiringkan): semuanya tidak muat sekaligus, jadi isinya
    // digulir dengan jumlah di atas kategori. Simpan tetap terlihat, kecuali
    // saat papan ketik menyisakan terlalu sedikit ruang.
    final short = MediaQuery.sizeOf(context).height < 620;
    final pinned = !short || !keyboardUp;

    return Focus(
      focusNode: focus,
      autofocus: true,
      onKeyEvent: onKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!short) ...header,
          Flexible(
            child: SingleChildScrollView(
              padding: short
                  ? EdgeInsets.zero
                  : const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: !short
                  ? picker
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ...header,
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [...inputs, if (!pinned) actions],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                          child: picker,
                        ),
                      ],
                    ),
            ),
          ),
          // Bagian bawah selalu terlihat.
          if (pinned)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              decoration: BoxDecoration(
                color: context.c.surface,
                border: Border(top: BorderSide(color: context.c.line)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!short) ...[...inputs, const SizedBox(height: 2)],
                    actions,
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Kartu kategori berwarna: ikon di atas, nama utuh (sampai 2 baris) di bawah.
class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.name,
    required this.icon,
    required this.color,
    required this.selected,
    required this.onTap,
    this.onLongPress,
  });
  final String name;
  final String? icon;
  final int color;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  @override
  Widget build(BuildContext context) {
    final dark = context.c.dark;
    final tone = toneOf(color, dark: dark);
    final onTone = dark ? const Color(0xFF0B1220) : Colors.white;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? tone : tone.withValues(alpha: dark ? .14 : .09),
        borderRadius: context.look.small,
        child: InkWell(
          borderRadius: context.look.small,
          onTap: onTap,
          onLongPress: onLongPress,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 6),
            child: Column(
              children: [
                SizedBox.square(
                  dimension: 40,
                  child: icon == null
                      ? DecoratedBox(
                          decoration: BoxDecoration(
                            color: tone,
                            borderRadius: BorderRadius.circular(
                              40 * context.look.icon,
                            ),
                          ),
                          child: Icon(PhB.plus, size: 20, color: onTone),
                        )
                      : IconTile(icon: icon!, color: color, size: 40),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.2,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected ? onTone : context.c.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key(this.k, {required this.onTap});
  final String k;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final op = '+−×÷⌫'.contains(k);
    return Material(
      color: op ? context.c.brandSoft : context.c.soft,
      borderRadius: context.look.small,
      child: InkWell(
        borderRadius: context.look.small,
        onTap: onTap,
        child: Center(
          child: k == '⌫'
              ? Icon(
                  PhR.backspace,
                  semanticLabel: 'Hapus',
                  color: context.c.brand,
                )
              : Text(
                  k,
                  style: TextStyle(
                    fontSize: k == '000' ? 18 : 21,
                    fontWeight: FontWeight.w600,
                    color: op ? context.c.brand : context.c.ink,
                  ),
                ),
        ),
      ),
    );
  }
}

/// Tombol opsi di samping keypad (tanggal, dompet, reimburse, lainnya).
class _OptButton extends StatelessWidget {
  const _OptButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  @override
  Widget build(BuildContext context) => Material(
    color: active ? context.c.brand : context.c.soft,
    borderRadius: context.look.small,
    child: InkWell(
      borderRadius: context.look.small,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: active ? context.c.onBrand : context.c.brand,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.15,
                  fontWeight: FontWeight.w600,
                  color: active ? context.c.onBrand : context.c.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Bukti transaksi (struk, nota, tangkapan layar transfer). Selalu terlihat di
/// samping catatan, dan berubah menjadi fotonya begitu dilampirkan.
class _ProofButton extends StatelessWidget {
  const _ProofButton({
    required this.attachment,
    required this.busy,
    required this.onTap,
  });
  final String? attachment;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final a = attachment;
    final label = a == null ? 'Tambah bukti transaksi' : 'Bukti terlampir';
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        onTap: busy ? null : onTap,
        child: SizedBox.square(
          dimension: 52,
          child: Material(
            color: context.c.soft,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: context.look.small,
              side: a == null
                  ? BorderSide.none
                  : BorderSide(color: context.c.brand, width: 2),
            ),
            child: InkWell(
              onTap: busy ? null : onTap,
              child: busy
                  ? const Center(
                      child: SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : a != null
                  ? receiptImage(a)
                  : Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(PhR.camera, size: 20, color: context.c.brand),
                          const SizedBox(height: 2),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Bukti',
                                style: TextStyle(
                                  fontSize: 12,
                                  height: 1.15,
                                  fontWeight: FontWeight.w600,
                                  color: context.c.ink,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tawaran melanjutkan isian yang belum sempat disimpan.
class _DraftOffer extends StatelessWidget {
  const _DraftOffer({
    required this.draft,
    required this.onUse,
    required this.onDrop,
  });
  final TxnDraft draft;
  final VoidCallback onUse, onDrop;

  @override
  Widget build(BuildContext context) {
    final t = draft.txn;
    final what = [
      if (t.amount > 0) moneyOf(context)(t.amount),
      if (t.memo.trim().isNotEmpty) t.memo.trim(),
      if (t.attachment != null) 'foto struk',
    ].join(' · ');
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 4),
      decoration: BoxDecoration(
        color: context.c.brandSoft,
        borderRadius: context.look.small,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Belum disimpan: $what',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: onDrop, child: const Text('Buang')),
              TextButton(onPressed: onUse, child: const Text('Lanjutkan')),
            ],
          ),
        ],
      ),
    );
  }
}
