package id.catatku.catatku

import android.os.Build
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FragmentActivity dibutuhkan untuk buka kunci sidik jari/wajah (local_auth).
class MainActivity : FlutterFragmentActivity() {
  /** true selama PIN aktif: isi aplikasi tidak tampil di daftar aplikasi terakhir. */
  private var hideInRecents = false

  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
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
  }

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
