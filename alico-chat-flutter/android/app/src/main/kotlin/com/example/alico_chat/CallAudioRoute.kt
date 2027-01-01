package com.example.alico_chat

import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioDeviceInfo
import android.media.AudioManager
import io.flutter.plugin.common.MethodChannel

@android.annotation.TargetApi(31)
class CallAudioRoute(private val activity: Activity, private val channel: MethodChannel) {
    private val manager = activity.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val permission = "android.permission.BLUETOOTH_CONNECT"
    private var pending: MethodChannel.Result? = null
    private val listener = AudioManager.OnCommunicationDeviceChangedListener { device ->
        channel.invokeMethod("route", route(device))
    }

    fun start() {
        manager.addOnCommunicationDeviceChangedListener(activity.mainExecutor, listener)
    }

    private fun route(device: AudioDeviceInfo?) = when (device?.type) {
        AudioDeviceInfo.TYPE_BLUETOOTH_SCO, AudioDeviceInfo.TYPE_BLE_HEADSET -> "bluetooth"
        AudioDeviceInfo.TYPE_BUILTIN_SPEAKER -> "speaker"
        else -> "other"
    }

    fun current() = route(manager.communicationDevice)

    fun select(result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "正在等待蓝牙授权", null)
            return
        }
        if (activity.checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED) {
            pending = result
            activity.requestPermissions(arrayOf(permission), REQUEST)
        } else {
            applyRoute(result)
        }
    }

    fun onPermission() {
        val result = pending ?: return
        pending = null
        applyRoute(result)
    }

    private fun applyRoute(result: MethodChannel.Result) {
        if (activity.checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED) {
            result.error("denied", "请允许附近设备权限后重试", null)
            return
        }
        val device = manager.availableCommunicationDevices.firstOrNull { route(it) == "bluetooth" }
        when {
            device == null -> result.error("missing", "未连接可用于通话的蓝牙耳机", null)
            !manager.setCommunicationDevice(device) -> result.error("failed", "无法切换蓝牙耳机，请重试", null)
            else -> result.success(null)
        }
    }

    fun stop() {
        manager.removeOnCommunicationDeviceChangedListener(listener)
        manager.clearCommunicationDevice()
        pending?.error("ended", "通话已结束", null)
        pending = null
    }

    companion object { const val REQUEST = 302 }
}
