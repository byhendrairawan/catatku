import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Jarak antar kartu di layar lebar, mendatar dan menurun.
const gridGap = 16.0;

/// Lebar terbesar isi halaman; di atasnya isi berada di tengah.
const pageMax = 1680.0;

/// Tinggi kawat jilid yang menonjol di atas sampul. Kartu di sebelah sampul
/// turun sejauh ini supaya tepi atasnya segaris.
const coverRing = 8.0;

/// Isi halaman layar lebar: di tengah, selebar kisi.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.child, this.max = pageMax});
  final double max;
  final Widget child;
  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: max),
      child: child,
    ),
  );
}

/// Bilah atas layar penuh. Di layar lebar judulnya segaris dengan tepi kiri
/// isi dan tombolnya segaris dengan tepi kanan isi.
class PageBar extends StatelessWidget implements PreferredSizeWidget {
  const PageBar(this.bar, {super.key, this.max = pageMax});
  final AppBar bar;
  final double max;

  /// Letak judul dan tombol terakhir dari tepi [AppBar].
  static const _title = 72.0, _action = 20.0;

  @override
  Size get preferredSize => bar.preferredSize;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final edge = math.max(28.0, (w - max) / 2);
    if (edge <= _title) return bar;
    return ColoredBox(
      color: bar.backgroundColor ?? Colors.transparent,
      child: Padding(
        padding: EdgeInsets.only(left: edge - _title, right: edge - _action),
        child: bar,
      ),
    );
  }
}

/// Kartu berbagai tinggi dalam beberapa kolom sama lebar. Tiap kartu ditaruh
/// supaya semua kolom hampir sama panjang dan kartu yang disebut lebih dulu
/// berada lebih atas. Sisa tinggi yang kecil dibagi ke kartu-kartunya, jadi
/// kaki kolomnya rata.
///
/// Letaknya tidak berubah saat sebuah kartu dibuka atau dilipat; dihitung lagi
/// hanya bila jumlah kartu, jumlah kolom, atau [token] berganti.
class CardGrid extends MultiChildRenderObjectWidget {
  CardGrid({
    super.key,
    required List<Widget> children,
    required this.cols,
    this.gap = gridGap,
    this.drop = 0,
    this.token,
  }) : spans = null,
       even = false,
       super(children: _cells(children));

  /// Satu baris: semua kartu setinggi yang tertinggi. [spans] adalah berapa
  /// kolom yang dipakai tiap kartu.
  CardGrid.row({
    super.key,
    required List<Widget> children,
    required this.cols,
    required List<int> this.spans,
    this.gap = gridGap,
    this.drop = 0,
  }) : token = null,
       even = false,
       assert(spans.length == children.length),
       super(children: _cells(children));

  /// Satu kolom yang mengisi tinggi dari induknya; sisanya dibagi rata, atau
  /// diberikan ke kartu terakhir bila [even] false.
  CardGrid.column({
    super.key,
    required List<Widget> children,
    this.gap = gridGap,
    this.even = false,
  }) : cols = 1,
       spans = null,
       token = null,
       drop = 0,
       super(children: _cells(children));

  static List<Widget> _cells(List<Widget> cards) => [
    for (final k in cards)
      _Cell(key: k.key == null ? null : ValueKey(k.key), child: k),
  ];

  final int cols;
  final double gap;

  /// Jarak turun kartu teratas di kolom selain yang pertama ([coverRing] bila
  /// kartu pertama sebuah sampul).
  final double drop;
  final List<int>? spans;
  final bool even;
  final Object? token;

  @override
  RenderCardGrid createRenderObject(BuildContext context) =>
      RenderCardGrid(cols, gap, drop, spans, even, token);

  @override
  void updateRenderObject(BuildContext context, RenderCardGrid renderObject) {
    final o = renderObject;
    // Halaman disusun ulang di setiap perubahan data; kartunya ditata lagi
    // hanya bila kisinya sendiri berubah. Kartu yang isinya berubah meminta
    // sendiri.
    if (o._cols == cols &&
        o._gap == gap &&
        o._drop == drop &&
        o._even == even &&
        o._token == token &&
        listEquals(o._spans, spans)) {
      return;
    }
    if (o._cols != cols || o._token != token) o._place = null;
    o
      .._cols = cols
      .._gap = gap
      .._drop = drop
      .._spans = spans
      .._even = even
      .._token = token
      ..markNeedsLayout();
  }
}

/// Pembungkus satu kartu yang mengingat tinggi aslinya. Kartu ditata dua kali:
/// setinggi isinya, lalu direntang supaya kaki kolom rata. Dengan ingatan ini,
/// membuka satu kartu tidak menata ulang semua kartu lain dari awal.
class _Cell extends SingleChildRenderObjectWidget {
  const _Cell({super.key, required super.child});
  @override
  _RenderCell createRenderObject(BuildContext context) => _RenderCell();
}

class _RenderCell extends RenderProxyBox {
  double? _height, _width;

  /// Isinya berubah: tingginya perlu diukur lagi.
  @override
  void markNeedsLayout() {
    _height = null;
    super.markNeedsLayout();
  }

