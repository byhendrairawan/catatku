import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ph.dart';
import '../../core/theme.dart';
import '../../domain/future_value.dart';
import '../../domain/loan.dart' show parseRate;
import '../widgets/common.dart';
import '../widgets/sum_row.dart';
import 'form_parts.dart' show panelBody, parseAmount;
import 'goal_sheets.dart' show GoalEditor;
import 'input_parts.dart' show fmtInput, moneyField;

/// Simulasi masa depan: dana tujuan, dana pensiun, dan hasil nabung rutin.
/// Dengan [have] atau [monthly] terisi, langsung ke hitungan nabung rutin.
Future<void> openFuture(BuildContext c, {int have = 0, int monthly = 0}) =>
    showPanel(c, (_) => FutureSheet(have: have, monthly: monthly));

enum _Mode { goal, pension, save }

class FutureSheet extends StatefulWidget {
  const FutureSheet({super.key, this.have = 0, this.monthly = 0});
  final int have, monthly;
  @override
  State<FutureSheet> createState() => _FutureSheetState();
}

class _FutureSheetState extends State<FutureSheet> {
  late _Mode mode = widget.have > 0 || widget.monthly > 0
      ? _Mode.save
      : _Mode.goal;
  late final money = TextEditingController(text: fmtInput(widget.monthly)),
      start = TextEditingController(text: fmtInput(widget.have));
  final years = TextEditingController(text: '10'),
      span = TextEditingController(text: '20'),
      inflation = TextEditingController(text: '4'),
      yearly = TextEditingController(text: '5');
  late final all = [money, start, years, span, inflation, yearly];

  @override
  void dispose() {
    for (final t in all) {
      t.dispose();
    }
    super.dispose();
  }

  int _years(TextEditingController t) => parseAmount(t.text).clamp(0, 60);
  double _rate(TextEditingController t) => parseRate(t.text).clamp(0, 50);

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    Widget number(
      TextEditingController t,
      String label,
      String suffix, {
      bool whole = false,
    }) => TextField(
      controller: t,
      maxLength: 5,
      keyboardType: TextInputType.numberWithOptions(decimal: !whole),
      // Bulan dan tahun bulat: "1,5" jangan terbaca 15.
      inputFormatters: [
        if (whole) FilteringTextInputFormatter.allow(RegExp(r'^\d*')),
      ],
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        counterText: '',
      ),
    );
    const gap = SizedBox(height: 12);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Simulasi masa depan',
          subtitle: 'Sekolah anak, pensiun, atau nabung rutin',
        ),
        panelBody([
          Segmented<_Mode>(
            segments: const [
              ButtonSegment(value: _Mode.goal, label: Text('Dana tujuan')),
              ButtonSegment(value: _Mode.pension, label: Text('Pensiun')),
              ButtonSegment(value: _Mode.save, label: Text('Nabung')),
            ],
            selected: {mode},
            onSelectionChanged: (v) => setState(() => mode = v.first),
          ),
          gap,
          moneyField(context, money, switch (mode) {
            _Mode.goal => 'Biaya kalau dibayar hari ini',
            _Mode.pension => 'Kebutuhan hidup per bulan saat ini',
            _Mode.save => 'Ditabung per bulan',
          }),
          gap,
          moneyField(context, start, 'Sudah punya (opsional)'),
          gap,
          number(
            years,
            mode == _Mode.pension ? 'Pensiun dalam' : 'Jangka waktu',
            'tahun',
            whole: true,
          ),
          if (mode == _Mode.pension) ...[
            gap,
            number(span, 'Dana dipakai selama', 'tahun', whole: true),
          ],
          if (mode != _Mode.save) ...[
            gap,
            number(inflation, 'Kenaikan harga per tahun', '%'),
          ],
          gap,
          number(yearly, 'Hasil tabungan per tahun', '%'),
          const SizedBox(height: 4),
          Text(
            'Angka persennya contoh. Ganti sesuai perkiraanmu.',
            style: TextStyle(color: c.mute, fontSize: 13),
          ),
          const SizedBox(height: 16),
          ListenableBuilder(
            listenable: Listenable.merge(all),
            builder: (context, _) => _result(context),
          ),
        ]),
      ],
    );
  }

  Widget _result(BuildContext context) {
    final m = moneyOf(context);
    final v = parseAmount(money.text), have = parseAmount(start.text);
    final n = _years(years), k = _years(span);
    final inf = _rate(inflation), hasil = _rate(yearly);
    if (v <= 0 || n <= 0 || (mode == _Mode.pension && k <= 0)) {
      return Text(
        'Isi nominal dan jangka waktunya untuk melihat hasilnya.',
        style: TextStyle(color: context.c.mute),
      );
    }
    if (mode == _Mode.save) {
      final end = grow(have, v, hasil, n * 12);
      final own = have + v * 12 * n;
      return ResultBox(
        label: 'Terkumpul dalam $n tahun',
        value: m(end),
        rows: [
          SumRow('Uang yang kamu setor', m(own)),
          SumRow('Hasil pertumbuhan', m((end - own).clamp(0, end))),
        ],
      );
    }
    final pension = mode == _Mode.pension;
    final need = pension
        ? pensionFund(v, n, k, inf, hasil)
        : futureCost(v, inf, n);
    final per = monthlyFor(need, have, hasil, n * 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResultBox(
          label: per == 0 ? 'Sudah cukup' : 'Sisihkan per bulan',
          value: m(per),
          rows: [
            SumRow('Dana yang dibutuhkan', m(need)),
            if (pension)
              SumRow('Kebutuhan per bulan nanti', m(futureCost(v, inf, n))),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Hanya perkiraan. Hasil tabungan dan kenaikan harga bisa berubah.',
          style: TextStyle(color: context.c.mute, fontSize: 13),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => showPanel(
            context,
            (_) => GoalEditor(
              name: pension ? 'Dana pensiun' : '',
              target: need,
              icon: pension ? 'umbrella' : 'target',
            ),
          ),
          icon: const Icon(PhB.check, size: 18),
          label: const Text('Jadikan target'),
        ),
      ],
    );
  }
}
