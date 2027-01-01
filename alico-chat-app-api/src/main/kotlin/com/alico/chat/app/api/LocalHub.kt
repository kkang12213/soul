package com.alico.chat.app.api

import com.alico.chat.app.common.JWTUtil
import org.springframework.context.annotation.Profile
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.transaction.annotation.Transactional
import org.springframework.web.bind.annotation.*
import org.springframework.http.HttpStatus
import org.springframework.web.server.ResponseStatusException
import java.util.UUID

@RestController
@Profile("local")
@RequestMapping("/local/hub")
class LocalHub(private val ads:LocalAds,private val db:JdbcTemplate,private val events:LocalEvents) {
    private fun user() = JWTUtil.getSecurityUser()?.user?.userId ?: throw ResponseStatusException(HttpStatus.UNAUTHORIZED)
    private fun fail(msg:String):Nothing = throw ResponseStatusException(HttpStatus.BAD_REQUEST,msg)
    fun enabled(key:String) =
        db.queryForList("SELECT enabled FROM local_feature WHERE feature=?",Int::class.java,key).singleOrNull()==1

    fun requireEnabled(key:String) {
        if (!enabled(key)) fail("该功能暂未开放，请刷新")
    }
    fun allowed(id:Int,peer:Int) {
        if(db.queryForList("SELECT owner FROM local_relation WHERE kind='block' AND ((owner=? AND peer=?) OR (owner=? AND peer=?))",id,peer,peer,id).isNotEmpty())
            fail("当前无法互动")
    }

    private fun invisible(id:Int) = db.queryForList("""SELECT u.user_id FROM oc_user u
        JOIN local_relation r ON r.owner=u.user_id AND r.peer=u.user_id AND r.kind='invisible'
        WHERE u.user_id=? AND u.vip=1 AND u.vip_expire_time>UNIX_TIMESTAMP()""",id).isNotEmpty()

    @PostMapping("/invisible")
    @Transactional
    fun setInvisible(@RequestParam active:Boolean):Map<String,Boolean> {
        val id=user()
        val member=db.queryForObject("SELECT IF(vip=1 AND vip_expire_time>UNIX_TIMESTAMP(),1,0) FROM oc_user WHERE user_id=? FOR UPDATE",Int::class.java,id)==1
        if(active){
            requireEnabled("visit")
            if(!member) fail("仅有效会员可开启隐身访问")
            db.update("INSERT IGNORE INTO local_relation(owner,peer,kind) VALUES (?,?,'invisible')",id,id)
        } else db.update("DELETE FROM local_relation WHERE owner=? AND peer=? AND kind='invisible'",id,id)
        return mapOf("active" to active)
    }

    @GetMapping("/earnings")
    fun earnings():List<Map<String,Any?>> {
        requireEnabled("ledger")
        return db.queryForList("""SELECT kind, COUNT(*) AS entries, SUM(amount) AS total,
            SUM(IF(created_at>=CURDATE(),amount,0)) AS today,
            SUM(IF(created_at>=DATE_FORMAT(CURDATE(),'%Y-%m-01'),amount,0)) AS monthTotal
            FROM local_ledger WHERE user_id=? AND kind IN ('单条解锁收入','私聊入口收入') AND amount>0
            GROUP BY kind ORDER BY kind""",user())
    }

    fun summary(id:Int):Map<String,Any> {
        db.update("INSERT IGNORE INTO local_invite(uid,code) VALUES (?,?)",id,UUID.randomUUID().toString().take(8)+UUID.randomUUID().toString().take(4))
        return mapOf(
            "invisible" to invisible(id),
            "invite" to db.queryForMap("SELECT code,inviter,(SELECT COUNT(*) FROM local_invite WHERE inviter=?) AS total FROM local_invite WHERE uid=?",id,id),
            "relations" to db.queryForList("""SELECT IF(owner=?,peer,owner) AS uid,IF(owner=?,kind,CONCAT('in_',kind)) AS kind,
                DATE_FORMAT(touched,'%m-%d %H:%i') AS stamp FROM local_relation
                WHERE (owner=? AND kind IN ('heart','block','pin','mute')) OR (peer=? AND kind IN ('visit','heart')) ORDER BY touched DESC""",id,id,id,id),
            "cases" to db.queryForList("SELECT id,kind,peer,state,reply,DATE_FORMAT(created,'%m-%d %H:%i') AS stamp FROM local_case WHERE owner=? ORDER BY id DESC LIMIT 50",id),
            "notices" to db.queryForList("SELECT id,body FROM local_notice WHERE active=1 AND EXISTS(SELECT 1 FROM local_feature WHERE feature='notices' AND enabled=1) ORDER BY id DESC LIMIT 10"),
            "ads" to ads.select(id),
            "features" to db.queryForList("SELECT feature FROM local_feature WHERE enabled=1",String::class.java),
            "favorites" to db.queryForList("SELECT post FROM local_favorite WHERE owner=?",Int::class.java,id),
            "online" to if (enabled("online")) events.online() else emptyList())
    }

