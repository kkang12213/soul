package com.alico.chat.app.api

import com.alico.chat.app.common.JWTUtil
import org.springframework.context.annotation.Profile
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.web.bind.annotation.*
import org.springframework.scheduling.annotation.Scheduled
import org.springframework.transaction.annotation.Transactional
import org.springframework.http.HttpStatus
import org.springframework.web.server.ResponseStatusException
import java.net.URI
import java.net.http.HttpClient
import java.net.http.HttpRequest
import java.net.http.HttpResponse
import java.time.Duration
import java.util.UUID

@RestController
@Profile("local")
@RequestMapping("/local/notify")
class LocalPush(private val hub:LocalHub, private val db: JdbcTemplate, private val publisher: org.springframework.context.ApplicationEventPublisher) {
    private val http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(2)).build()
    private fun me() = JWTUtil.getSecurityUser()?.user?.userId ?: throw ResponseStatusException(HttpStatus.UNAUTHORIZED)

    @Transactional
    @PostMapping("/bind")
    fun bind(@RequestParam device: UUID, @RequestParam enabled: Boolean): Map<String,String> {
        val user = me()
        if (!enabled) {
            db.update("DELETE FROM local_subscription WHERE user_id=? AND device=?",user,device.toString())
            return mapOf("topic" to "")
        }
        hub.requireEnabled("push")
        val topic = db.queryForList("SELECT topic FROM local_subscription WHERE user_id=? AND device=?",String::class.java,user,device.toString()).firstOrNull()
            ?: UUID.randomUUID().toString().replace("-","")
        db.update("DELETE FROM local_subscription WHERE user_id=? OR device=?",user,device.toString())
        db.update("INSERT INTO local_subscription(user_id,device,topic) VALUES (?,?,?)",user,device.toString(),topic)
        return mapOf("topic" to topic)
    }

    @PostMapping("/ack")
    fun acknowledge(@RequestParam kind:String,@RequestParam ref:String) {
        db.update("UPDATE local_delivery SET state='seen' WHERE recipient=? AND kind=? AND ref_id=? AND state='pending'",me(),kind,ref)
    }

    fun message(sender:Int, recipient:Int, id:Long) {
        val muted = db.queryForList("SELECT 1 FROM local_relation WHERE owner=? AND peer=? AND kind='mute'",
            recipient,sender).isNotEmpty()
        if (!muted) enqueue(recipient,"message",id.toString())
        publisher.publishEvent(MessageCommitted(sender,recipient,id,muted))
    }

    fun enqueue(user:Int, kind:String, ref:String) {
        if (!hub.enabled("push")) return
        db.update("""INSERT INTO local_delivery(recipient,kind,ref_id,state,due_at)
          VALUES (?,?,?,'pending',DATE_ADD(NOW(),INTERVAL 3 SECOND))""",user,kind,ref)
    }

    @Scheduled(fixedDelay=1000)
    fun deliver() {
        val rows = db.queryForList("""SELECT d.id,d.kind,s.topic FROM local_delivery d
            LEFT JOIN local_subscription s ON d.recipient=s.user_id AND s.enabled=1
            WHERE d.state='pending' AND d.due_at<=NOW() ORDER BY d.id LIMIT 30""")
        if (rows.isNotEmpty() && !hub.enabled("push")) {
            db.update("UPDATE local_delivery SET state='skipped' WHERE state='pending' AND due_at<=NOW()")
            return
        }
        for (row in rows) {
            val id = row["id"]
            val topic = row["topic"]
            if (topic==null) {
                db.update("UPDATE local_delivery SET state='unbound' WHERE id=? AND state='pending'",id)
                continue
            }
            if (db.update("UPDATE local_delivery SET attempts=attempts+1,due_at=DATE_ADD(NOW(),INTERVAL 10 SECOND) WHERE id=? AND state='pending'",id)==0) continue
            val body = when(row["kind"]) {
                "voice" -> "收到语音来电，请打开应用查看"
                "video" -> "收到视频来电，请打开应用查看"
                else -> "收到新消息，请打开应用查看"
            }
            val request = HttpRequest.newBuilder(URI.create("http://127.0.0.1:18388/$topic"))
                .timeout(Duration.ofSeconds(3)).header("Title","AlicoChat").header("Firebase","no")
                .POST(HttpRequest.BodyPublishers.ofString(body)).build()
            val ok = try { http.send(request,HttpResponse.BodyHandlers.discarding()).statusCode() in 200..299 }
                     catch (e: java.io.IOException) { false }
            db.update("""UPDATE local_delivery SET state=IF(?,'published',IF(attempts>=3,'failed','pending'))
                WHERE id=? AND state='pending'""",ok,id)
        }
    }
}
