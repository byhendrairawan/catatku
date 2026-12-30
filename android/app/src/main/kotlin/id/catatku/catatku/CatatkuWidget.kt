package id.catatku.catatku

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Widget layar utama: sisa bulan ini, belanja hari ini, rangkaian hari, dan tombol catat cepat. */
class CatatkuWidget : HomeWidgetProvider() {
  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    // Aplikasi belum dibuka hari ini: angka kemarin tidak ditampilkan lagi.
    // Tanggalnya yyyy-MM-dd, jadi bisa dibandingkan sebagai teks.
    val now = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
    val day = widgetData.getString("day", "") ?: ""
    val until = widgetData.getString("until", "") ?: ""
    val today =
        if (day.isNotEmpty() && day != now) "Belum ada belanja hari ini"
        else widgetData.getString("today", "Belum ada catatan hari ini")
    val amount =
        if (until.isNotEmpty() && now > until) "Buka Celengin"
        else widgetData.getString("amount", "Buka Celengin")
    // Rangkaian hari mencatat, selama masih menyala.
    val streak = widgetData.getString("streak", "") ?: ""
    val alive = streak.isNotEmpty() && now <= (widgetData.getString("streak_until", "") ?: "")
    for (id in appWidgetIds) {
      val views = RemoteViews(context.packageName, R.layout.catatku_widget).apply {
        setTextViewText(R.id.w_label, widgetData.getString("label", "Sisa bulan ini"))
        setTextViewText(R.id.w_amount, amount)
        setTextViewText(R.id.w_today, today)
        setTextViewText(R.id.w_streak, streak)
        setViewVisibility(R.id.w_streak, if (alive) View.VISIBLE else View.GONE)
        setOnClickPendingIntent(
            R.id.w_root,
            HomeWidgetLaunchIntent.getActivity(context, CatatkuActivity::class.java, Uri.parse("catatku://beranda")),
        )
        setOnClickPendingIntent(
            R.id.w_add,
            HomeWidgetLaunchIntent.getActivity(context, CatatkuActivity::class.java, Uri.parse("catatku://catat")),
        )
      }
      appWidgetManager.updateAppWidget(id, views)
    }
  }
}
