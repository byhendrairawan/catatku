package id.catatku.catatku

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import java.io.File
import kotlin.concurrent.thread

/**
 * Memasang pembaruan Celengin lewat PackageInstaller, tanpa membuka peramban atau
 * pengelola berkas. Android sendiri yang memastikan tanda tangan APK sama dengan
 * aplikasi yang terpasang.
 */
object AppUpdate {
  const val ACTION_STATUS = "id.catatku.catatku.UPDATE_STATUS"
  private const val PREFS = "catatku_update"
  private const val KEY_RUNNING = "running"
  private const val CHANNEL = "pembaruan"
  private const val NOTICE_ID = 7_700_001

  /** Kabar untuk layar Pembaruan: "confirm", "cancelled", atau "failed". */
  var onStatus: ((String, String?) -> Unit)? = null

  /** Pemasangan yang sedang ditunggu; kabar dari percobaan lama diabaikan. */
  @Volatile private var current = -1

  /** true bila Android mengizinkan Celengin memasang pembaruan. */
  fun allowed(c: Context): Boolean =
      Build.VERSION.SDK_INT < Build.VERSION_CODES.O || c.packageManager.canRequestPackageInstalls()

  fun openAccess(c: Context): Boolean {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
    val uri = Uri.fromParts("package", c.packageName, null)
    return runCatching {
          c.startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, uri))
        }
        .isSuccess
  }

  /** Menyerahkan APK ke Android. [done] dipanggil dari utas lain. */
  fun install(context: Context, path: String, done: (Throwable?) -> Unit) {
    val c = context.applicationContext
    thread { done(runCatching { commit(c, File(path)) }.exceptionOrNull()) }
  }

  private fun commit(c: Context, apk: File) {
    // Hanya berkas yang diunduh Celengin sendiri.
    require(apk.canonicalPath.startsWith(c.cacheDir.canonicalPath + File.separator))
    val installer = c.packageManager.packageInstaller
    // Sisa percobaan yang batal masih memakan tempat sebesar APK-nya.
    installer.mySessions.forEach { runCatching { installer.abandonSession(it.sessionId) } }

    val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
    params.setAppPackageName(c.packageName)
    params.setSize(apk.length())
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
      params.setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_NOT_REQUIRED)
    }
    val id = installer.createSession(params)
    current = id
    try {
      installer.openSession(id).use { session ->
        session.openWrite("catatku.apk", 0, apk.length()).use { out ->
          apk.inputStream().use { it.copyTo(out, 1 shl 16) }
          session.fsync(out)
        }
        // Ditulis langsung: proses ini bisa dimatikan segera setelah commit.
        setRunning(c, true)
        // Harus bisa diisi (mutable) karena Android menambahkan hasilnya.
        val mutable =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0
        val status = Intent(c, UpdateReceiver::class.java).setAction(ACTION_STATUS)
        session.commit(
            PendingIntent.getBroadcast(
                    c, id, status, PendingIntent.FLAG_UPDATE_CURRENT or mutable)
                .intentSender)
      }
    } catch (e: Exception) {
      setRunning(c, false)
      runCatching { installer.abandonSession(id) }
      throw e
    }
  }

  fun onStatus(c: Context, intent: Intent) {
    val id = intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1)
    if (current != -1 && id != current) return
    val message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
    when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
      PackageInstaller.STATUS_PENDING_USER_ACTION -> {
        @Suppress("DEPRECATION") val ask = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)
        val shown =
            ask != null &&
                runCatching { c.startActivity(ask.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
                    .isSuccess
        if (shown) onStatus?.invoke("confirm", null) else fail(c, "failed", message)
      }
      // Proses lama biasanya sudah dimatikan sebelum kabar ini datang.
      PackageInstaller.STATUS_SUCCESS -> Unit
      PackageInstaller.STATUS_FAILURE_ABORTED -> fail(c, "cancelled", message)
      else -> fail(c, "failed", message)
    }
  }

  private fun fail(c: Context, status: String, message: String?) {
    setRunning(c, false)
    onStatus?.invoke(status, message)
  }

  /**
   * Android menutup aplikasi yang diperbarui dan sejak Android 10 tidak
   * mengizinkannya membuka diri lagi, jadi ada pemberitahuan untuk kembali.
   */
  fun onReplaced(c: Context) {
    val prefs = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    if (!prefs.getBoolean(KEY_RUNNING, false)) return
    setRunning(c, false)
    val open = c.packageManager.getLaunchIntentForPackage(c.packageName) ?: return
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
      runCatching { c.startActivity(open) }
      return
    }
    val manager = c.getSystemService(NotificationManager::class.java)
    manager.createNotificationChannel(
        NotificationChannel(CHANNEL, "Pembaruan", NotificationManager.IMPORTANCE_HIGH).apply {
          description = "Kabar setelah Celengin selesai diperbarui"
        })
    manager.notify(
        NOTICE_ID,
        android.app.Notification.Builder(c, CHANNEL)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("Celengin sudah diperbarui")
            .setContentText("Ketuk untuk membukanya lagi.")
            .setAutoCancel(true)
            .setContentIntent(
                PendingIntent.getActivity(c, NOTICE_ID, open, PendingIntent.FLAG_IMMUTABLE))
            .build())
  }

  fun clearNotice(c: Context) =
      (c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(NOTICE_ID)

  private fun setRunning(c: Context, on: Boolean) {
    c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY_RUNNING, on).commit()
  }
}

class UpdateReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    when (intent.action) {
      AppUpdate.ACTION_STATUS -> AppUpdate.onStatus(context, intent)
      Intent.ACTION_MY_PACKAGE_REPLACED -> AppUpdate.onReplaced(context)
    }
  }
}
