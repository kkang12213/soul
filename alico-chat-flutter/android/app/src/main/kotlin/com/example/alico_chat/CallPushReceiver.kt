package com.example.alico_chat

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.util.Log
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID
import java.util.concurrent.Executors

class CallPushReceiver : BroadcastReceiver() {
    companion object {
        private const val prefix = "org.unifiedpush.android.connector."
        private const val server = "http://127.0.0.1:14201/local/"
        private val work = Executors.newSingleThreadExecutor()
        @Volatile var visible = false

        private fun store(context: Context) = context.getSharedPreferences("callPush", Context.MODE_PRIVATE)

        fun register(context: Context) {
            if (Build.VERSION.SDK_INT < 26) return
            val prefs = store(context)
            val token = prefs.getString("token", null) ?: UUID.randomUUID().toString().also {
                prefs.edit().putString("token", it).apply()
            }
            val identity = PendingIntent.getBroadcast(context, 0,
                Intent(context, CallPushReceiver::class.java), PendingIntent.FLAG_IMMUTABLE)
            context.sendBroadcast(Intent("org.unifiedpush.android.distributor.REGISTER")
                .setPackage("io.heckel.ntfy")
                .putExtra("application", context.packageName)
                .putExtra("pi", identity).putExtra("token", token))
        }

        @Synchronized fun dismiss(context: Context, id: String? = null) {
            val prefs = store(context)
            val shown = prefs.getString("shown", null) ?: return
            if (id != null && shown != id) return
            context.getSystemService(NotificationManager::class.java).cancel(302)
            prefs.edit().remove("shown").apply()
        }

        @Synchronized fun show(context: Context, ticket: String, id: String = ticket) {
            if (Build.VERSION.SDK_INT < 26 || visible) return
            val manager = context.getSystemService(NotificationManager::class.java)
            if (!manager.areNotificationsEnabled()) return
            val channel = "incoming_call"
            manager.createNotificationChannel(NotificationChannel(
                channel, "来电接听", NotificationManager.IMPORTANCE_HIGH))
            val answer = Intent(context, AnswerActivity::class.java)
                .setAction(Intent.ACTION_VIEW).setData(Uri.parse("alico-local://answer/$ticket"))
            val action = PendingIntent.getActivity(context, 302, answer, PendingIntent.FLAG_IMMUTABLE)
            val open = PendingIntent.getActivity(context, 303, Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE)
            manager.notify(302, Notification.Builder(context, channel)
                .setSmallIcon(android.R.drawable.stat_sys_phone_call)
                .setContentTitle("AlicoChat 来电")
                .setContentText("打开应用查看，或点接听")
                .setCategory(Notification.CATEGORY_CALL)
                .setGroup(channel)
                .setContentIntent(open)
                .addAction(Notification.Action.Builder(null, "接听", action).build())
                .setAutoCancel(true)
                .setTimeoutAfter(30000)
                .build())
            store(context).edit().putString("shown", id).apply()
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (Build.VERSION.SDK_INT < 26) return
        val token = store(context).getString("token", null) ?: return
        if (intent.getStringExtra("token") != token) return
        val action = intent.action
        val bytes = intent.getByteArrayExtra("bytesMessage")
        val endpoint = intent.getStringExtra("endpoint")
        val pending = goAsync()
        work.execute {
            try {
                val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                val auth = prefs.getString("flutter.KEY_ACCOUNT_TOKEN", null) ?: return@execute
                val device = prefs.getString("flutter.notifyDevice", null) ?: return@execute
                when (action) {
                    prefix + "NEW_ENDPOINT", prefix + "UNREGISTERED" -> {
                        val url = if (action == prefix + "UNREGISTERED") "" else endpoint ?: return@execute
                        if (url.isNotEmpty() && !url.startsWith("http://127.0.0.1:18388/up")) return@execute
                        request("notify/unified", auth, "device=$device&endpoint=${Uri.encode(url)}")
                    }
                    prefix + "MESSAGE" -> {
                        if (bytes == null || bytes.size > 64) return@execute
                        val message = bytes.toString(Charsets.UTF_8)
                        val id = message.substringAfter(':')
                        if (!id.matches(Regex("[a-f0-9-]{36}"))) return@execute
                        if (message == "end:$id") {
                            dismiss(context, id)
                        } else if (message == "ring:$id" && !visible) {
                            // 推送没有接听权限，必须以当前会话重新查验。
                            val call = request("calls/current", auth)
                            val ticket = call.optString("answerTicket")
                            if (call.optString("id") == id && call.optBoolean("incoming") &&
                                call.optString("state") == "ringing" && ticket.matches(Regex("[a-f0-9-]{36}")) &&
                                prefs.getString("flutter.KEY_ACCOUNT_TOKEN", null) == auth) {
                                show(context, ticket, id)
                            }
                        }
                    }
                }
            } catch (error: IOException) {
                Log.w("CallPush", "本地推送服务暂不可用")
            } catch (error: org.json.JSONException) {
                Log.w("CallPush", "本地来电响应格式异常")
            } finally {
                pending.finish()
            }
        }
    }

    private fun request(path: String, auth: String, form: String? = null): JSONObject {
        val connection = URL(server + path).openConnection() as HttpURLConnection
        try {
            connection.connectTimeout = 1500
            connection.readTimeout = 2500
            connection.instanceFollowRedirects = false
            connection.setRequestProperty("Authorization", "Bearer $auth")
            if (form != null) {
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/x-www-form-urlencoded")
                connection.outputStream.use { it.write(form.toByteArray()) }
            }
            if (connection.responseCode !in 200..299) throw IOException("本地请求失败")
            val result = JSONObject(connection.inputStream.bufferedReader().use { it.readText() })
            return result.optJSONObject("data") ?: result
        } finally {
            connection.disconnect()
        }
    }
}
