package id.catatku.catatku

/**
 * Titipan dari menu Bagikan aplikasi lain, menunggu diambil layar Celengin.
 *
 * Sengaja lewat memori, bukan lewat Intent: CatatkuActivity bisa dibuka aplikasi
 * mana pun, jadi isi Intent-nya tidak boleh dipercaya sebagai berkas.
 */
object ShareInbox {
  private var item: Map<String, Any>? = null

  /** Dipanggil di utas utama setiap kali ada titipan baru. */
  var onNew: (() -> Unit)? = null

  fun put(value: Map<String, Any>) {
    synchronized(this) { item = value }
    onNew?.invoke()
  }

  fun take(): Map<String, Any>? = synchronized(this) { item.also { item = null } }
}
