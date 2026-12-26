import '../data/business_ops.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../data/seed.dart';

/// Jenis isian yang ditawarkan profil awal.
enum StarterKind { bill, income, budget, category, book }

class StarterItem {
  const StarterItem(
    this.kind,
    this.label, {
    this.category,
    this.amount = 0,
    this.frequency = Frequency.month,
    this.every = 1,
    this.icon = 'dots',
  });
  final StarterKind kind;
  final String label;

  /// Jalur kategori, mis. "Makanan/Nasi & lauk". Beberapa jalur dipisah "|" (untuk anggaran).
  final String? category;
  final int amount;
  final Frequency frequency;
  final int every;
  final String icon;
}

class StarterProfile {
  const StarterProfile(this.key, this.name, this.icon, this.blurb, this.items);
  final String key, name, icon, blurb;
  final List<StarterItem> items;
}

const starterProfiles = [
  StarterProfile(
    'student',
    'Mahasiswa',
    'student',
    'Kos, uang semester, kuota, uang makan',
    [
      StarterItem(
        StarterKind.income,
        'Kiriman orang tua',
        category: 'Kiriman/uang saku',
        amount: 2000000,
      ),
      StarterItem(
        StarterKind.bill,
        'Sewa kos',
        category: 'Rumah/Sewa kos/kontrakan',
        amount: 800000,
      ),
      StarterItem(
        StarterKind.bill,
        'Uang semester (UKT)',
        category: 'Pendidikan/Uang semester',
        amount: 4000000,
        every: 6,
      ),
      StarterItem(
        StarterKind.bill,
        'Paket data',
        category: 'Internet & Pulsa/Paket data',
        amount: 100000,
      ),
      StarterItem(
        StarterKind.budget,
        'Uang makan',
        category: 'Makanan|Kopi',
        amount: 1200000,
      ),
    ],
  ),
  StarterProfile(
    'worker',
    'Pekerja',
    'brief',
    'Gaji bulanan, BPJS, internet, makan & transport',
    [
      StarterItem(
        StarterKind.income,
        'Gaji',
        category: 'Gaji',
        amount: 6000000,
      ),
      StarterItem(
        StarterKind.bill,
        'BPJS Kesehatan',
        category: 'Tagihan/BPJS',
        amount: 150000,
      ),
      StarterItem(
        StarterKind.bill,
        'Internet rumah',
        category: 'Internet & Pulsa/WiFi rumah',
        amount: 330000,
      ),
      StarterItem(
        StarterKind.budget,
        'Makan & kopi',
        category: 'Makanan|Kopi',
        amount: 1500000,
      ),
      StarterItem(
        StarterKind.budget,
        'Transportasi',
        category: 'Transportasi',
        amount: 600000,
      ),
    ],
  ),
  StarterProfile(
    'family',
    'Keluarga',
    'people',
    'Belanja dapur, listrik, PDAM, LPG, SPP anak, arisan',
    [
      StarterItem(
        StarterKind.bill,
        'Token listrik',
        category: 'Listrik',
        amount: 400000,
      ),
      StarterItem(
        StarterKind.bill,
        'PDAM',
        category: 'Tagihan/PDAM',
        amount: 120000,
      ),
      StarterItem(
        StarterKind.bill,
        'Gas LPG',
        category: 'Rumah/Gas LPG',
        amount: 90000,
      ),
      StarterItem(
        StarterKind.bill,
        'SPP anak',
        category: 'Pendidikan/SPP/UKT',
        amount: 500000,
      ),
      StarterItem(
        StarterKind.bill,
        'Arisan',
        category: 'Sosial/Arisan',
        amount: 200000,
      ),
      StarterItem(
        StarterKind.budget,
        'Belanja dapur',
        category: 'Makanan/Bahan masak|Belanja/Kebutuhan harian',
        amount: 3000000,
      ),
      StarterItem(
        StarterKind.budget,
        'Kondangan & sosial',
        category: 'Sosial',
        amount: 300000,
      ),
    ],
  ),
  StarterProfile(
    'driver',
    'Ojol & kurir',
    'ojek',
    'Bensin, servis, paket data, setoran cicilan motor',
    [
      StarterItem(
        StarterKind.budget,
        'Bensin',
        category: 'Transportasi/Bensin',
        amount: 900000,
      ),
      StarterItem(
        StarterKind.budget,
        'Makan di jalan',
        category: 'Makanan|Kopi',
        amount: 900000,
      ),
      StarterItem(
        StarterKind.bill,
        'Paket data',
        category: 'Internet & Pulsa/Paket data',
        amount: 100000,
      ),
      StarterItem(
        StarterKind.bill,
        'Cicilan motor',
        category: 'Cicilan/Cicilan kendaraan',
        amount: 900000,
      ),
      StarterItem(
        StarterKind.bill,
        'Ganti oli',
        category: 'Kendaraan/Ganti oli',
        amount: 60000,
      ),
      StarterItem(
        StarterKind.bill,
        'BPJS Kesehatan',
        category: 'Tagihan/BPJS',
        amount: 35000,
      ),
    ],
  ),
  StarterProfile(
    'freelance',
    'Freelancer',
    'laptop',
    'Penghasilan tidak tetap, langganan aplikasi, BPJS mandiri',
    [
      StarterItem(
        StarterKind.bill,
        'BPJS Kesehatan',
        category: 'Tagihan/BPJS',
        amount: 150000,
      ),
      StarterItem(
        StarterKind.bill,
        'BPJS Ketenagakerjaan',
        category: 'Tagihan/BPJS Ketenagakerjaan',
        amount: 36800,
      ),
      StarterItem(
        StarterKind.bill,
        'Internet rumah',
        category: 'Internet & Pulsa/WiFi rumah',
        amount: 330000,
      ),
      StarterItem(
        StarterKind.bill,
        'Langganan aplikasi kerja',
        category: 'Langganan/Langganan aplikasi',
        amount: 150000,
      ),
      StarterItem(
        StarterKind.budget,
        'Hidup sehari-hari',
        category: 'Makanan|Kopi|Transportasi|Belanja',
        amount: 2500000,
      ),
    ],
  ),
  StarterProfile(
    'business',
    'Usaha',
    'shop',
    'Buku usaha dengan nota, stok, dan laporan laba rugi',
    [
      StarterItem(StarterKind.book, 'Buku "Usaha" terpisah', icon: 'shop'),
      StarterItem(StarterKind.category, 'Bahan baku', icon: 'package'),
      StarterItem(StarterKind.category, 'Ongkir & kemasan', icon: 'package'),
      StarterItem(StarterKind.category, 'Gaji karyawan', icon: 'people'),
      StarterItem(StarterKind.category, 'Iklan & promosi', icon: 'megaphone'),
      StarterItem(
        StarterKind.bill,
        'Sewa tempat usaha',
        category: 'Sewa tempat',
        amount: 1500000,
        icon: 'store',
      ),
    ],
  ),
];

