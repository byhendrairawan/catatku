package id.catatku.catatku

import android.content.Intent
import android.net.ConnectivityManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FragmentActivity dibutuhkan untuk buka kunci sidik jari/wajah (local_auth).
class CatatkuActivity : FlutterFragmentActivity() {
  /** true selama PIN aktif: isi aplikasi tidak tampil di daftar aplikasi terakhir. */
  private var hideInRecents = false

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    device(flutterEngine)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "catatku/privacy")
        .setMethodCallHandler { call, result ->
          if (call.method == "hideInRecents") {
            hideInRecents = call.arguments == true
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
              setRecentsScreenshotEnabled(!hideInRecents)
            }
            result.success(null)
          } else {
            result.notImplemented()
          }
        }
    val share = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "catatku/share")
    share.setMethodCallHandler { call, result ->
      if (call.method == "take") result.success(ShareInbox.take()) else result.notImplemented()
    }
    // Layar Celengin mengambil sendiri isinya setelah diberi tahu.
    ShareInbox.onNew = { share.invokeMethod("new", null) }
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "catatku/bank")
        .setMethodCallHandler { call, result ->
          when (call.method) {
            "setOn" -> {
              BankListener.setOn(this, call.arguments == true)
              result.success(null)
            }
            "allowed" -> result.success(BankListener.allowed(this))
            "take" -> result.success(BankListener.take(this))
            "openAccess" -> result.success(openSettings(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
            "openAppInfo" ->
                result.success(
                    openSettings(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", packageName, null),
                    )
                )
            else -> result.notImplemented()
          }
        }
    val update = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "catatku/update")
    update.setMethodCallHandler { call, result ->
      when (call.method) {
        "allowed" -> result.success(AppUpdate.allowed(this))
        "openAccess" -> result.success(AppUpdate.openAccess(this))
        "install" ->
            AppUpdate.install(this, call.arguments as String) { error ->
              runOnUiThread {
                if (error == null) result.success(null)
                else result.error("install", error.message, null)
              }
            }
        else -> result.notImplemented()
      }
    }
    AppUpdate.onStatus = { status, message ->
      update.invokeMethod("status", mapOf("status" to status, "message" to message))
    }
    AppUpdate.clearNotice(this)
  }

  private fun device(engine: FlutterEngine) =
      MethodChannel(engine.dartExecutor.binaryMessenger, "catatku/device")
          .setMethodCallHandler { call, result ->
            when (call.method) {
              "addTile" -> QuickTile.ask(this) { result.success(it) }
              "icon" -> result.success(AppIcon.current(this))
              "setIcon" ->
                  result.success(runCatching { AppIcon.choose(this, "${call.arguments}") }.getOrDefault(false))
              // Warna aksen sistem dari wallpaper (Material You, Android 12+).
              "wallpaperColor" ->
                  result.success(
                      if (Build.VERSION.SDK_INT >= 31)
                          runCatching { getColor(android.R.color.system_accent1_500) }.getOrNull()
                      else null)
              // Data seluler atau hotspot: dianggap berkuota.
              "metered" ->
                  result.success(
                      runCatching {
                            (getSystemService(CONNECTIVITY_SERVICE) as ConnectivityManager).isActiveNetworkMetered
                          }
                          .getOrDefault(false))
              else -> result.notImplemented()
            }
          }

  override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
    ShareInbox.onNew = null
    AppUpdate.onStatus = null
    super.cleanUpFlutterEngine(flutterEngine)
  }

  private fun openSettings(action: String, data: Uri? = null): Boolean =
      runCatching { startActivity(Intent(action, data)) }.isSuccess

  // Sebelum Android 13: layar diamankan hanya saat ditinggal, supaya tangkapan
  // layar biasa tetap bisa dipakai.
  override fun onPause() {
    if (hideInRecents && Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
      window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }
    super.onPause()
  }

  override fun onResume() {
    super.onResume()
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
      window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }
  }
}
