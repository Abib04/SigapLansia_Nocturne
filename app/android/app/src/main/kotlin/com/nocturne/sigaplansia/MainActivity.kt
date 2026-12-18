package com.nocturne.sigaplansia

import android.Manifest
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.nocturne.sigaplansia/notifications"
        ).setMethodCallHandler { call, result ->
            if (call.method != "showForeground") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            showForegroundNotification(call.arguments as? String)
            result.success(null)
        }
    }

    private fun showForegroundNotification(tag: String?) {
        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                PackageManager.PERMISSION_GRANTED
        ) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        if (!manager.areNotificationsEnabled()) return

        // Only local copy may appear on the lock screen. Taps go through the
        // ordinary authenticated app entry point, with no patient identifiers.
        val text = when {
            tag == "reminder" -> R.string.care_reminder
            tag == "follow-up" -> R.string.care_follow_up
            tag?.startsWith("check_") == true -> R.string.care_check_received
            else -> R.string.care_update
        }
        val launch = Intent(this, MainActivity::class.java).apply {
            action = Intent.ACTION_MAIN
            addCategory(Intent.CATEGORY_LAUNCHER)
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        val tap = PendingIntent.getActivity(
            this, 0, launch, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val alert = NotificationCompat.Builder(this, getString(R.string.care_channel_id))
            .setSmallIcon(R.drawable.sigap_notification)
            .setContentTitle(applicationInfo.loadLabel(packageManager))
            .setContentText(getString(text))
            .setContentIntent(tap)
            .setAutoCancel(true)
            .setVisibility(NotificationCompat.VISIBILITY_PRIVATE)
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setDefaults(Notification.DEFAULT_SOUND or Notification.DEFAULT_VIBRATE)
            .build()
        manager.notify(tag ?: "care-update", 0, alert)
    }
}