/// Menerapkan butir profil yang dipilih. [amounts] menimpa jumlah bawaan per butir.
/// Mengembalikan jumlah data yang dibuat.
Future<int> applyStarter(
  Repository r,
  StarterProfile p,
  List<StarterItem> picked, {
  Map<StarterItem, int> amounts = const {},
  DateTime? now,
}) async {
  final today = now ?? DateTime.now();
  final out = <Entity>[];
  final made = <String, Category>{};
  var sort = r.allCategories.length;

  /// Mencari kategori menurut jalur; kategori utama yang belum ada dibuat.
  Category find(TxKind k, String path, {String icon = 'dots'}) {
    // Nama kategori utama boleh mengandung "/" (mis. "Kiriman/uang saku").
    final whole = r
        .rootsOf(k)
        .where((c) => c.name.toLowerCase() == path.toLowerCase())
        .firstOrNull;
    if (whole != null) return whole;
    final parts = path.split('/');
    final rootName = parts.first;
    final key = '${k.name}:$rootName'.toLowerCase();
    var root =
        made[key] ??
        r
            .rootsOf(k)
            .where((c) => c.name.toLowerCase() == rootName.toLowerCase())
            .firstOrNull;
    if (root == null) {
      root = Category(
        id: newId(),
        name: rootName,
        icon: icon,
        color: palette[sort % palette.length],
        kind: k,
        sort: sort++,
      );
      made[key] = root;
      out.add(root);
    }
    if (parts.length == 1) return root;
    final subName = parts.sublist(1).join('/').toLowerCase();
    return r
            .childrenOf(root.id)
            .where((c) => c.name.toLowerCase() == subName)
            .firstOrNull ??
        root;
  }

  var book = r.settings.selectedBookId != null
      ? r.book(r.settings.selectedBookId)
      : null;
  book ??= r.activeBooks.firstOrNull;
  final hasBookItem = picked.any((i) => i.kind == StarterKind.book);
  if (hasBookItem) {
    final existing = r.books
        .where((b) => !b.archived && b.name.toLowerCase() == 'usaha')
        .firstOrNull;
    if (existing != null) {
      book = existing..business = true;
      out.add(existing);
    } else {
      book = Book(
        id: newId(),
        name: 'Usaha',
        icon: 'shop',
        color: palette[5],
        sort: r.books.length,
      )..business = true;
      out.add(book);
    }
  }
  final account =
      r.accounts.where((a) => a.kind == 'bank').firstOrNull ??
      r.accounts.firstOrNull;
  final nextMonth = DateTime(today.year, today.month + 1, 1);

  for (final it in picked) {
    final amount = amounts[it] ?? it.amount;
    switch (it.kind) {
      case StarterKind.book:
        break;
      case StarterKind.category:
        find(TxKind.expense, it.label, icon: it.icon);
      case StarterKind.bill || StarterKind.income:
        if (amount <= 0 || book == null) continue;
        final kind = it.kind == StarterKind.income
            ? TxKind.income
            : TxKind.expense;
        final cat = it.category == null
            ? null
            : find(kind, it.category!, icon: it.icon);
        out.add(
          RecurringRule(
            id: newId(),
            bookId: book.id,
            kind: kind,
            amount: amount,
            categoryId: cat?.id,
            accountId: account?.id,
            frequency: it.frequency,
            nextDate: nextMonth,
            memo: it.label,
          )..every = it.every,
        );
      case StarterKind.budget:
        if (amount <= 0) continue;
        final cats = [
          for (final path in (it.category ?? '').split('|'))
            if (path.isNotEmpty) find(TxKind.expense, path),
        ];
        out.add(
          Budget(
            id: newId(),
            name: it.label,
            limit: amount,
            items: cats.length == 1
                ? [BudgetItem(cats.first.id, amount)]
                : [for (final c in cats) BudgetItem(c.id, 0)],
          ),
        );
    }
  }
  if (out.isNotEmpty) await r.upsertAll(out);
  if (hasBookItem) await ensureBusinessCategories(r);
  r.settings.extra['profile'] = p.key;
  await r.saveSettings();
  return out.length;
}
