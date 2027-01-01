package com.alico.chat.app.api

import com.alico.chat.app.common.JWTUtil
import org.springframework.context.annotation.Profile
import org.springframework.http.HttpStatus
import org.springframework.web.bind.annotation.*
import org.springframework.web.server.ResponseStatusException
import java.util.UUID

/** 本地小房间。媒体由浏览器直接传送，服务端只保存当前房间的信令。 */
@RestController
@Profile("local")
@RequestMapping("/local/rooms")
class LocalRooms(private val hub: LocalHub) {
    private class Seat {
        var seen = java.lang.System.currentTimeMillis()
        var mic = false
        var muted = false
        var manager = false
        var invited = false
        val signals = mutableListOf<Map<String, Any>>()
    }

    private class Room(val title: String, val host: Int, val locked: Boolean) {
        val key = UUID.randomUUID().toString()
        val members = mutableMapOf(host to Seat())
        val chat = mutableListOf<Map<String, Any>>()
        fun summary() = mapOf("id" to key, "title" to title, "host" to host, "size" to members.size)
    }

    private val rooms = mutableMapOf<String, Room>()
    private fun fail(reason: String): Nothing = throw ResponseStatusException(HttpStatus.BAD_REQUEST,reason)
    private fun me(): Int {
        val uid = JWTUtil.getSecurityUser()?.user?.userId ?: throw ResponseStatusException(HttpStatus.UNAUTHORIZED)
        hub.requireEnabled("voice")
        val cutoff = java.lang.System.currentTimeMillis() - 60000
        rooms.values.removeIf { room ->
            room.members.values.removeIf { it.seen < cutoff }
            room.host !in room.members
        }
        return uid
    }

    @Synchronized
    @GetMapping
    fun list(): List<Map<String, Any>> {
        val uid = me()
        return rooms.values.filter { !it.locked || uid in it.members }
            .sortedByDescending { it.members.size }.map { it.summary() }
    }

    @Synchronized
    @PostMapping
    fun action(@RequestParam op: String, @RequestParam(defaultValue="") room: String,
               @RequestParam(defaultValue="") text: String, @RequestParam(defaultValue="0") peer: Int,
               @RequestParam(defaultValue="false") locked: Boolean): Map<String, Any> {
        val uid = me()
        val body = text.trim()
        if (op == "create") {
            if (body.length !in 1..30) fail("房间名称需为 1 至 30 字")
            if (rooms.values.any { uid in it.members }) fail("请先退出当前房间")
            val r = Room(body,uid,locked)
            rooms[r.key] = r
            return r.summary()
        }
        val r = rooms[room] ?: fail("房间已结束或房间码无效")
        if (op == "join" && uid !in r.members) {
            if (rooms.values.any { uid in it.members }) fail("请先退出当前房间")
            if (r.members.size >= 6) fail("房间已满")
            r.members.keys.forEach { hub.allowed(uid,it) }
            r.members[uid] = Seat()
        }
        val self = r.members[uid] ?: fail("请重新加入房间")
        self.seen = java.lang.System.currentTimeMillis()
        when(op) {
            "leave" -> {
                r.members.remove(uid)
                if (uid == r.host) rooms.remove(room)
                return mapOf("left" to true)
            }
            "join", "poll" -> Unit
            "up" -> {
                if (self.muted) fail("已被禁麦")
                self.mic = true
                self.invited = false
            }
            "down" -> self.mic = false
            "manage","unmanage","mute","unmute","invite","lower" -> {
                val target = r.members[peer] ?: fail("成员已离开")
                if (peer == uid || peer == r.host) fail("请选择其他成员")
                if (uid != r.host && (!self.manager || target.manager || op in listOf("manage","unmanage"))) fail("仅房主或管理员可操作")
                when(op) {
                    "manage" -> target.manager = true
                    "unmanage" -> target.manager = false
                    "invite" -> if (!target.muted) target.invited = true
                    "mute" -> { target.muted = true; target.mic = false; target.invited = false }
                    "unmute" -> target.muted = false
                    "lower" -> target.mic = false
                }
            }
            "say" -> {
                hub.requireEnabled("textChat")
                if (body.length !in 1..300) fail("请发送 1 至 300 字")
                r.chat.add(mapOf("uid" to uid, "body" to body))
                if (r.chat.size > 60) r.chat.removeAt(0)
            }
            "offer","answer" -> {
                val target = r.members[peer] ?: fail("成员已离开")
                if (peer == uid || body.length !in 1..32000) fail("通话参数无效")
                hub.allowed(uid,peer)
                if (target.signals.size >= 20) fail("请稍后重连")
                target.signals.add(mapOf("from" to uid,"type" to op,"sdp" to text))
                return mapOf("sent" to true)
            }
            else -> fail("不支持的操作")
        }
        val signals = if(op=="poll") self.signals.toList() else emptyList()
        if(op=="poll") self.signals.clear()
        return r.summary() + mapOf("locked" to r.locked,"signals" to signals,"messages" to r.chat.toList(),
            "members" to r.members.map { (id,s) -> mapOf("uid" to id, "mic" to s.mic, "muted" to s.muted,
                "invited" to s.invited,"manager" to s.manager) })
    }
}
