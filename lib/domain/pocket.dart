/// Kantong: saldo satu dompet yang dibagi-bagi, seperti kantong di Bank Jago
/// atau pocket di bank lain. Uangnya tetap satu dompet, jadi saldo dompet dan
/// kekayaan bersih tidak berubah berapa pun kantongnya.
///
/// Isi kantong = yang dipindahkan ke sana, ditambah uang masuk dan dikurangi
/// uang keluar yang dicatat lewat kantong itu. Sisanya, yang tidak ada di
/// kantong mana pun, adalah kantong utama. Karena itu mengubah atau menghapus
/// catatan langsung membetulkan isi kantongnya, dan menghapus kantong
/// mengembalikan uangnya ke kantong utama.
library;

import '../data/models.dart';
import '../data/repository.dart';

/// Nama uang yang tidak masuk kantong mana pun.
const mainPocket = 'Kantong utama';

/// Jenis dompet yang saldonya bisa dibagi: uang sendiri yang tersimpan.
bool canSplit(Account a) =>
    a.type == AccountType.asset && a.kind != 'investment';

/// Kantong di dompet [a]; kosong bila tidak dibagi.
List<Pocket> pocketsOf(Account? a) =>
    a == null || !canSplit(a) ? const [] : a.pockets;

Pocket? pocketIn(Account? a, String? id) =>
    id == null ? null : pocketsOf(a).where((p) => p.id == id).firstOrNull;

/// Isi tiap kantong di [a]: id kantong → jumlah.
Map<String, int> pocketMoney(Repository r, Account a) {
  final list = pocketsOf(a);
  if (list.isEmpty) return const {};
  final moved = _pocketFlow(r);
  return {for (final p in list) p.id: p.amount + (moved[p.id] ?? 0)};
}

/// Uang masuk dan keluar per kantong, dihitung sekali untuk semua dompet. Id
/// kantong unik, tetapi catatannya bisa sudah dipindah ke dompet lain: yang
/// seperti itu tidak dihitung lagi.
Map<String, int> _pocketFlow(Repository r) => r.memo('kantong', () {
  final home = {
    for (final a in r.accounts)
      for (final p in pocketsOf(a)) p.id: a.id,
  };
  final out = <String, int>{};
  void add(String? pocket, String? account, int v) {
    if (pocket == null || home[pocket] != account) return;
    out[pocket] = (out[pocket] ?? 0) + v;
  }

  for (final t in r.allTxns) {
    add(
      t.pocketId,
      t.accountId,
      t.kind == TxKind.income ? t.amount : -t.amount,
    );
    if (t.kind == TxKind.transfer) add(t.toPocketId, t.toAccountId, t.amount);
  }
  return out;
});

/// Isi kantong utama [a]. Bisa minus bila isi kantong lain melebihi saldo.
int mainMoney(Repository r, Account a) =>
    r.balanceOf(a) - pocketMoney(r, a).values.fold(0, (x, v) => x + v);

/// Isi kantong [id] di [a]; null = kantong utama.
int moneyIn(Repository r, Account a, String? id) =>
    id == null ? mainMoney(r, a) : pocketMoney(r, a)[id] ?? 0;

/// Memindahkan [amount] antar kantong dalam satu dompet; null = kantong utama.
/// Bukan transaksi: saldo dompetnya tidak berubah.
Future<void> movePocket(
  Repository r,
  Account account,
  String? from,
  String? to,
  int amount,
) async {
  if (amount <= 0 || from == to) return;
  final a = r.live(account);
  a.pockets = [
    for (final p in a.pockets)
      p.id == from
          ? p.withAmount(p.amount - amount)
          : p.id == to
          ? p.withAmount(p.amount + amount)
          : p,
  ];
  await r.upsert(a);
}

/// Menyimpan kantong [p] (baru atau diubah) dengan isi [money] sekarang.
/// Selisihnya diambil dari atau dikembalikan ke kantong utama.
Future<void> savePocket(
  Repository r,
  Account account,
  Pocket p,
  int money,
) async {
  final a = r.live(account);
  final flow = _pocketFlow(r)[p.id] ?? 0;
  final next = p.withAmount(money - flow);
  final old = a.pockets;
  a.pockets = old.any((x) => x.id == p.id)
      ? [for (final x in old) x.id == p.id ? next : x]
      : [...old, next];
  await r.upsert(a);
}

/// Menghapus kantong [id]. Uangnya kembali ke kantong utama.
Future<void> removePocket(Repository r, Account account, String id) async {
  final a = r.live(account);
  a.pockets = [
    for (final p in a.pockets)
      if (p.id != id) p,
  ];
  await r.upsert(a);
}

/// Keterangan dompet dan kantong untuk rincian catatan: "Bank Jago (Belanja)".
String withPocket(Account? a, String? pocketId) {
  final p = pocketIn(a, pocketId);
  return p == null ? (a?.name ?? '—') : '${a!.name} (${p.name})';
}
