package id.catatku.catatku

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Widget target dan anggaran: kemajuan target terdekat dan sisa anggaran. */
class CatatkuGoalWidget : HomeWidgetProvider() {
  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    val goal = widgetData.getString("goal", "") ?: ""
    val budget = widgetData.getString("budget", "") ?: ""
    val pct = widgetData.getString("goal_pct", "0")?.toIntOrNull() ?: 0
    for (id in appWidgetIds) {
      val views = RemoteViews(context.packageName, R.layout.catatku_goal_widget).apply {
        setTextViewText(R.id.wg_goal_label, widgetData.getString("goal_label", "Target"))
        setTextViewText(R.id.wg_goal, if (goal.isEmpty()) "Buat target di Celengin" else goal)
        setProgressBar(R.id.wg_bar, 100, pct.coerceIn(0, 100), false)
        setViewVisibility(R.id.wg_bar, if (goal.isEmpty()) View.GONE else View.VISIBLE)
        setTextViewText(R.id.wg_budget, budget)
        setViewVisibility(R.id.wg_budget, if (budget.isEmpty()) View.GONE else View.VISIBLE)
        setOnClickPendingIntent(
            R.id.wg_root,
            HomeWidgetLaunchIntent.getActivity(context, CatatkuActivity::class.java, Uri.parse("catatku://rencana")),
        )
      }
      appWidgetManager.updateAppWidget(id, views)
    }
  }
}
