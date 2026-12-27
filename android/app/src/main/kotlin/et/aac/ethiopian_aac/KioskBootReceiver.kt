package et.aac.ethiopian_aac

import android.app.admin.DevicePolicyManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Re-launches the speech-assistance app after device reboot when Dedicated Mode
 * was left active and the device is managed (Device Owner) or permits boot launch.
 */
class KioskBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        if (action != Intent.ACTION_BOOT_COMPLETED &&
            action != Intent.ACTION_LOCKED_BOOT_COMPLETED
        ) {
            return
        }

        AutoUpdateManager.schedule(context, triggerImmediate = true)

        val prefs = context.getSharedPreferences(MainActivity.KIOSK_PREFS, Context.MODE_PRIVATE)
        val isDedicated = prefs.getBoolean(MainActivity.KEY_DEDICATED_MODE, false)
        if (!isDedicated) return

        val dpm = context.getSystemService(Context.DEVICE_POLICY_SERVICE) as? DevicePolicyManager
        val isDeviceOwner = dpm?.isDeviceOwnerApp(context.packageName) == true
        if (!isDeviceOwner) {
            // On unmanaged Android 10+ devices, background activity launches from
            // BOOT_COMPLETED are restricted by the OS; avoid crashing.
            return
        }

        try {
            val launchIntent = Intent(context, MainActivity::class.java).apply {
                addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP
                )
            }
            context.startActivity(launchIntent)
        } catch (_: SecurityException) {
            // Gracefully ignore if OS restricts boot launch.
        } catch (_: Exception) {
        }
    }
}
