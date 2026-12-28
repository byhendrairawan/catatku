import 'dart:async' show unawaited;
import 'dart:math' show max;

import 'package:material_ui/material_ui.dart';

import '../../core/look.dart';
import '../../core/ph.dart';
import '../../core/icons.dart';
import '../../core/format.dart';
import '../../core/scope.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../domain/calc.dart';
import '../../domain/habits.dart';
import '../../domain/month.dart';
import '../../domain/recap.dart';
import '../../domain/schedule.dart';
import '../../domain/bank_notice.dart';
import '../../platform/notify.dart';
import '../../platform/services.dart' show rescheduleReminders;
import '../sheets/bank_sheet.dart';
import '../sheets/due.dart';
import '../sheets/assistant_sheet.dart';
import '../sheets/extras.dart';
import '../sheets/feature_hub.dart';
import '../sheets/forecast_sheet.dart';
import '../sheets/patungan_sheet.dart';
import '../sheets/cipi_sheet.dart';
import '../sheets/story_sheet.dart';
import '../sheets/struk_sheet.dart';
import 'history_screen.dart';
import 'recap_screen.dart';
import '../sheets/managers.dart';
import '../sheets/plans.dart';
import '../sheets/profile.dart';
import 'business_screen.dart';
import 'home_mosaic.dart';
import '../sheets/txn_editor.dart';
import '../widgets/common.dart';
import '../sheets/game.dart';
import '../sheets/home_layout.dart';
import '../sheets/level_sheet.dart';
import '../shell.dart';
import '../widgets/txn_list.dart';

/// Tab Beranda: ringkasan bulan berjalan, insight, dan catatan terbaru.
class RecordsScreen extends StatelessWidget {
  const RecordsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final r = context.repo;
    final m = moneyOf(context);
    final now = DateTime.now();
    final s = r.settings;
    final range = periodRange(
      PeriodType.month,
      0,
      now,
      monthStart: s.monthStart,
      weekStart: s.weekStart,
    );
    final ins = currentMonthInsight(r, now);
    final pad = context.wide ? 28.0 : 16.0;

    final actions = [
      ('Cepat', 'quick', 0xFFF59F00, () => openQuickEntry(context)),
      if (!s.simple)
        ('Asisten', 'asisten', 0xFF7048E8, () => openAssistant(context)),
      (
        'Transfer',
        'swap',
        0xFF6366F1,
        () => openTxnEditor(context, kind: TxKind.transfer),
      ),
      if (s.simple) ('Target', 'piggy', 0xFF0CA678, () => openGoals(context)),
      if (r.businessBooks.isNotEmpty && !s.simple)
        ('Usaha', 'shop', 0xFF0F5C4D, () => openBusiness(context))
      else
        ('Patungan', 'people', 0xFFE64980, () => openPatungan(context)),
      ('Struk', 'receipt', 0xFF0F5C4D, () => openStruk(context)),
      ('Semua', 'grid', 0xFF64748B, () => openFeatures(context)),
    ];

    // Pengeluaran pribadi 7 hari terakhir (hari ini paling kanan).
    final today = DateTime.utc(now.year, now.month, now.day);
    final week = List.filled(7, 0);
    for (final t in shownBetween(
      r,
      today.subtract(const Duration(days: 6)),
      now,
    )) {
      if (t.kind != TxKind.expense || !t.personal) continue;
      // Tanggal UTC supaya selisih hari tidak meleset saat pergantian DST.
      final d = DateTime.utc(
        t.occurredAt.year,
        t.occurredAt.month,
        t.occurredAt.day,
      );
      final i = 6 - today.difference(d).inDays;
      if (i >= 0 && i < 7) week[i] += t.amount;
    }

