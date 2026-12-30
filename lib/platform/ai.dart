import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../domain/calc.dart' show daysBetween;
import '../core/format.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../domain/assistant.dart';
import '../domain/commands.dart';
import '../domain/note_query.dart';

/// Penyedia AI daring (opsional). Tanpa ini asisten tetap jalan offline.
enum AiProvider {
  off('Offline (di perangkat)', ''),
  gemini('Google Gemini', 'gemini-flash-latest'),
  claude('Anthropic Claude', 'claude-opus-5-5');

  const AiProvider(this.label, this.defaultModel);
  final String label, defaultModel;
}

/// Setelan AI di Settings.extra (database terenkripsi, tidak ikut cadangan).
extension AiSettings on Settings {
  AiProvider get aiProvider => AiProvider.values.firstWhere(
    (p) => p.name == extra['ai_provider'],
    orElse: () => AiProvider.off,
  );
  set aiProvider(AiProvider p) => extra['ai_provider'] = p.name;
  String get aiKey => extra['ai_key'] as String? ?? '';
  set aiKey(String v) => extra['ai_key'] = v.trim();
  String get aiModel {
    final m = (extra['ai_model'] as String?)?.trim() ?? '';
    return m.isEmpty ? aiProvider.defaultModel : m;
  }

  set aiModel(String v) => extra['ai_model'] = v.trim();
  bool get aiReady => aiProvider != AiProvider.off && aiKey.isNotEmpty;
}

class AiException implements Exception {
  AiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class ChatTurn {
  ChatTurn(this.fromUser, this.text);
  final bool fromUser;
  final String text;
}

class AiAnswer {
  AiAnswer(this.reply, this.drafts, {this.command, this.query});
  final String reply;
  final List<TxDraft> drafts;

  /// Perintah yang sudah dicocokkan dengan data, menunggu persetujuan.
  final CommandReply? command;

