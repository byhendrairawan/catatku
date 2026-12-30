/// Catat dengan bicara: ucapan menjadi beberapa calon catatan yang diperiksa
/// dulu sebelum disimpan.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/spoken.dart';
import '../../platform/voice.dart';
import '../widgets/common.dart';
import 'form_parts.dart' show panelBody;
import 'txn_editor.dart';

Future<void> openVoice(BuildContext c) =>
    showPanel(c, (_) => const VoiceSheet());

class VoiceSheet extends StatefulWidget {
  const VoiceSheet({super.key});
  @override
  State<VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<VoiceSheet> {
  final text = TextEditingController();
  final _voice = Voice.instance;
  bool listening = false;
  String? problem;

  /// Tulisan sebelum sesi mendengarkan ini; ucapan baru disambung di
  /// belakangnya.
  String _before = '';

  /// Calon catatan yang sudah pernah disentuh (diubah, dihapus, atau disimpan
  /// sebagian). Ucapan berikutnya menambah, tidak mengganti.
  List<Txn> _kept = [];
  List<Txn> _heard = [];
  List<Txn> get drafts => [..._kept, ..._heard];

  @override
  void dispose() {
    unawaited(_voice.cancel());
    text.dispose();
    super.dispose();
  }

  void _read() => _heard = txnsFromSpeech(context.repo, text.text);

  void _freeze() {
    _kept = drafts;
    _heard = [];
    _before = '';
    text.clear();
  }

  Future<void> _toggle() async {
    if (listening) return _voice.stop();
    haptic(context);
    FocusManager.instance.primaryFocus?.unfocus();
    _before = text.text.trim();
    setState(() {
      listening = true;
      problem = null;
    });
    await _voice.start(
      onText: (s) {
        if (!mounted) return;
        setState(() {
          text.text = [if (_before.isNotEmpty) '$_before,', s].join(' ').trim();
          _read();
        });
      },
      onEnd: () {
        if (mounted) setState(() => listening = false);
      },
      onError: (e) {
        if (!mounted) return;
        setState(
          () => problem = switch (e) {
            VoiceError.denied =>
              'Mikrofon belum diizinkan. Beri izin mikrofon untuk Celengin di '
                  'pengaturan perangkat, lalu coba lagi.',
            VoiceError.missing =>
              'Perangkat ini belum punya pengenal suara bahasa Indonesia. '
                  'Kamu tetap bisa mengetik kalimatnya di bawah.',
            VoiceError.silent =>
              'Belum terdengar apa-apa. Ketuk mikrofon dan coba lagi.',
            VoiceError.offline =>
              'Pengenal suara di perangkat ini butuh internet. Kamu tetap '
                  'bisa mengetik kalimatnya di bawah.',
            VoiceError.other => 'Suaranya tidak terbaca. Coba sekali lagi.',
          },
        );
      },
    );
  }

  void _drop(Txn t) => setState(() {
    _freeze();
    _kept.remove(t);
  });

  Future<void> _edit(Txn t) => openTxnEditor(
    context,
    preset: t,
    // Sudah disimpan dari layar catat: tinggal sisanya.
    onSaved: (_) {
      if (mounted) _drop(t);
    },
  );

  Future<void> _save() => once(this, () async {
    final r = context.repo;
    final list = drafts;
    if (list.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    await r.upsertAll(list);
    if (!mounted) return;
    haptic(context);
    sfx(context, Sfx.coin);
    nav.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            list.length == 1 ? 'Tersimpan' : '${list.length} catatan tersimpan',
          ),
          action: SnackBarAction(
            label: 'Batalkan',
            onPressed: () =>
                r.upsertAll([for (final t in list) r.live(t)..deleted = true]),
          ),
        ),
      );
  });

  @override
  Widget build(BuildContext context) {
    final list = drafts;
    final m = moneyOf(context);
    final total = list.fold(
      0,
      (a, t) => a + (t.kind == TxKind.income ? t.amount : -t.amount),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Catat suara',
          subtitle: 'Sebut beberapa sekaligus, periksa, lalu simpan',
        ),
        panelBody([
          const SizedBox(height: 8),
          Center(
            child: _Mic(on: listening, onTap: () => once(_voice, _toggle)),
          ),
          const SizedBox(height: 10),
          Semantics(
            liveRegion: true,
            child: Text(
              listening
                  ? 'Mendengarkan. Ketuk lagi kalau sudah selesai.'
                  : problem ?? 'Ketuk mikrofon, lalu bicara seperti biasa.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: problem == null || listening
                    ? context.c.mute
                    : context.c.gold,
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: text,
            minLines: 2,
            maxLines: 5,
            readOnly: listening,
            onChanged: (_) => setState(_read),
            decoration: const InputDecoration(
              hintText:
                  'makan siang dua puluh lima ribu pakai GoPay, bensin 50 ribu',
              hintMaxLines: 3,
            ),
          ),
          if (list.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final t in list)
              _Draft(
                key: ValueKey(t.id),
                txn: t,
                onEdit: () => _edit(t),
                onDrop: () => _drop(t),
              ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: listening ? null : _save,
              icon: const Icon(PhB.check, size: 18),
              label: Text(
                list.length == 1
                    ? 'Simpan ${m.tight(total.abs())}'
                    : 'Simpan ${list.length} catatan',
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            'Ucapan diubah menjadi teks oleh pengenal suara perangkatmu, yang '
            'bisa mengirim suaranya ke pembuatnya (mis. Google atau Apple). '
            'Celengin tidak menyimpan rekaman.',
            style: TextStyle(fontSize: 12, color: context.c.mute),
          ),
        ]),
      ],
    );
  }
}

class _Mic extends StatelessWidget {
  const _Mic({required this.on, required this.onTap});
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: on ? 'Selesai bicara' : 'Mulai bicara',
    excludeSemantics: true,
    onTap: onTap,
    child: AnimatedContainer(
      duration: Motion.of(context, Motion.data),
      width: 92,
      height: 92,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? context.c.brand : context.c.brandSoft,
        border: Border.all(
          color: on ? context.c.brandSoft : context.c.line,
          width: on ? 6 : 1,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Center(
            child: Glyph(
              'mic',
              size: 40,
              color: on ? context.c.onBrand : context.c.brand,
            ),
          ),
        ),
      ),
    ),
  );
}

class _Draft extends StatelessWidget {
  const _Draft({
    super.key,
    required this.txn,
    required this.onEdit,
    required this.onDrop,
  });
  final Txn txn;
  final VoidCallback onEdit, onDrop;

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final cat = r.category(txn.categoryId);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onEdit,
      leading: IconTile(
        icon: cat?.icon ?? 'dots',
        color: cat?.color ?? 0xFF868E96,
        size: 40,
      ),
      title: Text(
        txn.memo.isEmpty ? (cat?.name ?? 'Tanpa kategori') : txn.memo,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        [
          cat?.name ?? 'Tanpa kategori',
          r.account(txn.accountId)?.name ?? 'dompet belum dipilih',
          if (!DateUtils.isSameDay(txn.occurredAt, DateTime.now()))
            relDay(txn.occurredAt),
        ].join(' · '),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            moneyOf(context)(
              txn.amount,
              sign: txn.kind == TxKind.income ? '+' : '-',
            ),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              fontFeatures: moneyFeatures,
              color: txn.kind == TxKind.income
                  ? context.c.income
                  : context.c.ink,
            ),
          ),
          IconButton(
            tooltip: 'Buang',
            onPressed: onDrop,
            icon: const Icon(PhB.x, size: 18),
          ),
        ],
      ),
    );
  }
}