    // Di HP sampulnya ringkas supaya catatan terbaru cepat terlihat.
    final slim = !context.wide;
    // Ada jatah yang bisa dibagi: angka utamanya jawaban "boleh belanja berapa
    // hari ini". Tanpa pemasukan atau anggaran, sisa bulan ini.
    final daily = ins.todayQuota > 0;
    final over = daily && ins.todayLeft < 0;
    final budgeted = ins.cap != ins.income;
    final MosaicStat leftover = (
      label: budgeted ? 'Sisa anggaran' : 'Sisa bulan ini',
      value: m(ins.cap - ins.spent),
      icon: 'coins',
      color: 0xFF0CA678,
    );
    final MosaicStat income = (
      label: 'Pemasukan',
      value: m(ins.income),
      icon: 'coins',
      color: 0xFF0CA678,
    );
    final MosaicStat spent = (
      label: 'Pengeluaran',
      value: m(ins.spent),
      icon: 'bag',
      color: 0xFFE5484D,
    );
    final MosaicStat aside = (
      label: ins.setAside > 0 ? 'Disisihkan' : 'Untuk tagihan',
      value: m(ins.reserved + max(0, ins.setAside)),
      icon: 'calcheck',
      color: 0xFF1C7ED6,
    );
    final book = BookChip(onManage: () => openBooks(context));
    final chip = slim && !isBigText(context)
        ? book
        : Align(alignment: Alignment.centerLeft, child: book);
    final hero = daily
        ? HeroCard(
            compact: slim,
            large: true,
            top: chip,
            label: over ? 'Lewat jatah hari ini' : 'Boleh belanja hari ini',
            amount: ins.todayLeft.abs(),
            progress: ins.spentToday / ins.todayQuota,
            progressLabel:
                'Terpakai ${m.tight(ins.spentToday)} dari jatah ${m.tight(ins.todayQuota)}',
            caption: over
                ? Text(
                    ins.tomorrowQuota > 0
                        ? 'Mulai besok jatahnya ${m.tight(ins.tomorrowQuota)} per hari'
                        : 'Sisa uangnya sudah habis untuk periode ini',
                  )
                : null,
          )
        : HeroCard(
            compact: slim,
            large: true,
            top: chip,
            label: 'Sisa bulan ini',
            amount: ins.net,
            progress: ins.income > 0 ? ins.spent / ins.income : null,
            progressLabel: ins.income > 0
                ? '${(ins.spent / ins.income * 100).round()}% pemasukan terpakai, ${ins.daysLeft} hari lagi'
                : '',
            caption: Text(
              ins.net < 0
                  ? 'Pengeluaran melebihi pemasukan bulan ini'
                  : ins.net > 0 && ins.reserved + ins.setAside >= ins.net
                  ? ins.setAside > 0
                        ? 'Sisa uang sudah disisihkan untuk tagihan dan target'
                        : 'Sisa uang sudah terpakai untuk tagihan ${m.tight(ins.reserved)}'
                  : '${ins.daysLeft} hari lagi menuju akhir periode',
            ),
          );
    final mosaic = HomeMosaic(
      hero: hero,
      stats: daily
          ? [leftover, ins.reserved + ins.setAside > 0 ? aside : spent]
          : [income, spent],
      showDue: !s.homeHidden.contains('due'),
    );
    final weekCard = WeekCard(
      values: week,
      labels: [
        for (var i = 6; i >= 0; i--)
          hariPendek[today.subtract(Duration(days: i)).weekday - 1],
      ],
    );

