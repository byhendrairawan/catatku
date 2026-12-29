import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/look.dart';
import '../../core/format.dart';
import '../../core/ph.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart' show newId;
import '../../domain/assistant.dart';
import '../../domain/auto_rule.dart';
import '../../domain/commands.dart';
import '../../platform/ai.dart';
import '../widgets/common.dart';
import 'form_parts.dart';

Future<void> openAssistant(BuildContext c, {String? ask}) =>
    showPanel(c, (_) => AssistantSheet(initial: ask), maxWidth: 720);

class _Msg {
  _Msg(
    this.fromUser,
    this.text, {
    this.drafts = const [],
    this.suggestions = const [],
    this.action,
  });
  final AssistantAction? action;

  /// Cara membatalkan [action] yang sudah dijalankan.
  Undo? undo;
  bool busy = false;
  final bool fromUser;
  final String text;
  final List<TxDraft> drafts;
  final List<String> suggestions;
  final saved = <int>{}; // indeks draf yang sudah disimpan
  bool get allSaved => drafts.isNotEmpty && saved.length == drafts.length;
}

class AssistantSheet extends StatefulWidget {
  const AssistantSheet({super.key, this.initial});
  final String? initial;
  @override
  State<AssistantSheet> createState() => _AssistantSheetState();
}

class _AssistantSheetState extends State<AssistantSheet> {
  final input = TextEditingController();
  final scroll = ScrollController();
  final focus = FocusNode();
  final msgs = <_Msg>[];
  bool thinking = false;
  late String? accountId = context.repo.mainAccount?.id;

