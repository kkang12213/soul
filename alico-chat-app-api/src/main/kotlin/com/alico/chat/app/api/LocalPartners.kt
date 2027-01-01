package com.alico.chat.app.api

import com.alico.chat.app.common.JWTUtil
import org.springframework.context.annotation.Profile
import org.springframework.http.HttpStatus
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.transaction.annotation.Transactional
import org.springframework.web.bind.annotation.*
import org.springframework.web.server.ResponseStatusException

@RestController
@Profile("local")
@RequestMapping("/local/partners")
class LocalPartners(private val db: JdbcTemplate, private val hub: LocalHub) {
    private fun user() = JWTUtil.getSecurityUser()?.user?.userId ?: throw ResponseStatusException(HttpStatus.UNAUTHORIZED)
    private fun fail(reason: String): Nothing = throw ResponseStatusException(HttpStatus.BAD_REQUEST,reason)
    private fun approved(uid:Int, kind:String) = db.queryForList(
        "SELECT id FROM local_case WHERE owner=? AND kind=? AND state='approved' LIMIT 1",uid,kind).isNotEmpty()

    @GetMapping("/channel")
    fun channel(): Map<String,Any> {
        hub.requireEnabled("invite")
        val id = user()
        return mapOf("days" to db.queryForList("""SELECT DATE_FORMAT(bound,'%Y-%m-%d') AS day,COUNT(*) AS joins
            FROM local_invite WHERE inviter=? GROUP BY day ORDER BY day DESC LIMIT 30""",id),
            "summary" to db.queryForMap("""SELECT COUNT(DISTINCT i.uid) AS invited,
                COUNT(DISTINCT l.user_id) AS paying, COUNT(l.id) AS orders, COALESCE(SUM(r.yuan),0) AS simulatedYuan
                FROM local_invite i LEFT JOIN local_ledger l ON i.uid=l.user_id AND l.kind='模拟充值' AND l.created_at>=i.bound
                LEFT JOIN local_recharge r ON r.ledger_id=l.id WHERE i.inviter=?""",id))
    }

    @GetMapping("/guild")
    fun status(): Map<String,Any> {
        hub.requireEnabled("公会入驻")
        val id=user()
        val manager=approved(id,"公会入驻")
        val anchor=hub.enabled("主播申请") && approved(id,"主播申请")
        val result=mutableMapOf<String,Any>("manager" to manager, "anchor" to anchor)
        result["mine"]=db.queryForList("""SELECT r.peer AS uid,u.nickname AS name,r.kind FROM local_relation r
            JOIN oc_user u ON u.user_id=r.peer WHERE r.owner=? AND r.kind IN ('guild','guildApply')""",id)
        if(manager) result["members"]=db.queryForList("""SELECT r.owner AS uid,u.nickname AS name,r.kind,
            IF(r.kind='guild',(SELECT COALESCE(SUM(l.amount),0) FROM local_ledger l WHERE l.user_id=r.owner
                AND l.kind IN ('单条解锁收入','私聊入口收入') AND l.created_at>=r.touched),NULL) AS earned,
            IF(r.kind='guild',(SELECT COALESCE(SUM(TIMESTAMPDIFF(SECOND,c.connected_at,c.ended_at)),0)
                FROM local_call c WHERE (c.caller=r.owner OR c.callee=r.owner) AND c.connected_at>=r.touched
                AND c.ended_at>=c.connected_at),NULL) AS callSeconds
            FROM local_relation r JOIN oc_user u ON u.user_id=r.owner WHERE r.peer=? AND r.kind IN ('guild','guildApply')
            ORDER BY earned DESC, r.owner""",id)
        return result
    }

    @PostMapping("/guild")
    @Transactional
    fun change(@RequestParam op:String,@RequestParam peer:Int): Map<String,Boolean> {
        val id=user()
        if(peer==id || peer<=0) fail("请选择其他用户")
        val managing=op in listOf("accept","reject","remove")
        val host=if(managing) id else peer
        val member=if(managing) peer else id
        db.queryForList("SELECT user_id FROM oc_user WHERE user_id=? FOR UPDATE",member)
        if (managing && !approved(host,"公会入驻")) fail("仅限已通过审核的公会")
        if(op=="apply" || op=="accept") {
            hub.requireEnabled("公会入驻")
            hub.requireEnabled("主播申请")
            hub.allowed(id,peer)
            if(!approved(host,"公会入驻") || !approved(member,"主播申请")) fail("请先完成公会和主播审核")
        }
        val changed=when(op) {
            "apply" -> {
                if(db.queryForList("SELECT peer FROM local_relation WHERE owner=? AND kind IN ('guild','guildApply')",id).isNotEmpty())
                    fail("已有所属公会或待处理申请")
                db.update("INSERT INTO local_relation(owner,peer,kind) VALUES (?,?,'guildApply')",id,peer)
            }
            "accept" -> db.update("UPDATE local_relation SET kind='guild',touched=NOW() WHERE owner=? AND peer=? AND kind='guildApply'",member,host)
            "cancel","reject" -> db.update("DELETE FROM local_relation WHERE owner=? AND peer=? AND kind='guildApply'",member,host)
            "leave","remove" -> db.update("DELETE FROM local_relation WHERE owner=? AND peer=? AND kind='guild'",member,host)
            else -> fail("无效操作")
        }
        if(changed!=1) fail("关系已变化，请刷新")
        return mapOf("ok" to true)
    }
}