    final big = isBigText(context);
    Widget shortcut((String, String, int, VoidCallback) a) => Expanded(
      child: Pressable(
        onTap: a.$4,
        child: Column(
          children: [
            IconTile(icon: a.$2, color: a.$3, size: 46),
            const SizedBox(height: 8),
            // Enam kolom sempit: label mengecil sedikit, tidak terpotong.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 1),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  a.$1,
                  maxLines: 1,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final quick = AppCard(
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
      // Huruf besar: tiga per baris supaya semua label sama besar.
      child: Column(
        children: [
          for (var i = 0; i < actions.length; i += big ? 3 : 6) ...[
            if (i > 0) const SizedBox(height: 12),
            Row(
              children: [
                for (final a in actions.skip(i).take(big ? 3 : 6)) shortcut(a),
              ],
            ),
          ],
        ],
      ),
    );

    final insight = InsightCard(ins: ins);
    final recent = SectionCard(
      title: 'Transaksi terbaru',
      trailing: LinkButton(
        'Lihat semua',
        onPressed: () => openHistory(context),
      ),
      child: TxnList(
        // Cukup sebagian terbaru; selengkapnya di Riwayat.
        r.txns.where((t) => !t.archived).take(context.twoCol ? 14 : 8).toList(),
      ),
    );
    final bills = UpcomingCard(onMore: () => openBills(context));
    final budgets = SectionCard(
      title: 'Anggaran',
      trailing: LinkButton('Kelola', onPressed: () => openBudgets(context)),
      child: const BudgetList(compact: true),
    );

    final header = Padding(
      padding: EdgeInsets.fromLTRB(pad, context.wide ? 24 : 12, pad - 8, 0),
      child: PageTitle(
        // Judul = periode yang sedang dilihat, bukan sapaan.
        '${(big || MediaQuery.sizeOf(context).width < 380 ? bulan : bulanPanjang)[range.start.month - 1]} ${range.start.year}',
        leading: context.wide ? null : const BrandMark(size: 38),
        actions: [
          if (!s.simple)
            if (streakOf(r) case final st when st.current > 0)
              Tooltip(
                message: st.today
                    ? '${st.current} hari berturut-turut mencatat'
                    : 'Catat hari ini supaya rangkaian ${st.current} hari tidak putus',
                child: InkWell(
                  borderRadius: context.look.card,
                  onTap: () => Shell.goTo(context, 2),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: st.today
                          ? const Color(0xFFF76707).withValues(alpha: .14)
                          : context.c.soft,
                      borderRadius: context.look.card,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          PhF.fire,
                          size: 16,
                          color: st.today
                              ? const Color(0xFFF76707)
                              : context.c.faint,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${st.current}',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: st.today
                                ? const Color(0xFFD9480F)
                                : context.c.mute,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          IconButton(
            tooltip: s.hideAmounts ? 'Tampilkan jumlah' : 'Sembunyikan jumlah',
            onPressed: () {
              s.hideAmounts = !s.hideAmounts;
              r.saveSettings();
            },
            icon: Icon(
              s.hideAmounts ? PhR.eyeSlash : PhR.eye,
              color: context.c.mute,
            ),
          ),
          if (!context.wide)
            IconButton(
              tooltip: 'Pengaturan',
              onPressed: () => Shell.goTo(context, 4),
              icon: Icon(PhR.gearSix, color: context.c.mute),
            ),
        ],
      ),
    );

    // Kartu Beranda mengikuti urutan dan pilihan pengguna (Atur Beranda).
    final hidden = s.homeHidden;
    bool show(String k) => !hidden.contains(k);
    // Bulan yang masih kosong belum punya insight untuk diceritakan.
    final told = ins.spent > 0 || ins.income > 0;
    final cards = <String, Widget>{
      'quick': quick,
      'recent': recent,
      'insight': insight,
      'forecast': const ForecastCard(),
      'bills': bills,
      'budgets': budgets,
      'nospend': const NoSpendCard(),
    };
    final order = [
      for (final k in s.homeOrder)
        if (show(k) &&
            cards.containsKey(k) &&
            (k != 'insight' || told) &&
            (k != 'forecast' || (!s.simple && hasForecast(r))))
          k,
    ];
    final left = [
      for (final k in order)
        if (k == 'recent') k,
    ];
    final right = [
      for (final k in order)
        if (k != 'quick' && k != 'recent') k,
    ];

    final recap = recapSeason(now);
    final level = levelBanner(context, now);
    // Satu ajakan saja sekaligus; data contoh didahulukan.
    final Widget? banner = r.hasSamples
        ? const _SampleBanner()
        : _bankBanner(context) ??
              level ??
              greetingBanner(context, now) ??
              _reminderBanner(context, now) ??
              _paydayBanner(context, now) ??
              worthBanner(context, now) ??
              weekStoryBanner(context, now) ??
              memoryBanner(context, now) ??
              (recap != null && s.recapHidden != recap
                  ? RecapBanner(year: recap)
                  : null);

    Widget spaced(List<Widget> children) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, x) in children.indexed) ...[
          if (i > 0) const SizedBox(height: mosaicGap),
          x,
        ],
      ],
    );

    if (context.twoCol) {
      return ListView(
        key: const PageStorageKey('home'),
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1200),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  header,
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        mosaic,
                        const SizedBox(height: mosaicGap),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 11,
                              child: spaced([
                                if (show('quick'))
                                  FadeIn(delay: 1, child: quick),
                                ?banner,
                                for (final k in left)
                                  FadeIn(delay: 2, child: cards[k]!),
                              ]),
                            ),
                            const SizedBox(width: mosaicGap),
                            Expanded(
                              flex: 10,
                              child: spaced([
                                if (week.any((v) => v != 0))
                                  FadeIn(delay: 1, child: weekCard),
                                for (final (i, k) in right.indexed)
                                  FadeIn(delay: 1 + i ~/ 2, child: cards[k]!),
                              ]),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    // Satu kolom: tiap kartu jadi anak daftar sendiri supaya yang belum
    // terlihat tidak ikut dibangun.
    Widget box(Widget child) => Padding(
      padding: EdgeInsets.symmetric(horizontal: pad),
      child: child,
    );
    return ListView(
      key: const PageStorageKey('home'),
      padding: EdgeInsets.only(bottom: context.wide ? 40 : 112),
      children: [
        header,
        box(mosaic),
        const SizedBox(height: mosaicGap),
        // Ajakan kilas balik menunggu di bawah catatan terbaru; ajakan memulai
        // dari data contoh tetap di atas.
        if (banner != null && (r.hasSamples || !order.contains('recent'))) ...[
          box(banner),
          const SizedBox(height: mosaicGap),
        ],
        for (final (i, k) in order.indexed) ...[
          box(i < 3 ? FadeIn(delay: 1 + i, child: cards[k]!) : cards[k]!),
          const SizedBox(height: mosaicGap),
          if (k == 'recent' && banner != null && !r.hasSamples) ...[
            box(banner),
            const SizedBox(height: mosaicGap),
          ],
        ],
        Center(
          child: TextButton.icon(
            onPressed: () => openHomeLayout(context),
            icon: const Icon(PhR.pencilSimple, size: 16),
            label: const Text('Atur Beranda'),
          ),
        ),
      ],
    );
  }
}

/// Ajakan menyamakan awal bulan dengan tanggal gajian, sekali saja.
/// Menawarkan pengingat harian setelah beberapa catatan pertama, sekali saja.
Widget? _reminderBanner(BuildContext context, DateTime now) {
  final r = context.repo;
  final s = r.settings;
  if (s.remindDaily || !Notifier.supported || Notifier.whileOpenOnly) {
    return null;
  }
  if (s.extra['remind_asked'] == true) return null;
  if ((badgeProgressOf(r)['count100']?.$1 ?? 0) < 3) return null;
  void done() {
    s.extra['remind_asked'] = true;
    r.saveSettings();
  }

  return AskBanner(
    icon: 'bell',
    text:
        'Mau diingatkan mencatat tiap malam? Di hari yang sudah kamu catat, '
        'pengingatnya diam.',
    no: 'Tidak usah',
    yes: 'Ingatkan pukul ${two(s.remindHour)}.00',
    onNo: done,
    onYes: () async {
      final ok = await Notifier.requestPermission();
      if (ok) s.remindDaily = true;
      done();
      unawaited(rescheduleReminders(r));
      if (context.mounted) {
        toast(
          context,
          ok
              ? 'Sampai nanti malam. Jamnya bisa diubah di Pengaturan'
              : 'Izinkan notifikasi Catatku di pengaturan HP',
        );
      }
    },
  );
}

Widget? _paydayBanner(BuildContext context, DateTime now) {
  final r = context.repo;
  final s = r.settings;
  if (s.extra['payday_asked'] == true) return null;
  final day = r.memo('payday:${ymd(now)}', () => paydayPattern(r, now) ?? 0);
  if (day == 0) return null;
  void done(int? start) {
    final old = s.monthStart;
    s.extra['payday_asked'] = true;
    if (start != null) s.monthStart = start;
    r.saveSettings();
    if (start == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Hitungan bulan sekarang mulai tanggal $start'),
        action: SnackBarAction(
          label: 'Batalkan',
          onPressed: () {
            s.monthStart = old;
            r.saveSettings();
          },
        ),
      ),
    );
  }

  return AskBanner(
    icon: 'cal',
    text:
        'Gajimu biasanya masuk sekitar tanggal $day. Mulai hitungan '
        'bulan dari tanggal itu supaya jatah belanja pas dari gajian '
        'ke gajian?',
    no: 'Tidak usah',
    yes: 'Mulai tanggal $day',
    onNo: () => done(null),
    onYes: () => done(day),
  );
}

/// Transaksi dari notifikasi bank yang menunggu disetujui.
Widget? _bankBanner(BuildContext context) {
  final n = context.repo.settings.bankInbox.length;
  if (n == 0) return null;
  return Material(
    color: context.c.brandSoft,
    borderRadius: context.look.small,
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: () => openBankInbox(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            ArtIcon('phone', size: 22, color: context.c.brand),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '$n transaksi dari notifikasi bank menunggu dicatat',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: context.c.ink,
                ),
              ),
            ),
            Icon(PhB.caretRight, size: 16, color: context.c.mute),
          ],
        ),
      ),
    ),
  );
}

