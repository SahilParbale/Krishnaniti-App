package `in`.krishnaniti.nagarsevak_mobile

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Attempts to reopen Krishnaniti immediately after an in-place APK upgrade
 * completes (when permitted by the device's OS background launch policy).
 */
class UpdateCompletedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != Intent.ACTION_MY_PACKAGE_REPLACED) return
        try {
            val launchIntent =
                context.packageManager.getLaunchIntentForPackage(context.packageName) ?: return
            launchIntent.addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            )
            context.startActivity(launchIntent)
        } catch (_: Throwable) {
            // On Android 10+, background activity launch may be restricted;
            // the native installer screen still provides an immediate "Open" action.
        }
    }
}

