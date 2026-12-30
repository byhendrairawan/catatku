import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../domain/recap.dart';
import '../../platform/invoice_pdf.dart' show canShareFiles, sharePng;
import '../widgets/common.dart';

YearRecap _recap(Repository r, int year) {
  final now = DateTime.now();
  return r.memo('recap:$year:${ymd(now)}', () => yearRecap(r, year, now));
}

/// Kilas balik [year]; tanpa tahun dipakai tahun musim ini atau tahun
/// terakhir yang catatannya cukup.
Future<void> openRecap(BuildContext context, {int? year}) async {
  final r = context.repo;
  final now = DateTime.now();
  final y =
      year ??
      [
        ?recapSeason(now),
        now.year,
        now.year - 1,
      ].where((y) => _recap(r, y).ready).firstOrNull;
  if (y == null || !_recap(r, y).ready) {
    toast(context, 'Catatannya belum cukup untuk kilas balik');
    return;
  }
  await Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      transitionDuration: Motion.of(context, Motion.page),
      reverseTransitionDuration: Motion.of(context, Motion.base),
      pageBuilder: (_, _, _) => RecapScreen(year: y),
      transitionsBuilder: (_, a, _, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Motion.curve),
        child: child,
      ),
    ),
  );
}

/// Ajakan melihat kilas balik. Kosong bila catatannya belum cukup.
class RecapBanner extends StatelessWidget {
  const RecapBanner({super.key, required this.year, this.closable = true});
  final int year;
  final bool closable;
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    if (!_recap(r, year).ready) return const SizedBox.shrink();
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          borderRadius: context.look.card,
          gradient: const LinearGradient(colors: [_plum, _berry]),
        ),
        child: InkWell(
          borderRadius: context.look.card,
          onTap: () => openRecap(context, year: year),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
            child: Row(
              children: [
                const Mascot(mood: Mood.celebrate, size: 56),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Kilas balik $year',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                        ),
                      ),
                      const Text(
                        'Lihat cerita uangmu dalam setahun',
                        style: TextStyle(
                          color: Color(0xE6FFFFFF),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                if (closable)
                  IconButton(
                    tooltip: 'Tutup ajakan',
                    icon: const Icon(PhB.x, size: 16, color: Colors.white),
                    onPressed: () {
                      r.settings.recapHidden = year;
                      r.saveSettings();
                    },
                  )
                else
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Icon(PhB.caretRight, size: 16, color: Colors.white),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _plum = Color(0xFF4A1D6B), _berry = Color(0xFF9C2A6E);

/// Warna latar tiap halaman; semuanya cukup gelap untuk teks putih.
const _tones = [
  [_plum, _berry],
  [Color(0xFF0A3D34), Color(0xFF14735F)],
  [Color(0xFF7A2E0E), Color(0xFFB4491A)],
  [Color(0xFF12306B), Color(0xFF2458B8)],
  [Color(0xFF5B1A3A), Color(0xFFB02A53)],
  [Color(0xFF0A2F29), Color(0xFF17806A)],
];

class RecapScreen extends StatefulWidget {
  const RecapScreen({super.key, required this.year});
  final int year;
  @override
  State<RecapScreen> createState() => _RecapScreenState();
}

class _RecapScreenState extends State<RecapScreen> {
  final pages = PageController();
  final shot = GlobalKey();
  int at = 0;
  bool busy = false;

  /// Nominal tidak ikut di gambar kecuali diminta.
  bool showAmounts = false;

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  void go(int i) {
    if (i < 0) return;
    if (i >= _tones.length) {
      Navigator.of(context).maybePop();
      return;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      pages.jumpToPage(i);
    } else {
      pages.animateToPage(i, duration: Motion.page, curve: Motion.curve);
    }
  }

  Future<void> share() async {
    setState(() => busy = true);
    try {
      final box =
          shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await box.toImage(pixelRatio: 3);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      final ok = await sharePng(
        data!.buffer.asUint8List(),
        'kilas-balik-${widget.year}.png',
        'Kilas balik keuanganku ${widget.year} dari Celengin',
      );
      if (ok && !canShareFiles && mounted) toast(context, 'Gambar disimpan');
    } catch (_) {
      if (mounted) toast(context, 'Gambar gagal dibuat, coba lagi');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final x = _recap(r, widget.year);
    final list = [
      _intro(x),
      _flow(x, m),
      _top(x, m, r),
      _month(x, m),
      _habits(x, m, r),
      _finale(x, m, r),
    ];
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => go(at + 1),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => go(at - 1),
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: _tones[at][0],
          body: AnimatedContainer(
            duration: Motion.of(context, Motion.page),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: _tones[at],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Stack(
              children: [
                const Positioned.fill(
                  child: RepaintBoundary(
                    child: CustomPaint(painter: KawungPainter(cell: 72)),
                  ),
                ),
                SafeArea(
                  child: Column(
                    children: [
                      _bar(),
                      Expanded(
                        child: PageView(
                          controller: pages,
                          onPageChanged: (i) => setState(() => at = i),
                          children: [for (final p in list) _page(p)],
                        ),
                      ),
                      _nav(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bar() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            label: 'Halaman ${at + 1} dari ${_tones.length}',
            child: Row(
              children: [
                for (var i = 0; i < _tones.length; i++)
                  Expanded(
                    child: AnimatedContainer(
                      duration: Motion.of(context, Motion.base),
                      height: 4,
                      margin: const EdgeInsets.only(right: 6),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: i <= at ? 1 : .3),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        IconButton(
          tooltip: 'Tutup',
          icon: const Icon(PhB.x, color: Colors.white),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ],
    ),
  );

  Widget _nav() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Row(
          children: [
            if (at > 0) ...[
              IconButton(
                tooltip: 'Sebelumnya',
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: .16),
                  minimumSize: const Size(50, 50),
                ),
                icon: const Icon(PhB.caretLeft, color: Colors.white),
                onPressed: () => go(at - 1),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: _tones[at][0],
                ),
                onPressed: at == _tones.length - 1
                    ? (busy ? null : share)
                    : () => go(at + 1),
                child: Text(
                  at < _tones.length - 1
                      ? 'Lanjut'
                      : (canShareFiles ? 'Bagikan gambar' : 'Simpan gambar'),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// Isi di tengah; bisa digulir bila layarnya pendek atau hurufnya besar.
  Widget _page(Widget child) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 16),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - 32)),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: child,
          ),
        ),
      ),
    ),
  );

  static const _big = TextStyle(
    color: Colors.white,
    fontSize: 40,
    height: 1.12,
    fontWeight: FontWeight.w700,
    letterSpacing: -.8,
    fontFeatures: moneyFeatures,
  );
  static const _head = TextStyle(
    color: Colors.white,
    fontSize: 22,
    height: 1.3,
    fontWeight: FontWeight.w600,
  );
  static const _body = TextStyle(
    color: Color(0xE6FFFFFF),
    fontSize: 16,
    height: 1.5,
  );

  Widget _fit(String s, [TextStyle style = _big]) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(s, style: style),
  );

  Widget _col(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: children,
  );

  Widget _intro(YearRecap x) => _col([
    const Align(
      alignment: Alignment.centerLeft,
      child: Mascot(mood: Mood.wave, size: 150),
    ),
    const SizedBox(height: 24),
    Text('Setahun bersamamu, ${x.year}', style: _head),
    const SizedBox(height: 8),
    _fit('${fmtQty(x.count)} catatan'),
    const SizedBox(height: 12),
    Text(
      'Kamu mencatat di ${x.daysRecorded} hari berbeda.'
      '${x.bestStreak > 2 ? ' Rangkaian terpanjangmu ${x.bestStreak} hari berturut-turut!' : ''}',
      style: _body,
    ),
  ]);

  Widget _flow(YearRecap x, Money m) {
    final plus = x.saved >= 0;
    final diff = x.prevSpent == 0
        ? null
        : ((x.spent - x.prevSpent) / x.prevSpent * 100).round();
    return _col([
      Text(
        plus
            ? 'Uang yang berhasil kamu sisakan'
            : 'Tahun ini pengeluaranmu lebih besar',
        style: _head,
      ),
      const SizedBox(height: 8),
      _fit(m(x.saved.abs())),
      const SizedBox(height: 24),
      _bars('Masuk', x.income, math.max(x.income, x.spent), m),
      const SizedBox(height: 12),
      _bars('Keluar', x.spent, math.max(x.income, x.spent), m),
      const SizedBox(height: 24),
      Text(
        [
          if (plus && x.income > 0)
            'Itu ${(x.savingRate * 100).round()}% dari pemasukanmu.',
          if (!plus) 'Tidak apa-apa, kamu sudah tahu angkanya.',
          if (diff != null && diff != 0)
            'Belanjamu ${diff > 0 ? 'naik' : 'turun'} ${diff.abs()}% dari ${x.year - 1}.',
        ].join(' '),
        style: _body,
      ),
    ]);
  }

  Widget _bars(String label, int v, int max, Money m, {String? value}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _body.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                value ?? m(v),
                style: _body.copyWith(
                  fontWeight: FontWeight.w600,
                  fontFeatures: moneyFeatures,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LayoutBuilder(
            builder: (context, box) => Container(
              height: 12,
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .16),
                borderRadius: context.look.small,
              ),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: max == 0 ? 0 : v / max),
                duration: Motion.of(context, const Duration(milliseconds: 900)),
                curve: Curves.easeOutCubic,
                builder: (_, t, _) => Container(
                  width: box.maxWidth * t,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: context.look.small,
                  ),
                ),
              ),
            ),
          ),
        ],
      );

  Widget _top(YearRecap x, Money m, Repository r) {
    final max = x.topCategories.firstOrNull?.$2 ?? 1;
    return _col([
      const Text('Paling banyak kamu pakai untuk', style: _head),
      const SizedBox(height: 8),
      _fit(r.category(x.topCategories.firstOrNull?.$1)?.name ?? 'Lain-lain'),
      const SizedBox(height: 24),
      for (final (id, v) in x.topCategories) ...[
        Row(
          children: [
            IconTile(
              icon: r.category(id)?.icon ?? 'dots',
              color: r.category(id)?.color ?? 0xFF94A3B8,
              size: 44,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _bars(r.category(id)?.name ?? 'Lain-lain', v, max, m),
            ),
          ],
        ),
        const SizedBox(height: 16),
      ],
    ]);
  }

  Widget _month(YearRecap x, Money m) {
    final k = x.priciestMonth;
    final max = math.max(1, x.monthly[k]);
    return _col([
      const Text('Bulan paling boros', style: _head),
      const SizedBox(height: 8),
      _fit(bulanPanjang[k]),
      const SizedBox(height: 28),
      SizedBox(
        height: 150,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 12; i++)
              Expanded(
                child: Semantics(
                  label: '${bulanPanjang[i]}: ${m.tight(x.monthly[i])}',
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        height: 4 + 116 * x.monthly[i] / max,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(
                            alpha: i == k ? 1 : .35,
                          ),
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ),
                      const SizedBox(height: 6),
                      ExcludeSemantics(
                        child: Text(
                          bulan[i][0],
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            color: Colors.white.withValues(
                              alpha: i == k ? 1 : .8,
                            ),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      Text(
        'Pengeluaranmu ${m.tight(x.monthly[k])} di bulan itu.',
        style: _body,
      ),
    ]);
  }

  Widget _habits(YearRecap x, Money m, Repository r) {
    Widget fact(String label, String value, String note) => Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .12),
        borderRadius: context.look.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: _body.copyWith(fontSize: 14)),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: _head,
          ),
          Text(note, style: _body.copyWith(fontSize: 14)),
        ],
      ),
    );
    final b = x.biggest;
    return _col([
      const Text('Kebiasaan kecilmu', style: _head),
      const SizedBox(height: 20),
      if (x.favorite != null)
        fact(
          'Paling sering dicatat',
          x.favorite!,
          '${x.favoriteCount} kali, total ${m.tight(x.favoriteTotal)}',
        ),
      if (b != null)
        fact(
          'Pengeluaran terbesar',
          m(b.amount),
          '${b.memo.isNotEmpty ? b.memo : (r.category(b.categoryId)?.name ?? 'Tanpa kategori')}, ${fdate(b.occurredAt)}',
        ),
      fact(
        'Hari tanpa belanja',
        '${x.freeDays} hari',
        x.freeDays > 30
            ? 'Hebat, dompetmu sering istirahat'
            : 'Tahun depan bisa ditambah',
      ),
    ]);
  }

  Widget _finale(YearRecap x, Money m, Repository r) {
    final top = [
      for (final (id, v) in x.topCategories)
        (r.category(id)?.name ?? 'Lain-lain', v),
    ];
    String share(int v) => fmtPercent(x.spent == 0 ? 0 : v / x.spent);
    final card = RepaintBoundary(
      key: shot,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [_plum, _berry],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: CustomPaint(
            painter: const KawungPainter(strength: 1.6),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const BrandMark(size: 32),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Kilas balik ${x.year}',
                          style: _head.copyWith(fontSize: 18),
                        ),
                      ),
                      const Mascot(mood: Mood.celebrate, size: 60),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${fmtQty(x.count)} catatan di ${x.daysRecorded} hari',
                    style: _body,
                  ),
                  Text(
                    x.saved >= 0
                        ? 'Menyisakan ${showAmounts ? m(x.saved) : '${(x.savingRate * 100).round()}% pemasukan'}'
                        : 'Bulan terhemat berikutnya menanti',
                    style: _body,
                  ),
                  Text('${x.freeDays} hari tanpa belanja', style: _body),
                  const SizedBox(height: 16),
                  for (final (name, v) in top) ...[
                    _bars(
                      name,
                      v,
                      top.first.$2,
                      m,
                      value: showAmounts ? m(v) : share(v),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return _col([
      const Text('Simpan atau bagikan', style: _head),
      const SizedBox(height: 16),
      card,
      const SizedBox(height: 4),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text(
          'Tampilkan nominal',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
        ),
        subtitle: const Text(
          'Mati berarti gambar hanya memuat persentase',
          style: TextStyle(color: Color(0xE6FFFFFF), fontSize: 13),
        ),
        activeThumbColor: _tones.last[0],
        activeTrackColor: Colors.white,
        value: showAmounts,
        onChanged: (v) => setState(() => showAmounts = v),
      ),
    ]);
  }
}
