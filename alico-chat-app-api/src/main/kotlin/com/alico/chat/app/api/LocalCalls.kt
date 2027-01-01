package com.alico.chat.app.api

import com.alico.chat.app.common.JWTUtil
import org.springframework.context.annotation.Profile
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.scheduling.annotation.Scheduled
import org.springframework.web.bind.annotation.*
import org.springframework.http.HttpStatus
import org.springframework.web.server.ResponseStatusException
import java.util.UUID
import javax.annotation.PostConstruct

@RestController
@Profile("local")
@RequestMapping("/local/calls")
class LocalCalls(private val hub:LocalHub, private val db: JdbcTemplate, private val events: LocalEvents, private val push: LocalPush) {
    private class Call(val caller:Int,val callee:Int,val mode:String,val offer:String) {
        val id=UUID.randomUUID().toString()
        var answer=""
        var state="ringing"
        var deadline=java.lang.System.currentTimeMillis()+45000
        val alive=mutableMapOf<Int,Long>()
        fun view(user:Int)=mapOf("id" to id,"mode" to mode,"state" to state,
            "incoming" to (user==callee),"peer" to if(user==caller) callee else caller,
            "sdp" to if(user==caller) answer else offer)
    }
    private val active=mutableMapOf<Int,Call>()
    private fun me()=JWTUtil.getSecurityUser()?.user?.userId ?: throw ResponseStatusException(HttpStatus.UNAUTHORIZED)
    private fun reject(reason:String):Nothing=throw ResponseStatusException(HttpStatus.BAD_REQUEST,reason)

    @PostConstruct
    fun resetSessions() {
        db.update("UPDATE local_call SET state='interrupted',ended_at=NOW() WHERE ended_at IS NULL")
    }

    @GetMapping("/current")
    @Synchronized
    fun current():Map<String,Any> {
        val user=me()
        val call = active[user] ?: return emptyMap()
        val ticket = push.answerTicket(call.id)
        return if (user == call.callee && call.state == "ringing" && ticket != null) {
            call.view(user) + ("answerTicket" to ticket)
        } else call.view(user)
    }

    @GetMapping("/history")
    fun history():List<Map<String,Any?>> {
        val user=me()
        hub.requireEnabled("callHistory")
        return db.queryForList("""SELECT caller,callee,mode,state,DATE_FORMAT(started_at,'%m-%d %H:%i') AS stamp,
          TIMESTAMPDIFF(SECOND,connected_at,ended_at) AS duration FROM local_call
          WHERE caller=? OR callee=? ORDER BY started_at DESC LIMIT 50""",user,user)
    }

    private fun notify(c:Call) {
        val event=mapOf("type" to "call","id" to c.id,"mode" to c.mode,"state" to c.state)
        events.send(c.caller,event)
        events.send(c.callee,event)
    }

    private fun end(c:Call,state:String) {
        db.update("UPDATE local_call SET state=?,ended_at=NOW() WHERE call_id=?",state,c.id)
        db.update("UPDATE local_delivery SET state='cancelled' WHERE ref_id=? AND state='pending'",c.id)
        push.cancelAnswer(c.id)
        active.remove(c.caller)
        active.remove(c.callee)
        c.state=state
        notify(c)
    }

    @PostMapping("/signal")
    @Synchronized
    fun signal(@RequestParam op:String,@RequestParam(defaultValue="") id:String,
               @RequestParam(defaultValue="0") peer:Int,@RequestParam(defaultValue="") mode:String,
               @RequestParam(defaultValue="") sdp:String):Map<String,Any> {
        val user=me()
        if (op in listOf("invite","answer") && (!sdp.startsWith("v=0") || sdp.length>100000)) reject("无效通话描述")
        if(op=="invite") {
            if(user==peer || mode !in listOf("voice","video") || db.queryForList("SELECT user_id FROM oc_user WHERE user_id=?",peer).isEmpty()) reject("通话对象无效")
            hub.requireEnabled(mode)
            hub.allowed(user,peer)
            if(user in active || peer in active) reject("当前线路忙")
            val c=Call(user,peer,mode,sdp)
            db.update("INSERT INTO local_call(call_id,caller,callee,mode,state) VALUES (?,?,?,?,'ringing')",c.id,user,peer,mode)
            push.enqueue(peer,mode,c.id)
            active[user]=c
            active[peer]=c
            notify(c)
            return c.view(user)
        }
        val c=active[user]?.takeIf { it.id==id } ?: reject("通话已结束")
        when(op) {
            "answer" -> {
                if(user!=c.callee||c.state!="ringing") reject("不能接听")
                db.update("UPDATE local_call SET state='connecting',answered_at=NOW() WHERE call_id=?",id)
                push.cancelAnswer(c.id)
                c.answer=sdp
                c.state="connecting"
                c.deadline=java.lang.System.currentTimeMillis()+30000
                notify(c)
            }
            "alive" -> {
                if(c.state=="ringing") reject("未接通")
                c.alive[user]=java.lang.System.currentTimeMillis()
                if(c.state=="connecting" && c.alive.size==2) {
                    db.update("UPDATE local_call SET state='connected',connected_at=NOW() WHERE call_id=?",id)
                    c.state="connected"
                    notify(c)
                }
            }
            "end" -> end(c,if(c.state!="ringing") "ended" else if(user==c.callee) "declined" else "cancelled")
            "failed" -> end(c,"failed")
            else -> reject("操作无效")
        }
        return c.view(user)
    }

    @Scheduled(fixedDelay=2000)
    @Synchronized
    fun expire() {
        val now=java.lang.System.currentTimeMillis()
        active.values.toSet().forEach { c ->
            if(c.state=="connected") {
                if(c.alive.values.any { now-it>25000 }) end(c,"interrupted")
            } else if(now>c.deadline) end(c,if(c.state=="ringing") "missed" else "failed")
        }
    }
}
