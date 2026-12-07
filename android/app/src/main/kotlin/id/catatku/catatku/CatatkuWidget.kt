package id.catatku.catatku

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Widget layar utama: sisa bulan ini, belanja hari ini, dan tombol catat cepat. */
class CatatkuWidget : HomeWidgetProvider() {
  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    for (id in appWidgetIds) {
      val views = RemoteViews(context.packageName, R.layout.catatku_widget).apply {
        setTextViewText(R.id.w_label, widgetData.getString("label", "Sisa bulan ini"))
        setTextViewText(R.id.w_amount, widgetData.getString("amount", "Buka Catatku"))
        setTextViewText(R.id.w_today, widgetData.getString("today", "Belum ada catatan hari ini"))
        setOnClickPendingIntent(
            R.id.w_root,
            HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("catatku://beranda")),
        )
        setOnClickPendingIntent(
            R.id.w_add,
            HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("catatku://catat")),
        )
      }
      appWidgetManager.updateAppWidget(id, views)
    }
  }
}
