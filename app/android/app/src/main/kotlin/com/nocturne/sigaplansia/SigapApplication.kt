package com.nocturne.sigaplansia

import android.app.Application
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.os.Build

class SigapApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        // FCM can start a cold process without ever creating MainActivity.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = getSystemService(NotificationManager::class.java) ?: return
        val channel = NotificationChannel(
            getString(R.string.care_channel_id),
            getString(R.string.care_channel_name),
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = getString(R.string.care_channel_description)
            lockscreenVisibility = Notification.VISIBILITY_PRIVATE
            enableVibration(true)
        }
        // Reusing a stable ID retains the notification preferences chosen by the user.
        manager.createNotificationChannel(channel)
    }
}