class _SampleBanner extends StatelessWidget {
  const _SampleBanner();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
    decoration: BoxDecoration(
      color: context.c.brandSoft,
      borderRadius: context.look.small,
    ),
    child: Row(
      children: [
        ArtIcon('sparkle', size: 22, color: context.c.brand),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Ini data contoh. Pilih profilmu untuk mulai.',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: context.c.ink,
            ),
          ),
        ),
        TextButton(
          onPressed: () => context.repo.removeSamples(),
          child: const Text('Hapus'),
        ),
        FilledButton.tonal(
          onPressed: () => openStarter(context),
          child: const Text('Mulai'),
        ),
      ],
    ),
  );
}

/// Kartu insight otomatis: perbandingan, proyeksi, rata-rata, dan kategori terbesar.
class InsightCard extends StatelessWidget {
  const InsightCard({super.key, required this.ins});
  final MonthInsight ins;
  @override
  Widget build(BuildContext context) {
    final m = moneyOf(context);
    final r = context.repo;
    final top = r.category(ins.topCategoryId);
    final ch = ins.changePct;
    final rows = <(String, int, String, String)>[
      if (ch != null)
        (
          ch > 0 ? 'chart' : 'trend',
          ch > 0 ? 0xFFE8590C : 0xFF0CA678,
          (ch * 100).round() == 0
              ? 'Belanja kurang lebih sama'
              : ch > 0
              ? 'Belanja naik ${(ch * 100).round()}%'
              : 'Belanja turun ${(-ch * 100).round()}%',
          'dari periode lalu s.d. hari yang sama',
        ),
      (
        'bulb',
        0xFF7048E8,
        'Proyeksi ${m.tight(ins.projected)}',
        'perkiraan belanja sampai akhir periode',
      ),
      (
        'cal',
        0xFF1C7ED6,
        'Rata-rata ${m.tight(ins.dailyAvg)}/hari',
        'pengeluaran harian periode ini',
      ),
      if (top != null)
        (
          top.icon,
          top.color,
          'Terbesar: ${top.name}',
          '${m.tight(ins.topAmount)} · ${ins.spent == 0 ? 0 : (ins.topAmount / ins.spent * 100).round()}% dari pengeluaran',
        ),
    ];
    return SectionCard(
      title: 'Insight bulan ini',
      subtitle: 'Dihitung otomatis dari catatanmu',
      trailing: context.repo.settings.simple
          ? null
          : LinkButton(
              'Tanya asisten',
              onPressed: () => openAssistant(context, ask: 'Insight bulan ini'),
            ),
      child: Column(
        children: [
          for (final (i, x) in rows.indexed) ...[
            if (i > 0)
              Divider(height: 18, color: context.c.line.withValues(alpha: .7)),
            Row(
              children: [
                IconTile(icon: x.$1, color: x.$2, size: 40),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        x.$3,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          fontFeatures: moneyFeatures,
                        ),
                      ),
                      Text(
                        x.$4,
                        style: TextStyle(color: context.c.mute, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Semua yang harus dibayar dalam 14 hari: tagihan, cicilan, utang, kartu, dan
/// arisan. Daftarnya sama dengan Jadwal uang di Rencana.
class UpcomingCard extends StatelessWidget {
  const UpcomingCard({super.key, required this.onMore});
  final VoidCallback onMore;
  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final due = moneySchedule(context.repo, now, days: 14);
    return SectionCard(
      title: 'Tagihan mendatang',
      trailing: LinkButton('Semua', onPressed: onMore),
      child: due.isEmpty
          ? Text(
              'Tidak ada tagihan dalam 14 hari ke depan.',
              style: TextStyle(color: context.c.mute, fontSize: 14),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final d in due.take(4)) DueRow(d, now)],
            ),
    );
  }
}

/// Pertanyaan ringan di Beranda dengan dua tombol.
class AskBanner extends StatelessWidget {
  const AskBanner({
    super.key,
    required this.icon,
    required this.text,
    required this.no,
    required this.yes,
    required this.onNo,
    required this.onYes,
  });
  final String icon, text, no, yes;
  final VoidCallback onNo, onYes;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 6),
      decoration: BoxDecoration(
        color: context.c.brandSoft,
        borderRadius: context.look.small,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ArtIcon(icon, size: 22, color: context.c.brand),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: context.c.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
          ),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            children: [
              TextButton(onPressed: onNo, child: Text(no)),
              FilledButton.tonal(onPressed: onYes, child: Text(yes)),
            ],
          ),
        ],
      ),
    );
  }
}