  /// Tinggi kartu tanpa direntang.
  double natural(double width) {
    if (_height case final h? when _width == width) return h;
    layout(
      BoxConstraints(minWidth: width, maxWidth: width),
      parentUsesSize: true,
    );
    _width = width;
    return _height = size.height;
  }
}

class _GridData extends ContainerBoxParentData<RenderBox> {}

class RenderCardGrid extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _GridData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _GridData> {
  RenderCardGrid(
    this._cols,
    this._gap,
    this._drop,
    this._spans,
    this._even,
    this._token,
  );
  int _cols;
  double _gap, _drop;
  List<int>? _spans;
  bool _even;
  Object? _token;

  /// Kolom tiap kartu.
  List<int>? _place;

  /// Tambahan tinggi terbanyak per kartu untuk meratakan kaki kolom. Lebih
  /// dari ini kartunya tampak kosong, jadi kolomnya dibiarkan lebih pendek.
  static const _stretch = 48.0;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _GridData) child.parentData = _GridData();
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    assert(width.isFinite);
    final kids = getChildrenAsList();
    // Bilangan bulat, supaya tepi kartu tajam dan semua kolom sama lebar.
    final cw = ((width - _gap * (_cols - 1)) / _cols).floorToDouble();
    double x(int i) =>
        _cols == 1 ? 0 : (i * (width - cw) / (_cols - 1)).roundToDouble();
    double w(int i, int span) =>
        _cols == 1 ? width : x(i + span - 1) + cw - x(i);

    void put(RenderBox k, double w, [double min = 0]) => k.layout(
      BoxConstraints(minWidth: w, maxWidth: w, minHeight: min),
      parentUsesSize: true,
    );
    double high(RenderBox k, double w) => (k as _RenderCell).natural(w);
    void at(RenderBox k, double dx, double dy) =>
        (k.parentData! as _GridData).offset = Offset(dx, dy);

    if (_spans case final spans?) {
      var bottom = constraints.minHeight, col = 0;
      final cells = <(RenderBox, double, double, double, double)>[];
      for (final (i, k) in kids.indexed) {
        final cell = w(col, spans[i]), top = col == 0 ? 0.0 : _drop;
        final h = high(k, cell);
        cells.add((k, x(col), top, cell, h));
        bottom = math.max(bottom, top + h);
        col += spans[i];
      }
      for (final (k, dx, top, cell, h) in cells) {
        put(k, cell, bottom - top > h ? bottom - top : 0);
        at(k, dx, top);
      }
      size = constraints.constrain(Size(width, bottom));
      return;
    }

    final one = w(0, 1);
    final heights = {for (final k in kids) k: high(k, one)};
    if (_place?.length != kids.length) {
      _place = balance(
        [for (final h in heights.values) h + _gap],
        [for (var i = 0; i < _cols; i++) i == 0 ? 0.0 : _drop],
      );
    }
    final place = _place!;
    final columns = [
      for (var i = 0; i < _cols; i++)
        [
          for (final (n, k) in kids.indexed)
            if (place[n] == i) k,
        ],
    ];
    double tall(int i) => columns[i].fold(
      (i == 0 ? 0 : _drop) - _gap,
      (a, k) => a + heights[k]! + _gap,
    );
    final bottom = [
      constraints.minHeight,
      for (var i = 0; i < _cols; i++) tall(i),
    ].reduce(math.max);
    for (final (i, list) in columns.indexed) {
      final rest = bottom - tall(i);
      final fill = rest > 0 && (_cols == 1 || rest <= _stretch * list.length);
      final last = _cols == 1 && !_even;
      var y = i == 0 ? 0.0 : _drop;
      for (final k in list) {
        final more = !fill
            ? 0.0
            : !last
            ? rest / list.length
            : k == list.last
            ? rest
            : 0.0;
        put(k, one, more > 0 ? heights[k]! + more : 0);
        at(k, x(i), y);
        y += k.size.height + _gap;
      }
    }
    size = constraints.constrain(Size(width, bottom));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}

/// Kolom untuk tiap kartu setinggi [heights]; [start] adalah letak awal tiap
/// kolom. Kartu pertama selalu di kolom pertama.
@visibleForTesting
List<int> balance(List<double> heights, List<double> start) {
  final n = heights.length, cols = start.length;
  final ends = [...start];
  final now = List.filled(n, 0);
  // Banyak kartu: cukup kolom terpendek, sesuai urutan.
  if (cols == 1 || n > 9) {
    for (var i = 0; i < n; i++) {
      var c = 0;
      for (var k = 1; k < cols && i > 0; k++) {
        if (ends[k] < ends[c]) c = k;
      }
      now[i] = c;
      ends[c] += heights[i];
    }
    return now;
  }
  var best = double.infinity;
  var pick = now;
  // Kolom terpanjang sependek mungkin, dan kartu penting tidak tenggelam.
  void go(int i, double tall, double sunk) {
    if (tall + sunk >= best) return;
    if (i == n) {
      best = tall + sunk;
      pick = [...now];
      return;
    }
    for (var c = 0; c < (i == 0 ? 1 : cols); c++) {
      final y = ends[c];
      now[i] = c;
      ends[c] = y + heights[i];
      go(i + 1, math.max(tall, ends[c]), sunk + y * .12 * (n - i) / n);
      ends[c] = y;
    }
  }

  go(0, 0, 0);
  return pick;
}
