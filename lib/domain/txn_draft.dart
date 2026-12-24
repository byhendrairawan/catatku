import '../data/models.dart';

/// Isian layar Catat yang belum disimpan. Hanya di perangkat ini: tidak ikut
/// cadangan maupun sinkron.
class TxnDraft {
  TxnDraft(this.txn, this.expr, {this.editId, this.base});
  final Txn txn;

  /// Isi kotak jumlah apa adanya, mis. "25000+3000".
  final String expr;

  /// Catatan yang sedang diubah dan waktu ubahnya; null untuk catatan baru.
  final String? editId, base;

  /// Null bila tidak ada isian yang berarti untuk diingat.
  static TxnDraft? of(Txn now, String expr, Txn? existing) {
    if (existing == null) {
      final empty =
          expr.replaceAll(RegExp('[^1-9]'), '').isEmpty &&
          now.memo.trim().isEmpty &&
          now.attachment == null;
      return empty ? null : TxnDraft(now, expr);
    }
    return TxnDraft(
      now,
      expr,
      editId: existing.id,
      base: existing.updatedAt.toIso8601String(),
    );
  }

  /// Cocok untuk lembar yang membuka [existing]. Draf perubahan gugur bila
  /// catatannya sudah berubah sejak itu, mis. dari perangkat lain.
  bool fits(Txn? existing) =>
      editId == existing?.id &&
      (existing == null || base == existing.updatedAt.toIso8601String());

  Json toJson() => {
    'txn': txn.toJson(),
    'expr': expr,
    'edit': ?editId,
    'base': ?base,
  };

  static TxnDraft? fromJson(Object? j) {
    if (j is! Map) return null;
    try {
      return TxnDraft(
        Txn.fromJson(Json.from(j['txn'] as Map)),
        '${j['expr'] ?? ''}',
        editId: j['edit'] as String?,
        base: j['base'] as String?,
      );
    } catch (_) {
      return null; // dari versi lain: abaikan
    }
  }
}

extension DraftSettings on Settings {
  TxnDraft? get txnDraft => TxnDraft.fromJson(extra['txn_draft']);
  set txnDraft(TxnDraft? v) =>
      v == null ? extra.remove('txn_draft') : extra['txn_draft'] = v.toJson();
}