  @override
  void initState() {
    super.initState();
    final repo = AppScope.read(context);
    final a = Assistant(repo);
    msgs.add(
      _Msg(
        false,
        'Hai! Ketik transaksi seperti chat ("kopi 18rb, parkir 2rb"), tanya '
        'soal keuanganmu, atau suruh aku ("buat anggaran makan 1,5 juta").',
        suggestions: assistantStarters,
      ),
    );
    if (widget.initial != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => send(widget.initial!),
      );
    } else if (repo.txns.isNotEmpty) {
      final first = a.monthlyInsights().first;
      msgs.add(_Msg(false, first));
    }
  }

  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    focus.dispose();
    super.dispose();
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted || !scroll.hasClients) return;
    final end = scroll.position.maxScrollExtent;
    if (MediaQuery.disableAnimationsOf(context)) {
      scroll.jumpTo(end);
    } else {
      scroll.animateTo(end, duration: Motion.base, curve: Motion.curve);
    }
  });

  Future<void> send(String text) async {
    final t = text.trim();
    if (t.isEmpty || thinking) return;
    final r = context.repo;
    final history = [
      for (final m in msgs.skip(1))
        ChatTurn(
          m.fromUser,
          m.action == null ? m.text : '${m.text}\n${m.action!.title}',
        ),
    ];
    setState(() {
      msgs.add(_Msg(true, t));
      input.clear();
    });
    focus.requestFocus();
    _toEnd();
    final local = Assistant(r).answer(t);
    // Perintah yang sudah jelas tidak perlu dikirim ke mana pun.
    if (!r.settings.aiReady || local.action != null) {
      setState(
        () => msgs.add(
          _Msg(
            false,
            local.text,
            drafts: local.drafts,
            suggestions: local.suggestions,
            action: local.action,
          ),
        ),
      );
      _toEnd();
      return;
    }
    setState(() => thinking = true);
    try {
      final ai = await AiClient(r).ask(history, t);
      // Bila AI tidak menemukan transaksi tapi pengurai lokal yakin, pakai itu.
      final drafts = ai.drafts.isNotEmpty ? ai.drafts : local.drafts;
      msgs.add(
        _Msg(
          false,
          // Perintah yang tidak cocok dengan data: alasannya lebih berguna.
          ai.command != null && ai.command!.action == null
              ? ai.command!.text
              : ai.reply.isEmpty
              ? local.text
              : ai.reply,
          drafts: ai.command == null ? drafts : ai.drafts,
          action: ai.command?.action,
        ),
      );
    } on AiException catch (e) {
      msgs.add(
        _Msg(
          false,
          '${local.text}\n\n(AI daring: ${e.message} Jawaban di atas dari mode offline.)',
          drafts: local.drafts,
        ),
      );
    } catch (e) {
      msgs.add(
        _Msg(
          false,
          '${local.text}\n\n(AI daring tidak bisa dihubungi, jawaban dari mode offline.)',
          drafts: local.drafts,
        ),
      );
    }
    if (mounted) setState(() => thinking = false);
    _toEnd();
  }

  Future<void> _act(_Msg m) async {
    if (m.busy) return;
    setState(() => m.busy = true);
    final undo = m.undo;
    try {
      if (undo == null) {
        m.undo = await m.action!.run();
      } else {
        await undo();
        m.undo = null;
      }
      if (!mounted) return;
      haptic(context);
      toast(context, undo == null ? 'Selesai' : 'Dibatalkan');
    } finally {
      m.busy = false;
      if (mounted) setState(() {});
    }
  }

  Widget _action(_Msg m) {
    final c = context.c;
    final a = m.action!;
    final done = m.undo != null;
    return Container(
      constraints: const BoxConstraints(maxWidth: 520),
      margin: const EdgeInsets.only(top: 2, bottom: 6),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: context.look.small,
        border: Border.all(color: c.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  a.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              if (done) ...[
                const SizedBox(width: 8),
                Icon(PhF.checkCircle, color: c.income, size: 22),
              ],
            ],
          ),
          for (final d in a.details)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(d, style: TextStyle(color: c.mute, fontSize: 13)),
            ),
          const SizedBox(height: 10),
          done
              ? OutlinedButton(
                  onPressed: m.busy ? null : () => _act(m),
                  child: const Text('Batalkan'),
                )
              : FilledButton(
                  onPressed: m.busy ? null : () => _act(m),
                  child: const Text('Jalankan'),
                ),
        ],
      ),
    );
  }

  Future<void> save(_Msg m, Iterable<int> which) async {
    final r = context.repo;
    final list = <Txn>[];
    for (final i in which) {
      if (m.saved.contains(i)) continue;
      final d = m.drafts[i];
      list.add(
        Txn(
          id: newId(),
          bookId: r.defaultBookId,
          kind: d.kind,
          amount: d.amount,
          categoryId:
              ruleCategory(r, d.kind, d.memo) ??
              d.categoryId ??
              r.fallbackCategory(d.kind)?.id,
          accountId: accountId,
          occurredAt: d.date ?? DateTime.now(),
          memo: ruleMemo(r, d.kind, d.memo),
        ),
      );
      m.saved.add(i);
    }
    if (list.isEmpty) return;
    await r.upsertAll(list);
    if (!mounted) return;
    haptic(context);
    sfx(context, Sfx.coin);
    setState(() {});
    toast(
      context,
      list.length == 1 ? 'Tersimpan' : '${list.length} catatan tersimpan',
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final c = context.c;
    final s = r.settings;
    final h = MediaQuery.sizeOf(context).height;
    return SizedBox(
      height: h * (context.wide ? .8 : .88),
      child: Column(
        children: [
          PanelHeader(
            'Asisten',
            subtitle: s.aiReady
                ? 'AI daring: ${s.aiProvider.label}'
                : 'Mode offline: data tetap di perangkat',
            trailing: IconButton(
              tooltip: 'Pengaturan AI',
              icon: Icon(PhR.gear, color: c.mute),
              onPressed: () async {
                await showPanel(context, (_) => const AiSettingsSheet());
                if (mounted) setState(() {});
              },
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              itemCount: msgs.length + (thinking ? 1 : 0),
              itemBuilder: (context, i) {
                if (i == msgs.length) {
                  return Padding(
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Sedang berpikir…',
                          style: TextStyle(color: c.mute),
                        ),
                      ],
                    ),
                  );
                }
                return _bubble(msgs[i]);
              },
            ),
          ),
          if (r.accounts.length > 1 &&
              msgs.any((m) => m.drafts.isNotEmpty && !m.allSaved))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                icon: const Icon(PhB.caretDown, size: 16),
                initialValue: accountId,
                isDense: true,
                decoration: const InputDecoration(labelText: 'Catat ke dompet'),
                items: [
                  for (final a in r.accounts)
                    DropdownMenuItem(value: a.id, child: Text(a.name)),
                ],
                onChanged: (v) => setState(() => accountId = v),
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: input,
                      focusNode: focus,
                      autofocus: true,
                      minLines: 1,
                      maxLines: 4,
                      textInputAction: TextInputAction.send,
                      onSubmitted: send,
                      decoration: const InputDecoration(
                        hintText: 'Tulis transaksi atau pertanyaan…',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: 'Kirim',
                    onPressed: thinking ? null : () => send(input.text),
                    icon: const Icon(PhB.arrowUp),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bubble(_Msg m) {
    final c = context.c;
    final r = context.repo;
    final money = moneyOf(context);
    final bubble = Container(
      constraints: const BoxConstraints(maxWidth: 520),
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: m.fromUser ? c.brand : c.soft,
        borderRadius: context.look.card.copyWith(
          bottomRight: m.fromUser ? const Radius.circular(4) : null,
          bottomLeft: m.fromUser ? null : const Radius.circular(4),
        ),
      ),
      child: SelectableText(
        m.text,
        style: TextStyle(color: m.fromUser ? c.onBrand : c.ink, height: 1.35),
      ),
    );
    return Column(
      crossAxisAlignment: m.fromUser
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        bubble,
        if (m.action != null) _action(m),
        if (m.drafts.isNotEmpty)
          Container(
            constraints: const BoxConstraints(maxWidth: 520),
            margin: const EdgeInsets.only(top: 2, bottom: 6),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: context.look.small,
              border: Border.all(color: c.line),
            ),
            child: Column(
              children: [
                for (final (i, d) in m.drafts.indexed)
                  ListTile(
                    dense: true,
                    leading: IconTile(
                      icon: r.category(d.categoryId)?.icon ?? 'dots',
                      color: r.category(d.categoryId)?.color ?? 0xFF868E96,
                      size: 36,
                    ),
                    title: Text(
                      d.memo.isEmpty ? r.catLabel(d.categoryId) : d.memo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${r.catLabel(d.categoryId)}${d.date == null ? '' : ' · ${fdate(d.date!)}'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${d.kind == TxKind.income ? '+' : '−'}${money(d.amount)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontFeatures: moneyFeatures,
                            color: d.kind == TxKind.income ? c.income : c.ink,
                          ),
                        ),
                        const SizedBox(width: 4),
                        m.saved.contains(i)
                            ? Icon(PhF.checkCircle, color: c.income, size: 22)
                            : TextButton(
                                onPressed: () => save(m, [i]),
                                child: const Text('Simpan'),
                              ),
                      ],
                    ),
                  ),
                if (m.drafts.length > 1 && !m.allSaved)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                    child: FilledButton(
                      onPressed: () =>
                          save(m, List.generate(m.drafts.length, (i) => i)),
                      child: const Text('Simpan semua'),
                    ),
                  ),
              ],
            ),
          ),
        if (m.suggestions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final q in m.suggestions)
                  ActionChip(label: Text(q), onPressed: () => send(q)),
              ],
            ),
          ),
      ],
    );
  }
}

