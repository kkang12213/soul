package com.example.alico_chat

import android.content.BroadcastReceiver
import android.content.Context
import android.content.IntentFilter
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.ResultReceiver
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    override fun getRenderMode() = io.flutter.embedding.android.RenderMode.texture
    private var incoming: BroadcastReceiver? = null
    private var answerChannel: MethodChannel? = null

    override fun onResume() {
        super.onResume()
        CallPushReceiver.visible = true
    }

    override fun onPause() {
        CallPushReceiver.visible = false
        super.onPause()
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && AnswerActivity.hasPending()) {
            answerChannel?.invokeMethod("answerReady", null)
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        incoming?.let { unregisterReceiver(it) }
        incoming = null
        answerChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }



    private var route: CallAudioRoute? = null

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, permissions, results)
        if (Build.VERSION.SDK_INT >= 31 && code == CallAudioRoute.REQUEST) route?.onPermission()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val audio = Intent(this, CallAudioService::class.java)
        val audioChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "local/callAudio")
        var starting: MethodChannel.Result? = null
        audioChannel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        if (starting != null || !lifecycle.currentState.isAtLeast(
                                androidx.lifecycle.Lifecycle.State.RESUMED)) {
                            result.error("call_audio", "请返回前台重试", null)
                            return@setMethodCallHandler
                        }
                        starting = result
                        val ready = object : ResultReceiver(Handler(mainLooper)) {
                            override fun onReceiveResult(code: Int, data: Bundle?) {
                                if (starting !== result) return
                                starting = null
                                if (code != RESULT_OK || isFinishing || isDestroyed) {
                                    stopService(audio)
                                    result.error("call_audio", "无法启动后台通话，请返回前台重试", null)
                                    return
                                }
                                if (Build.VERSION.SDK_INT >= 31) {
                                    route = CallAudioRoute(this@MainActivity, audioChannel).also { it.start() }
                                }
                                val permission = "android.permission.POST_NOTIFICATIONS"
                                if (Build.VERSION.SDK_INT >= 33 &&
                                    checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED &&
                                    !getPreferences(MODE_PRIVATE).getBoolean("callNotificationAsked", false)) {
                                    getPreferences(MODE_PRIVATE).edit().putBoolean("callNotificationAsked", true).apply()
                                    requestPermissions(arrayOf(permission), 301)
                                }
                                result.success(null)
                            }
                        }
                        try {
                            // 从可见页面启动，由服务提升前台并确认，再初始化音频路由。
                            checkNotNull(startService(Intent(audio).putExtra("ready", ready)))
                        } catch (error: RuntimeException) {
                            starting = null
                            result.error("call_audio", "无法启动后台通话，请返回前台重试", null)
                        }
                    }
                    "route" -> {
                        if (Build.VERSION.SDK_INT >= 31) result.success(route?.current())
                        else result.success(null)
                    }
                    "bluetooth" -> {
                        if (Build.VERSION.SDK_INT >= 31) {
                            route?.select(result) ?: result.error("ended", "通话已结束", null)
                        } else result.notImplemented()
                    }
                    "stop" -> {
                        starting?.error("call_audio", "通话已结束", null)
                        starting = null
                        if (Build.VERSION.SDK_INT >= 31) route?.stop()
                        route = null
                        result.success(stopService(audio))
                    }
                    else -> result.notImplemented()
                }
            }
        val notifications = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "local/notifications")
        if (Build.VERSION.SDK_INT >= 26) {
            answerChannel = notifications
            val filter = IntentFilter("io.heckel.ntfy.MESSAGE_RECEIVED").apply {
                addAction(Intent.ACTION_USER_PRESENT)
            }
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context, intent: Intent) {
                    if (intent.action == Intent.ACTION_USER_PRESENT) {
                        if (AnswerActivity.hasPending()) notifications.invokeMethod("answerReady", null)
                        return
                    }
                    if (intent.getStringExtra("base_url") != "http://127.0.0.1:18388" ||
                        intent.getStringExtra("title") != "AlicoChat" ||
                        intent.getBooleanExtra("muted", false)) return
                    val message = intent.getStringExtra("message")
                    if (message == "收到语音来电，请打开应用查看" || message == "收到视频来电，请打开应用查看") {
                        notifications.invokeMethod("incoming", null)
                    }
                }
            }
            if (Build.VERSION.SDK_INT >= 33) registerReceiver(receiver, filter, RECEIVER_EXPORTED)
            else registerReceiver(receiver, filter)
            incoming = receiver
        }
        notifications.setMethodCallHandler { call, result ->
                if (call.method == "registerCalls") {
                    CallPushReceiver.register(this)
                    result.success(null)
                    return@setMethodCallHandler
                }
                if (call.method == "incoming") {
                    CallPushReceiver.show(this, call.arguments as String)
                    result.success(null)
                    return@setMethodCallHandler
                }
                if (call.method == "takeAnswer") {
                    CallPushReceiver.dismiss(this)
                    result.success(AnswerActivity.take(this))
                    return@setMethodCallHandler
                }
                val receiver = "io.heckel.ntfy"
                if (call.method == "permission") {
                    result.success(if (Build.VERSION.SDK_INT >= 33) {
                        packageManager.checkPermission("android.permission.POST_NOTIFICATIONS", receiver) ==
                            PackageManager.PERMISSION_GRANTED
                    } else null)
                    return@setMethodCallHandler
                }
                if (call.method == "settings") {
                    val settings = if (Build.VERSION.SDK_INT >= 26) {
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, receiver)
                    } else {
                        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$receiver"))
                    }
                    try {
                        startActivity(settings)
                        result.success(null)
                    } catch (error: ActivityNotFoundException) {
                        result.error("settings", "请在系统设置中检查 ntfy 通知权限", null)
                    }
                    return@setMethodCallHandler
                }
                if (call.method != "subscribe") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val topic = call.arguments as? String
                if (topic == null || !topic.matches(Regex("[a-f0-9]{32}"))) {
                    result.error("invalid", "通知地址无效", null)
                    return@setMethodCallHandler
                }
                val url = Uri.parse("ntfy://127.0.0.1:18388/$topic?secure=false&display=AlicoChat")
                try {
                    startActivity(Intent(Intent.ACTION_VIEW,url).setPackage(receiver)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(null)
                } catch (error: ActivityNotFoundException) {
                    result.error("missing", "请先安装 ntfy 接收端", null)
                }
            }
    }
}
