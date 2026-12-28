package id.catatku.catatku

import android.annotation.SuppressLint
import android.app.StatusBarManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import es.antonborri.home_widget.HomeWidgetLaunchIntent

/** Tombol "Catat" di pengaturan cepat: tarik layar dari atas, ketuk, catat. */
class QuickTile : TileService() {
  override fun onStartListening() {
    qsTile?.apply {
      state = Tile.STATE_INACTIVE
      updateTile()
    }
  }

  override fun onClick() {
    if (isLocked) unlockAndRun { open() } else open()
  }

  @SuppressLint("StartActivityAndCollapseDeprecated")
  private fun open() {
    val uri = Uri.parse("catatku://catat")
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
      startActivityAndCollapse(HomeWidgetLaunchIntent.getActivity(this, CatatkuActivity::class.java, uri))
    } else {
      @Suppress("DEPRECATION")
      startActivityAndCollapse(
          Intent(this, CatatkuActivity::class.java)
              .setAction(HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION)
              .setData(uri)
              .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
      )
    }
  }

  companion object {
    /**
     * Meminta Android menawarkan tombolnya. Hasilnya "added", "there", atau
     * "no"; "manual" sebelum Android 13, yang hanya bisa dipasang sendiri.
     */
    fun ask(context: Context, done: (String) -> Unit) {
      if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return done("manual")
      val bar = context.getSystemService(StatusBarManager::class.java) ?: return done("manual")
      bar.requestAddTileService(
          ComponentName(context, QuickTile::class.java),
          context.getString(R.string.tile_label),
          Icon.createWithResource(context, R.drawable.ic_tile),
          context.mainExecutor,
      ) { code ->
        done(
            when (code) {
              StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ADDED -> "added"
              StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_ALREADY_ADDED -> "there"
              StatusBarManager.TILE_ADD_REQUEST_RESULT_TILE_NOT_ADDED -> "no"
              else -> "manual"
            }
        )
      }
    }
  }
}