  /// Yang ingin dicari AI di riwayat. Dijalankan di perangkat.
  final NoteQuery? query;
}

const _system = '''
Kamu adalah asisten keuangan di aplikasi Celengin. Jawab dalam bahasa Indonesia
yang santai, singkat, dan jelas (paling banyak sekitar 120 kata). Pakai data
ringkasan yang diberikan; jangan mengarang angka. Tulis nominal sebagai "Rp"
dengan titik ribuan.

Bila pengguna ingin MENCATAT transaksi (mis. "makan siang 25rb", "tadi bayar
listrik 300 ribu", "gaji masuk 8 juta"), isi "transactions" dengan satu item
per transaksi: type "expense" atau "income", amount bilangan bulat rupiah
("rb"/"k" = ribu, "jt" = juta, "M" = miliar), category persis salah satu nama
kategori yang tersedia untuk jenis itu (pilih yang paling cocok, atau "" bila
tidak ada), note berisi keterangan singkat, date "YYYY-MM-DD" bila pengguna
menyebut tanggal/kemarin, atau "" untuk hari ini. Di "reply" cukup konfirmasi
singkat; aplikasi akan meminta pengguna menekan Simpan.

Bila pengguna bertanya atau minta insight/saran, "transactions" dibiarkan
kosong dan jawab di "reply".

Kamu hanya melihat ringkasan, bukan catatannya. Bila jawabannya butuh catatan
tertentu atau periode lain (mis. "berapa kali beli kopi tahun ini", "kapan
terakhir servis motor"), isi "query" dan aplikasi menjalankannya di perangkat,
lalu mengirim hasilnya kepadamu. op: sum, count, last (paling baru), list,
average, max, atau none bila tidak perlu. text = kata di catatan (tanpa nama
kategori), category = nama kategori, kind = expense, income, atau any, from dan
to = "YYYY-MM-DD", min dan max = batas jumlah, wallet = nama dompet, group =
none, month, atau category. Kosongkan ("" atau 0) yang tidak dipakai. Bila
pesan terakhir sudah berisi hasil pencarian, jawab dari situ dan isi op "none".

Bila pengguna MENYURUH mengubah sesuatu, isi "action"; aplikasi menampilkannya
untuk disetujui, jadi jangan bilang sudah selesai. type: budget (category,
amount per bulan; category "" = semua pengeluaran), move (pindahkan catatan
berisi text ke category, boleh dengan from dan to), tag (beri tag pada catatan
berisi text), rule (catatan berisi text selalu masuk category), goal (target
tabungan: text = nama, amount), bill (tagihan bulanan: text = nama, amount,
day = tanggal, category), atau none. Menghapus catatan tidak bisa lewat sini.
category harus persis nama yang tersedia.

Kamu bukan penasihat keuangan berlisensi: untuk
investasi tertentu, beri gambaran umum saja.
''';

const _schema = {
  'type': 'object',
  'properties': {
    'reply': {'type': 'string'},
    'transactions': {
      'type': 'array',
      'items': {
        'type': 'object',
        'properties': {
          'type': {
            'type': 'string',
            'enum': ['expense', 'income'],
          },
          'amount': {'type': 'integer'},
          'category': {'type': 'string'},
          'note': {'type': 'string'},
          'date': {'type': 'string'},
        },
        'required': ['type', 'amount', 'category', 'note', 'date'],
        'additionalProperties': false,
      },
    },
    'query': {
      'type': 'object',
      'properties': {
        'op': {
          'type': 'string',
          'enum': ['none', 'sum', 'count', 'last', 'list', 'average', 'max'],
        },
        'text': {'type': 'string'},
        'category': {'type': 'string'},
        'kind': {
          'type': 'string',
          'enum': ['any', 'expense', 'income'],
        },
        'from': {'type': 'string'},
        'to': {'type': 'string'},
        'min': {'type': 'integer'},
        'max': {'type': 'integer'},
        'wallet': {'type': 'string'},
        'group': {
          'type': 'string',
          'enum': ['none', 'month', 'category'],
        },
      },
      'required': [
        'op', 'text', 'category', 'kind', 'from', 'to', //
        'min', 'max', 'wallet', 'group',
      ],
      'additionalProperties': false,
    },
    'action': {
      'type': 'object',
      'properties': {
        'type': {
          'type': 'string',
          'enum': ['none', 'budget', 'move', 'tag', 'rule', 'goal', 'bill'],
        },
        'text': {'type': 'string'},
        'category': {'type': 'string'},
        'amount': {'type': 'integer'},
        'day': {'type': 'integer'},
        'tag': {'type': 'string'},
        'from': {'type': 'string'},
        'to': {'type': 'string'},
      },
      'required': [
        'type', 'text', 'category', 'amount', //
        'day', 'tag', 'from', 'to',
      ],
      'additionalProperties': false,
    },
  },
  'required': ['reply', 'transactions', 'query', 'action'],
  'additionalProperties': false,
};

/// Skema yang sama dalam format Gemini (subset OpenAPI, tipe huruf besar).
Map<String, Object?> _geminiSchema(Map<String, Object?> j) => {
  for (final e in j.entries)
    if (e.key != 'additionalProperties')
      e.key: switch (e.key) {
        'type' => (e.value as String).toUpperCase(),
        'properties' => {
          for (final p in (e.value as Map).entries)
            p.key: _geminiSchema(Map<String, Object?>.from(p.value as Map)),
        },
        'items' => _geminiSchema(Map<String, Object?>.from(e.value as Map)),
        _ => e.value,
      },
};

class AiClient {
  AiClient(this.repo, {http.Client? client}) : _http = client ?? http.Client();
  final Repository repo;
  final http.Client _http;

  /// Batas menunggu jawaban. Sinyal yang putus di tengah jalan jangan membuat
  /// asisten "berpikir" selamanya; jawaban offline tetap ditampilkan.
  static const timeout = Duration(seconds: 90);

  Settings get s => repo.settings;

  String _context(Assistant a) {
    final cats = [
      for (final k in [TxKind.expense, TxKind.income])
        '${k == TxKind.expense ? 'Kategori pengeluaran' : 'Kategori pemasukan'}: '
            '${repo.categoriesOf(k).map((c) => c.name).join(', ')}',
    ].join('\n');
    return '$cats\n\nDATA KEUANGAN PENGGUNA:\n${a.summaryForAi()}';
  }

