package id.catatku.catatku

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Widget kecil 1x1: satu ketukan langsung ke catat transaksi. */
class CatatkuAddWidget : HomeWidgetProvider() {
  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    for (id in appWidgetIds) {
      val views = RemoteViews(context.packageName, R.layout.catatku_add_widget).apply {
        setOnClickPendingIntent(
            R.id.wa_add,
            HomeWidgetLaunchIntent.getActivity(context, CatatkuActivity::class.java, Uri.parse("catatku://catat")),
        )
      }
      appWidgetManager.updateAppWidget(id, views)
    }
  }
}
