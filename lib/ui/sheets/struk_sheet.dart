import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../domain/calc.dart';
import '../../domain/month_receipt.dart';
import '../../platform/invoice_pdf.dart' show canShareFiles, sharePng;
import '../widgets/common.dart';
import 'managers.dart' show panelBody;

/// Struk bulanan: belanja sebulan dicetak seperti struk kasir, bisa dibagikan.
Future<void> openStruk(BuildContext c) =>
    showPanel(c, maxWidth: 480, (_) => const StrukSheet());

class StrukSheet extends StatefulWidget {
  const StrukSheet({super.key});
  @override
  State<StrukSheet> createState() => _StrukSheetState();
}

class _StrukSheetState extends State<StrukSheet> {
  final shot = GlobalKey();
  int off = 0;
  bool busy = false;
  late bool amounts = !AppScope.read(context).settings.hideAmounts;

  Future<void> share(String month) async {
    setState(() => busy = true);
    try {
      final box =
          shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await box.toImage(pixelRatio: 3);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      final ok = await sharePng(
        data!.buffer.asUint8List(),
        'struk-${month.toLowerCase().replaceAll(' ', '-')}.png',
        'Struk belanjaku $month dari Catatku',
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
    final s = r.settings;
    final range = periodRange(
      PeriodType.month,
      off,
      DateTime.now(),
      monthStart: s.monthStart,
      weekStart: s.weekStart,
    );
    final x = monthReceipt(r, range);
    final month = '${bulanPanjang[range.start.month - 1]} ${range.start.year}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Struk bulanan',
          subtitle: 'Belanja sebulan dalam satu struk',
        ),
        panelBody([
          Row(
            children: [
              IconButton(
                tooltip: 'Bulan sebelumnya',
                icon: const Icon(PhB.caretLeft, size: 18),
                onPressed: () => setState(() => off--),
              ),
              Expanded(
                child: Text(
                  month,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Bulan berikutnya',
                icon: const Icon(PhB.caretRight, size: 18),
                onPressed: off >= 0 ? null : () => setState(() => off++),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (x.isEmpty)
            EmptyState(
              icon: 'receipt',
              mood: Mood.sleep,
              title: 'Struknya masih kosong',
              subtitle: 'Belum ada catatan di $month',
            )
          else ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: RepaintBoundary(
                key: shot,
                child: StrukPoster(x, month: month, amounts: amounts),
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: amounts,
              onChanged: (v) => setState(() => amounts = v),
              title: const Text('Tampilkan nominal'),
              subtitle: const Text(
                'Matikan supaya hanya persentasenya terlihat',
              ),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: busy ? null : () => share(month),
              icon: const Icon(PhB.image, size: 18),
              label: Text(canShareFiles ? 'Bagikan struk' : 'Simpan gambar'),
            ),
          ],
        ]),
      ],
    );
  }
}

const _ink = Color(0xFF22201C), _soft = Color(0xFF6A655C);

/// Gambar struknya: kertas termal di atas kain batik.
class StrukPoster extends StatelessWidget {
  const StrukPoster(
    this.x, {
    super.key,
    required this.month,
    required this.amounts,
  });
  final MonthReceipt x;
  final String month;
  final bool amounts;

  String get _verdict {
    if (x.income <= 0) return 'Belum ada uang masuk bulan ini';
    final left = x.change / x.income;
    if (left < 0) return 'Bulan depan kita rem sedikit, ya';
    if (left < .1) return 'Pas-pasan, tapi selamat';
    if (left < .3) return 'Rapi. Sisanya jangan dicari-cari';
    return 'Hemat sekali, Cipi bangga';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final m = moneyOf(context);
    String part(int v, int of) => of <= 0 ? '-' : fmtPercent(v / of);
    String v(int n) => amounts ? m.number(n) : part(n, x.spent);
    const base = TextStyle(
      fontFamily: 'StrukMono',
      fontSize: 13,
      height: 1.5,
      color: _ink,
      fontWeight: FontWeight.w400,
      letterSpacing: 0,
    );
    const strong = TextStyle(fontWeight: FontWeight.w600);

    Widget row(String a, String b, {TextStyle? style}) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            a,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: style,
          ),
        ),
        const SizedBox(width: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 150),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(b, maxLines: 1, style: style),
          ),
        ),
      ],
    );
    const rule = Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: CustomPaint(size: Size(double.infinity, 1), painter: _Dashes()),
    );
    final range =
        '${fshort(x.range.start)} - ${fshort(x.range.end)} ${x.range.end.year}';

    // Ukuran huruf struk tetap: ini gambar untuk dibagikan, bukan teks layar.
    return MediaQuery.withNoTextScaling(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: c.hero,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: CustomPaint(
          painter: const KawungPainter(strength: 1.4),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: CustomPaint(
                  painter: const _Paper(),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
                    child: DefaultTextStyle(
                      style: base,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Center(child: BrandMark(size: 44)),
                          const SizedBox(height: 8),
                          Text(
                            'Catatku',
                            textAlign: TextAlign.center,
                            style: strong.copyWith(fontSize: 18),
                          ),
                          Text('Struk $month', textAlign: TextAlign.center),
                          Text(
                            range,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: _soft, fontSize: 12),
                          ),
                          rule,
                          for (final l in x.lines) ...[
                            row(l.name, v(l.amount)),
                            Text(
                              '  ${l.count} kali',
                              style: const TextStyle(
                                color: _soft,
                                fontSize: 12,
                              ),
                            ),
                          ],
                          if (x.lines.isEmpty) const Text('Tidak ada belanja'),
                          rule,
                          row(
                            'Total belanja',
                            amounts ? m.number(x.spent) : '${x.count} catatan',
                            style: strong.copyWith(fontSize: 15),
                          ),
                          if (amounts) row('Uang masuk', m.number(x.income)),
                          row(
                            x.change < 0 ? 'Nombok' : 'Kembalian',
                            amounts
                                ? m.number(x.change.abs())
                                : '${part(x.change.abs(), x.income)} pemasukan',
                          ),
                          rule,
                          const SizedBox(height: 4),
                          Text(_verdict, textAlign: TextAlign.center),
                          const SizedBox(height: 16),
                          // Batang hanya hiasan dari bulan dan tahun, tidak
                          // memuat nominal.
                          SizedBox(
                            height: 44,
                            child: CustomPaint(
                              painter: _Barcode(
                                x.range.start.year * 100 + x.range.start.month,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Terima kasih sudah mencatat',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: _soft, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kertas struk dengan tepi atas dan bawah bekas sobekan mesin.
class _Paper extends CustomPainter {
  const _Paper();
  @override
  void paint(Canvas canvas, Size size) {
    final n = (size.width / 12).round();
    final w = size.width / n;
    const h = 6.0;
    final p = Path()..moveTo(0, h);
    for (var i = 0; i < n; i++) {
      p
        ..lineTo(w * (i + .5), 0)
        ..lineTo(w * (i + 1), h);
    }
    p.lineTo(size.width, size.height - h);
    for (var i = n; i > 0; i--) {
      p
        ..lineTo(w * (i - .5), size.height)
        ..lineTo(w * (i - 1), size.height - h);
    }
    p.close();
    canvas
      ..drawPath(
        p.shift(const Offset(0, 8)),
        Paint()
          ..color = const Color(0x59000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14),
      )
      ..drawPath(p, Paint()..color = const Color(0xFFFDFBF5));
  }

  @override
  bool shouldRepaint(covariant _Paper o) => false;
}

class _Dashes extends CustomPainter {
  const _Dashes();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = _soft
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, 0), Offset(math.min(x + 4, size.width), 0), p);
    }
  }

  @override
  bool shouldRepaint(covariant _Dashes o) => false;
}

class _Barcode extends CustomPainter {
  const _Barcode(this.seed);
  final int seed;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = _ink;
    var s = seed;
    int next(int n) => (s = (s * 1103 + 12345) % 65521) % n;
    final width = math.min(size.width, 220.0);
    var x = (size.width - width) / 2;
    final end = x + width;
    while (x < end) {
      final bar = 1.0 + next(3), gap = 1.0 + next(3);
      if (x + bar > end) break;
      canvas.drawRect(Rect.fromLTWH(x, 0, bar, size.height), p);
      x += bar + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _Barcode o) => o.seed != seed;
}
