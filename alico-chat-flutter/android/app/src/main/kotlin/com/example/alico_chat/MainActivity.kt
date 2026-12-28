package com.example.alico_chat

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "local/notifications")
            .setMethodCallHandler { call, result ->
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
                    startActivity(Intent(Intent.ACTION_VIEW,url).setPackage("io.heckel.ntfy"))
                    result.success(null)
                } catch (error: ActivityNotFoundException) {
                    result.error("missing", "请先安装 ntfy 接收端", null)
                }
            }
    }
}
