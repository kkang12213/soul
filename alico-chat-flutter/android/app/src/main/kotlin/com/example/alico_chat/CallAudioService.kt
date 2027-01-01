package com.example.alico_chat

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.os.Build
import android.os.IBinder
import android.os.ResultReceiver

class CallAudioService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        @Suppress("DEPRECATION")
        val ready = intent?.getParcelableExtra<ResultReceiver>("ready")
        try {
            showCallNotification()
            ready?.send(Activity.RESULT_OK, null)
        } catch (error: RuntimeException) {
            stopSelf(startId)
            ready?.send(Activity.RESULT_CANCELED, null)
        }
        return START_NOT_STICKY
    }

    private fun showCallNotification() {
        val channel = "call_audio"
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            getSystemService(NotificationManager::class.java).createNotificationChannel(
                NotificationChannel(channel, "通话中", NotificationManager.IMPORTANCE_LOW)
            )
            Notification.Builder(this, channel)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val open = Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        builder.setSmallIcon(android.R.drawable.stat_sys_phone_call)
            .setContentTitle("AlicoChat 通话")
            .setContentText("麦克风服务运行中，点此返回通话")
            .setCategory(Notification.CATEGORY_CALL)
            .setContentIntent(PendingIntent.getActivity(this, 0, open,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            .setOngoing(true)
        if (Build.VERSION.SDK_INT >= 31) {
            builder.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        }
        startForeground(301, builder.build())
    }
}
