package id.catatku.catatku

import android.app.Activity
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.widget.Toast
import java.io.ByteArrayOutputStream
import kotlin.concurrent.thread

/**
 * Tujuan "Bagikan ke Celengin" untuk satu gambar atau teks. Tidak berlayar:
 * isinya disalin selagi izin bacanya masih berlaku, lalu layar Celengin dibuka.
 */
class ShareActivity : Activity() {
  override fun onCreate(savedInstanceState: Bundle?) {
    super.onCreate(savedInstanceState)
    if (savedInstanceState != null || intent?.action != Intent.ACTION_SEND) return finish()

    val uri = stream()
    if (uri == null) {
      val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()?.trim()
      if (text.isNullOrEmpty()) return fail()
      return open(mapOf("text" to text.take(MAX_TEXT)))
    }
    if (!foreign(uri)) return fail()
    thread {
      val bytes = runCatching { read(uri) }.getOrNull()
      runOnUiThread {
        if (isFinishing || isDestroyed) return@runOnUiThread
        if (bytes == null) fail() else open(mapOf("image" to bytes))
      }
    }
  }

  @Suppress("DEPRECATION")
  private fun stream(): Uri? =
      runCatching { intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM) }.getOrNull()

  /**
   * Hanya isi milik aplikasi lain. Alamat file:// atau penyedia berkas Celengin
   * sendiri ditolak: aplikasi lain bisa memakainya untuk membuat Celengin membaca
   * data pribadinya sendiri.
   */
  private fun foreign(uri: Uri): Boolean {
    if (uri.scheme != ContentResolver.SCHEME_CONTENT) return false
    val authority = uri.authority?.substringAfterLast('@') ?: return false
    if (authority.startsWith(packageName)) return false
    return packageManager.resolveContentProvider(authority, 0)?.packageName != packageName
  }

  private fun read(uri: Uri): ByteArray? =
      contentResolver.openInputStream(uri)?.use { input ->
        val out = ByteArrayOutputStream()
        val buffer = ByteArray(64 * 1024)
        while (true) {
          val n = input.read(buffer)
          if (n < 0) break
          if (out.size() + n > MAX_BYTES) return null
          out.write(buffer, 0, n)
        }
        out.toByteArray().takeIf { it.isNotEmpty() }
      }

  private fun open(item: Map<String, Any>) {
    ShareInbox.put(item)
    // Sama seperti mengetuk ikonnya: jendela yang sudah terbuka dipakai lagi.
    packageManager.getLaunchIntentForPackage(packageName)?.let { startActivity(it) }
    finish()
  }

  private fun fail() {
    Toast.makeText(this, R.string.share_failed, Toast.LENGTH_LONG).show()
    finish()
  }

  private companion object {
    const val MAX_BYTES = 20 * 1024 * 1024
    const val MAX_TEXT = 4000
  }
}