// ================================================================ setelan AI

class AiSettingsSheet extends StatefulWidget {
  const AiSettingsSheet({super.key});
  @override
  State<AiSettingsSheet> createState() => _AiSettingsSheetState();
}

class _AiSettingsSheetState extends State<AiSettingsSheet> {
  late final s = AppScope.read(context).settings;
  late AiProvider provider = s.aiProvider;
  late final key = TextEditingController(text: s.aiKey);
  late final model = TextEditingController(
    text: (s.extra['ai_model'] as String?) ?? '',
  );
  bool show = false;

  /// Kunci satu penyedia tidak boleh terkirim ke penyedia lain, jadi kolomnya
  /// dikosongkan. Kembali ke penyedia semula menampilkan setelannya lagi.
  void _use(AiProvider p) => setState(() {
    provider = p;
    final same = p == s.aiProvider;
    key.text = same ? s.aiKey : '';
    model.text = same ? (s.extra['ai_model'] as String?) ?? '' : '';
  });

  @override
  void dispose() {
    key.dispose();
    model.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    s.aiProvider = provider;
    s.aiKey = provider == AiProvider.off ? '' : key.text;
    s.aiModel = provider == AiProvider.off ? '' : model.text;
    await AppScope.read(context).saveSettings();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    final (keyUrl, keyHelp) = switch (provider) {
      AiProvider.gemini => (
        'https://aistudio.google.com/apikey',
        'Kunci gratis dari Google AI Studio. Paket gratis punya batas harian, '
            'dan Google boleh memakai isi percakapan paket gratis untuk '
            'meningkatkan layanannya.',
      ),
      AiProvider.claude => (
        'https://platform.claude.com/settings/keys',
        'Kunci dari Claude Console (berbayar per pemakaian). Tidak dipakai '
            'untuk melatih model.',
      ),
      AiProvider.off => ('', ''),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PanelHeader(
          'Asisten AI',
          subtitle: 'Opsional: jawaban lebih pintar',
        ),
        panelBody([
          Text(
            'Tanpa AI daring, asisten tetap bisa mencatat dan menghitung '
            'insight di perangkat. Bila AI daring aktif, ringkasan keuangan '
            '(total per kategori, saldo, dan anggaran) dikirim ke penyedia '
            'yang dipilih setiap kali Anda bertanya. Bila pertanyaannya butuh '
            'catatan tertentu, pencariannya berjalan di perangkat dan hanya '
            'hasilnya yang dikirim. Catatan yang tampak berisi PIN/kata sandi '
            'tidak ikut dikirim.',
            style: TextStyle(color: c.mute, fontSize: 13),
          ),
          const SizedBox(height: 12),
          for (final p in AiProvider.values)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                provider == p ? PhF.checkCircle : PhR.circle,
                color: provider == p ? c.brand : c.faint,
              ),
              title: Text(p.label),
              subtitle: p == AiProvider.gemini
                  ? const Text('Ada paket gratis')
                  : null,
              onTap: p == provider ? null : () => _use(p),
            ),
          if (provider != AiProvider.off) ...[
            const SizedBox(height: 8),
            TextField(
              controller: key,
              obscureText: !show,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Kunci API',
                suffixIcon: IconButton(
                  tooltip: show ? 'Sembunyikan kunci' : 'Tampilkan kunci',
                  icon: Icon(show ? PhR.eyeSlash : PhR.eye),
                  onPressed: () => setState(() => show = !show),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => launchUrl(
                  Uri.parse(keyUrl),
                  mode: LaunchMode.externalApplication,
                ),
                child: const Text('Dapatkan kunci API'),
              ),
            ),
            Text(keyHelp, style: TextStyle(color: c.mute, fontSize: 12)),
            const SizedBox(height: 8),
            TextField(
              controller: model,
              decoration: InputDecoration(
                labelText: 'Model (opsional)',
                hintText: provider.defaultModel,
              ),
            ),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: provider != AiProvider.off && key.text.trim().isEmpty
                ? null
                : _save,
            child: const Text('Simpan'),
          ),
        ]),
      ],
    );
  }
}