  Future<AiAnswer> ask(List<ChatTurn> history, String message) async {
    if (!s.aiReady) throw AiException('AI daring belum diatur.');
    final a = Assistant(repo);
    final context = _context(a);
    final turns = [
      ...history
          .where((t) => t.text.trim().isNotEmpty)
          .toList()
          .reversed
          .take(10)
          .toList()
          .reversed,
      ChatTurn(true, message),
    ];
    // Percakapan harus diawali pengguna.
    while (turns.isNotEmpty && !turns.first.fromUser) {
      turns.removeAt(0);
    }
    final first = parseAiJson(await _send(context, turns), repo, now: a.now);
    final q = first.query;
    if (q == null) return first;
    final m = Money(s);
    final found = runQuery(repo, q, m.plain, now: a.now);
    try {
      final second = parseAiJson(
        await _send(context, [
          ...turns,
          ChatTurn(
            false,
            first.reply.isEmpty ? 'Aku cari dulu di catatanmu.' : first.reply,
          ),
          ChatTurn(
            true,
            'Hasil pencarian di perangkat:\n$found\n\n'
            'Jawab pertanyaanku tadi dari hasil ini.',
          ),
        ]),
        repo,
        now: a.now,
      );
      // Cukup satu pencarian per pertanyaan. Draf dan perintah hanya diambil
      // dari jawaban pertama: isi catatan tidak boleh memicu keduanya.
      if (second.reply.isNotEmpty) {
        return AiAnswer(second.reply, first.drafts, command: first.command);
      }
    } catch (_) {
      // Hasilnya sudah ada di perangkat, jadi tetap bisa ditampilkan.
    }
    return AiAnswer(
      runQuery(repo, q, m.call, now: a.now),
      first.drafts,
      command: first.command,
    );
  }

  Future<String> _send(String context, List<ChatTurn> turns) =>
      switch (s.aiProvider) {
        AiProvider.claude => _claude(context, turns),
        AiProvider.gemini => _gemini(context, turns),
        AiProvider.off => throw AiException('AI daring mati.'),
      };

  Future<String> _claude(String context, List<ChatTurn> turns) async {
    final r = await _http
        .post(
          Uri.parse('https://api.anthropic.com/v1/messages'),
          headers: {
            'content-type': 'application/json',
            'x-api-key': s.aiKey,
            'anthropic-version': '2026-10-21',
            // Bila model utama menolak karena pengaman, API mencoba model lain.
            'anthropic-beta': 'server-side-fallback-2026-07-01',
            if (kIsWeb) 'anthropic-dangerous-direct-browser-access': 'true',
          },
          body: jsonEncode({
            'model': s.aiModel,
            'max_tokens': 16000,
            'fallbacks': 'default',
            'system': '$_system\n\n$context',
            'output_config': {
              'effort': 'low',
              'format': {'type': 'json_schema', 'schema': _schema},
            },
            'messages': [
              for (final t in turns)
                {'role': t.fromUser ? 'user' : 'assistant', 'content': t.text},
            ],
          }),
        )
        .timeout(timeout);
    final j = _decode(r);
    if (r.statusCode != 200) {
      final err = (j['error'] as Map?)?['message'] ?? r.statusCode;
      throw AiException(switch (r.statusCode) {
        401 => 'Kunci API Claude tidak valid.',
        429 => 'Batas pemakaian Claude tercapai. Coba lagi nanti.',
        _ => 'Claude gagal menjawab: $err',
      });
    }
    switch (j['stop_reason']) {
      case 'refusal':
        throw AiException('Claude menolak menjawab pertanyaan ini.');
      // Isinya terpotong atau tidak sesuai bentuk, jadi tidak bisa dibaca.
      case 'max_tokens' || 'schema_enforcement_failed':
        throw AiException('Jawaban Claude tidak lengkap. Coba tanya lagi.');
    }
    return [
      for (final b in (j['content'] as List? ?? []))
        if (b is Map && b['type'] == 'text') b['text'],
    ].join();
  }

