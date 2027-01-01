package id.catatku.catatku

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import org.json.JSONArray
import org.json.JSONObject

/**
 * Menitipkan notifikasi transaksi dari aplikasi bank dan dompet digital untuk
 * ditawarkan sebagai catatan. Mati sampai dinyalakan di Pengaturan, dan hanya
 * notifikasi bernominal dari aplikasi di [APPS] yang disimpan. Tidak ada yang
 * dikirim ke mana pun.
 */
class BankListener : NotificationListenerService() {
  override fun onNotificationPosted(sbn: StatusBarNotification?) {
    if (sbn == null || sbn.packageName !in APPS) return
    val n = sbn.notification ?: return
    if (n.flags and (Notification.FLAG_GROUP_SUMMARY or Notification.FLAG_ONGOING_EVENT) != 0) return
    val x = n.extras ?: return
    val title = x.getCharSequence(Notification.EXTRA_TITLE)?.toString().orEmpty().trim()
    val body =
        (x.getCharSequence(Notification.EXTRA_BIG_TEXT) ?: x.getCharSequence(Notification.EXTRA_TEXT))
            ?.toString()
            .orEmpty()
            .trim()
    val text = "$title\n$body".trim().take(MAX_TEXT)
    if (!MONEY.containsMatchIn(text) || SECRET.containsMatchIn(text)) return
    add(this, sbn.packageName, text, sbn.postTime)
  }

  companion object {
    private const val PREFS = "bank_inbox"
    private const val QUEUE = "queue"
    private const val MAX_TEXT = 400
    private const val MAX_ITEMS = 50
    private const val SAME_MS = 5 * 60 * 1000L

    private val MONEY = Regex("""\b(rp|idr)\.?\s*\d""", RegexOption.IGNORE_CASE)

    /** Kode sekali pakai dan sejenisnya tidak pernah disimpan. */
    private val SECRET =
        Regex("""\b(otp|pin|cvv|password|kata sandi|kode (verifikasi|rahasia|otorisasi))\b""", RegexOption.IGNORE_CASE)

    /** Harus sama dengan `bankApps` di lib/domain/bank_notice.dart. */
    val APPS =
        setOf(
            "com.bca",
            "com.bca.mybca.omni.android",
            "com.bcadigital.blu",
            "id.co.bri.brimo",
            "id.bmri.livin",
            "id.bni.wondr",
            "co.id.bankbsi.superapp",
            "com.bsm.activity2",
            "id.co.btn.mobilebanking.android",
            "id.co.cimbniaga.mobile.android",
            "net.myinfosys.PermataMobileX",
            "com.ocbcnisp.onemobileapp",
            "com.maybank2u.life",
            "com.jago.digitalBanking",
            "id.co.bankbkemobile.digitalbank",
            "com.btpn.dc",
            "com.bnc.finance",
            "com.alloapp.yump",
            "id.aladinbank.mobile",
            "com.krom.android",
            "com.gojek.gopay",
            "com.gojek.app",
            "ovo.id",
            "id.dana",
            "com.shopeepay.id",
            "id.flip",
            "com.dwidasa.bpdbali.mb.android",
            "com.dwidasa.bjtm.mb.android",
            "id.co.bankfama.android",
            "com.telkom.mwallet",
            "com.ada.astrapay",
        )

    private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    @Synchronized
    private fun add(c: Context, pkg: String, text: String, at: Long) {
      val old = read(c)
      // Notifikasi yang sama sering dipasang ulang oleh aplikasinya.
      if (old.any { it.getString("app") == pkg && it.getString("text") == text && at - it.getLong("at") < SAME_MS }) {
        return
      }
      val item = JSONObject().put("app", pkg).put("text", text).put("at", at)
      val all = (old + item).takeLast(MAX_ITEMS)
      prefs(c).edit().putString(QUEUE, JSONArray(all).toString()).apply()
    }

    private fun read(c: Context): List<JSONObject> =
        runCatching {
              val a = JSONArray(prefs(c).getString(QUEUE, "[]"))
              List(a.length()) { a.getJSONObject(it) }
            }
            .getOrDefault(emptyList())

    /** Mengambil semua titipan sekaligus mengosongkannya. */
    @Synchronized
    fun take(c: Context): List<Map<String, Any>> {
      val all = read(c)
      if (all.isNotEmpty()) clear(c)
      return all.map {
        mapOf("app" to it.getString("app"), "text" to it.getString("text"), "at" to it.getLong("at"))
      }
    }

    @Synchronized
    fun clear(c: Context) {
      prefs(c).edit().remove(QUEUE).apply()
    }

    private fun component(c: Context) = ComponentName(c, BankListener::class.java)

    /** Selama mati, layanannya tidak ada bagi sistem: tidak bisa diberi izin. */
    fun setOn(c: Context, on: Boolean) {
      c.packageManager.setComponentEnabledSetting(
          component(c),
          if (on) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
          else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
          PackageManager.DONT_KILL_APP,
      )
      if (!on) clear(c)
    }

    /** Izin "akses notifikasi" sudah diberikan di pengaturan HP. */
    fun allowed(c: Context): Boolean =
        android.provider.Settings.Secure.getString(c.contentResolver, "enabled_notification_listeners")
            .orEmpty()
            .split(':')
            .any { ComponentName.unflattenFromString(it) == component(c) }
  }
}