    @Transactional
    @PostMapping("/act")
    fun act(@RequestParam kind:String,@RequestParam(defaultValue="0") peer:Int,@RequestParam(defaultValue="") text:String):Map<String,Boolean> {
        val id=user()
        val note=text.trim()
        if (kind in setOf("pin", "mute", "heart", "favorite", "模拟认证", "主播申请", "公会入驻", "红娘牵线", "相亲预约")) {
            requireEnabled(kind)
        }
        if(kind=="favorite" || kind=="unfavorite") {
            if(kind=="favorite") {
                requireEnabled("feed")
                if(db.queryForList("SELECT activity_id FROM oc_activity WHERE activity_id=? AND is_hidden=0",peer).isEmpty()) fail("动态不可用")
                db.update("INSERT IGNORE INTO local_favorite(owner,post) VALUES (?,?)",id,peer)
            } else db.update("DELETE FROM local_favorite WHERE owner=? AND post=?",id,peer)
        } else if(kind=="invite") {
            requireEnabled("invite")
            val inviter=db.queryForList("SELECT uid FROM local_invite WHERE code=?",Int::class.java,note).firstOrNull() ?: fail("邀请码无效")
            if(inviter==id) fail("不能邀请自己")
            db.queryForList("SELECT uid FROM local_invite WHERE uid IN (?,?) ORDER BY uid FOR UPDATE",id,inviter)
            val visited=mutableSetOf(id)
            var next:Int?=inviter
            while(next!=null) {
                if(!visited.add(next)) fail("不能循环邀请")
                next=db.queryForMap("SELECT inviter FROM local_invite WHERE uid=? FOR UPDATE",next)["inviter"] as Int?
            }
            if(db.update("UPDATE local_invite SET inviter=?,bound=NOW() WHERE uid=? AND inviter IS NULL",inviter,id)!=1) fail("已绑定邀请人")
        } else if(kind in listOf("visit","heart","unheart","block","unblock","pin","unpin","mute","unmute")) {
            target(id,peer)
            if (kind.startsWith("un")) {
                db.update("DELETE FROM local_relation WHERE owner=? AND peer=? AND kind=?",id,peer,kind.removePrefix("un"))
            } else {
                if(kind!="block") allowed(id,peer)
                if (kind=="visit" && (!enabled("visit") || invisible(id))) return mapOf("ok" to true)
                if (kind=="pin" || kind=="mute") {
                    if (db.queryForList("""SELECT id FROM local_message m WHERE
                        ((sender=? AND recipient=?) OR (sender=? AND recipient=?))
                        AND NOT EXISTS(SELECT 1 FROM local_hidden WHERE owner=? AND message=m.id) LIMIT 1""",
                        id,peer,peer,id,id).isEmpty()) fail("会话不存在")
                }
                db.update("INSERT INTO local_relation(owner,peer,kind) VALUES (?,?,?) ON DUPLICATE KEY UPDATE touched=NOW()",id,peer,kind)
                if(kind=="block") {
                    db.update("DELETE FROM local_relation WHERE kind<>'block' AND ((owner=? AND peer=?) OR (owner=? AND peer=?))",id,peer,peer,id)
                    db.update("DELETE FROM oc_like_user WHERE (user_id=? AND like_user_id=?) OR (user_id=? AND like_user_id=?)",id,peer,peer,id)
                }
            }
        } else {
            if(kind !in listOf("注销申请","举报","客服","模拟认证","主播申请","公会入驻","红娘牵线","相亲预约")) fail("业务类型无效")
            if (kind=="注销申请") {
                requireEnabled("signoff")
                if (note!="确认申请注销") fail("请确认注销申请")
            }
            if(kind=="举报" || kind=="相亲预约") {
                target(id,peer)
                if(kind=="相亲预约") allowed(id,peer)
            } else if(peer!=0) fail("无需指定用户")
            if(note.isEmpty() || note.length>300) fail("请填写1至300字")
            if(kind=="模拟认证" && note!="本地测试") fail("模拟认证不收集身份资料")
            db.queryForMap("SELECT user_id FROM oc_user WHERE user_id=? FOR UPDATE",id)
            val once=kind in listOf("模拟认证","主播申请","公会入驻")
            if(db.queryForList("SELECT id FROM local_case WHERE owner=? AND kind=? AND peer=? AND (state='pending' OR (state='approved' AND ?))",id,kind,peer,once).isNotEmpty()) fail("已提交，请查看办理记录")
            db.update("INSERT INTO local_case(owner,peer,kind,note) VALUES (?,?,?,?)",id,peer,kind,note)
        }
        return mapOf("ok" to true)
    }
    private fun target(id:Int,peer:Int) {
        if(peer==id || db.queryForList("SELECT user_id FROM oc_user WHERE user_id=?",peer).isEmpty()) fail("用户无效")
    }

    @PostMapping("/message")
    fun message(@RequestParam op:String,@RequestParam message:Long):Map<String,Boolean> {
        val id=user()
        val row=db.queryForList("SELECT sender,recipient,gift_cost FROM local_message WHERE id=? AND (sender=? OR recipient=?)",message,id,id).singleOrNull() ?: fail("消息不可用")
        val sender=(row["sender"] as Number).toInt()
        val receiver=(row["recipient"] as Number).toInt()
        when(op) {
            "read" -> {
                requireEnabled("receipt")
                if(receiver!=id) fail("仅接收者可确认")
                if(db.update("INSERT INTO local_receipt(owner,peer,seen) VALUES (?,?,?) ON DUPLICATE KEY UPDATE seen=GREATEST(seen,VALUES(seen))",id,sender,message)>0)
                    events.send(sender,mapOf("type" to "refresh","peer" to id))
            }
            "hide" -> db.update("INSERT IGNORE INTO local_hidden(owner,message) VALUES (?,?)",id,message)
            "recall" -> {
                requireEnabled("recall")
                if(id!=sender || (row["gift_cost"] as Number).toInt()!=0) fail("只能撤回自己发送的普通消息")
                db.update("INSERT IGNORE INTO local_recalled(message) VALUES (?)",message)
                events.send(receiver,mapOf("type" to "refresh","peer" to id))
            }
            else -> fail("操作无效")
        }
        return mapOf("ok" to true)
    }
}