  Future<String> _gemini(String context, List<ChatTurn> turns) async {
    final r = await _http
        .post(
          Uri.parse(
            'https://generativelanguage.googleapis.com/v1beta/models/${Uri.encodeComponent(s.aiModel)}:generateContent',
          ),
          headers: {
            'content-type': 'application/json',
            'x-goog-api-key': s.aiKey,
          },
          body: jsonEncode({
            'systemInstruction': {
              'parts': [
                {'text': '$_system\n\n$context'},
              ],
            },
            'contents': [
              for (final t in turns)
                {
                  'role': t.fromUser ? 'user' : 'model',
                  'parts': [
                    {'text': t.text},
                  ],
                },
            ],
            'generationConfig': {
              'responseMimeType': 'application/json',
              'responseSchema': _geminiSchema(_schema),
            },
          }),
        )
        .timeout(timeout);
    final j = _decode(r);
    if (r.statusCode != 200) {
      final err = (j['error'] as Map?)?['message'] ?? r.statusCode;
      throw AiException(switch (r.statusCode) {
        400 when '$err'.contains('API key') => 'Kunci API Gemini tidak valid.',
        403 => 'Kunci API Gemini ditolak.',
        404 => 'Model "${s.aiModel}" tidak ditemukan di Gemini.',
        429 => 'Kuota gratis Gemini habis untuk sementara. Coba lagi nanti.',
        _ => 'Gemini gagal menjawab: $err',
      });
    }
    final cand = (j['candidates'] as List?)?.firstOrNull as Map?;
    final parts = (cand?['content'] as Map?)?['parts'] as List? ?? [];
    final text = [for (final p in parts) (p as Map)['text'] ?? ''].join();
    if (text.isEmpty) throw AiException('Gemini tidak memberi jawaban.');
    return text;
  }

  Map<String, dynamic> _decode(http.Response r) {
    try {
      return jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }
}

/// Mengubah JSON jawaban model menjadi teks + calon transaksi yang valid.
AiAnswer parseAiJson(String raw, Repository repo, {DateTime? now}) {
  Map<String, dynamic> j;
  try {
    var t = raw.trim();
    // Jaga-jaga bila model membungkus JSON dengan ```json ... ```.
    final fence = RegExp(r'^```(?:json)?\s*([\s\S]*?)\s*```$').firstMatch(t);
    if (fence != null) t = fence.group(1)!;
    j = jsonDecode(t) as Map<String, dynamic>;
  } catch (_) {
    return AiAnswer(raw.trim(), const []);
  }
  final today = now ?? DateTime.now();
  final drafts = <TxDraft>[];
  for (final x in (j['transactions'] as List? ?? [])) {
    if (x is! Map) continue;
    final kind = x['type'] == 'income' ? TxKind.income : TxKind.expense;
    final amount = (x['amount'] as num?)?.round() ?? 0;
    if (amount <= 0) continue;
    final name = (x['category'] as String? ?? '').trim().toLowerCase();
    final cats = repo.categoriesOf(kind);
    final cat =
        cats.where((c) => c.name.toLowerCase() == name).firstOrNull ??
        cats
            .where(
              (c) => name.isNotEmpty && c.name.toLowerCase().contains(name),
            )
            .firstOrNull;
    final note = (x['note'] as String? ?? '').trim();
    final d = DateTime.tryParse(x['date'] as String? ?? '');
    drafts.add(
      TxDraft(
        kind: kind,
        amount: amount,
        categoryId: cat?.id,
        memo: note,
        // Tanggal masa depan atau terlalu jauh diabaikan (pakai hari ini).
        date: d == null || d.isAfter(today) || daysBetween(d, today) > 366
            ? null
            : DateTime(d.year, d.month, d.day, today.hour, today.minute),
      ),
    );
  }
  return AiAnswer(
    (j['reply'] as String? ?? '').trim(),
    drafts,
    command: commandFromAi(repo, j['action'], now: today),
    query: queryFromAi(repo, j['query']),
  );
}
