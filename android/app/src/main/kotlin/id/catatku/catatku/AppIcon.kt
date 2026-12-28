package id.catatku.catatku

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager

/**
 * Ikon aplikasi pilihan pengguna. Tiap ikon adalah activity-alias di manifes,
 * dan selalu tepat satu yang menyala.
 */
object AppIcon {
  /** Bawaannya memakai nama lama (MainActivity) supaya ikon yang sudah terpasang tetap di tempatnya. */
  private val aliases =
      mapOf(
          "zamrud" to "MainActivity",
          "malam" to "IkonMalam",
          "kertas" to "IkonKertas",
          "cipi" to "IkonCipi",
      )

  private fun part(context: Context, alias: String) =
      ComponentName(context.packageName, "id.catatku.catatku.$alias")

  fun current(context: Context): String =
      aliases.entries
          .firstOrNull { (name, alias) ->
            name != "zamrud" &&
                context.packageManager.getComponentEnabledSetting(part(context, alias)) ==
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED
          }
          ?.key ?: "zamrud"

  fun choose(context: Context, name: String): Boolean {
    val chosen = aliases[name] ?: return false
    // Yang baru dinyalakan dulu: tidak pernah ada saat tanpa ikon.
    for (alias in listOf(chosen) + aliases.values.filter { it != chosen }) {
      context.packageManager.setComponentEnabledSetting(
          part(context, alias),
          if (alias == chosen) PackageManager.COMPONENT_ENABLED_STATE_ENABLED
          else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
          PackageManager.DONT_KILL_APP,
      )
    }
    return true
  }
}
