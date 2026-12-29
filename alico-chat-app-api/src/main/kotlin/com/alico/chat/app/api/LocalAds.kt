package com.alico.chat.app.api

import com.alico.chat.app.common.JWTUtil
import org.springframework.context.annotation.Profile
import org.springframework.http.HttpStatus
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.transaction.annotation.Transactional
import org.springframework.web.bind.annotation.*
import org.springframework.web.server.ResponseStatusException
import java.util.UUID
import kotlin.random.Random

@Profile("local")
@RestController
@RequestMapping("/local/ads")
class LocalAds(private val db: JdbcTemplate) {
    private fun user() = JWTUtil.getSecurityUser()?.user?.userId ?: throw ResponseStatusException(HttpStatus.UNAUTHORIZED)
    private val day = "FLOOR((UNIX_TIMESTAMP()+28800)/86400)"

    // 选择与展示前共用一套条件，待确认的名额只保留十秒。
    private fun eligible(uid: Int, slot: String? = null): List<Map<String,Any>> {
        val filter = if (slot == null) "" else " AND p.slot=?"
        val args = if (slot == null) arrayOf<Any>(uid) else arrayOf<Any>(uid,slot)
        return db.queryForList("""SELECT p.slot,p.pos,p.caption,p.destination,p.duration AS seconds,
                p.weight,p.revision,p.daily_cap AS dailyCap,p.tracking,m.media_id AS media,
                IF(p.ends=0,0,p.ends-UNIX_TIMESTAMP()) AS expiresIn
            FROM local_ad_plan p JOIN local_feature f ON f.feature=p.slot AND f.enabled=1
            JOIN local_media m ON m.target=p.slot AND m.ref_id=p.pos AND m.photo IS NOT NULL
            JOIN oc_user u ON u.user_id=?
            WHERE (p.slot<>'stream' OR EXISTS(SELECT 1 FROM local_feature WHERE feature='feed' AND enabled=1))
            AND p.active=1 AND p.starts<=UNIX_TIMESTAMP() AND (p.ends=0 OR p.ends>UNIX_TIMESTAMP())
            AND (p.vip_free=0 OR IFNULL(u.vip,0)<>1 OR IFNULL(u.vip_expire_time,0)<=UNIX_TIMESTAMP())
            AND (p.daily_cap=0 OR p.daily_cap>(SELECT COUNT(*) FROM local_ad_view v
              WHERE v.uid=u.user_id AND v.slot=p.slot AND v.pos=p.pos AND v.day_no=$day
              AND (v.viewed IS NOT NULL OR v.issued>UNIX_TIMESTAMP()-10))) $filter""",*args)
    }

    private fun pick(rows:List<Map<String,Any>>): Map<String,Any> {
        var draw = Random.nextLong(rows.sumOf { (it["weight"] as Number).toLong() })
        return rows.first {
            draw -= (it["weight"] as Number).toLong()
            draw < 0
        }
    }

    fun select(uid:Int) = eligible(uid).groupBy { it["slot"] }.values.map { pick(it) }

    @GetMapping("/banner")
    fun banner(@RequestParam(defaultValue="banner") slot:String): Map<String,Any> {
        val uid = user()
        if (slot !in setOf("banner","stream","floating"))
            throw ResponseStatusException(HttpStatus.BAD_REQUEST,"轮播广告位无效")
        val rows = eligible(uid,slot)
        return if (rows.isEmpty()) emptyMap() else pick(rows)
    }

    @Transactional
    @PostMapping("/reserve")
    fun reserve(@RequestParam media:String, @RequestParam revision:Int): Map<String,Any> {
        val uid = user()
        // 同账号多设备同时打开时按账号串行核验剩余次数。
        db.queryForObject("SELECT user_id FROM oc_user WHERE user_id=? FOR UPDATE",Int::class.java,uid)
        val ad = eligible(uid).firstOrNull { it["media"]==media && it["revision"]==revision }
            ?: return mapOf("allowed" to false)
        if (ad["tracking"]==0 && ad["dailyCap"]==0) {
            return mapOf("allowed" to true,"expiresIn" to ad.getValue("expiresIn"))
        }
        val ticket = UUID.randomUUID().toString()
        db.update("""INSERT INTO local_ad_view(ticket,uid,slot,pos,day_no,issued,tracking,clickable)
            VALUES(?,?,?,?,$day,UNIX_TIMESTAMP(),?,?)""",ticket,uid,ad["slot"],ad["pos"],ad["tracking"],
            if (ad["destination"]=="none") 0 else 1)
        return mapOf("allowed" to true,"ticket" to ticket,"expiresIn" to ad.getValue("expiresIn"))
    }

    @PostMapping("/event")
    fun event(@RequestParam ticket:UUID, @RequestParam kind:String): Map<String,Boolean> {
        val uid = user()
        val condition = when (kind) {
            "view" -> "viewed=UNIX_TIMESTAMP() WHERE viewed IS NULL AND issued>UNIX_TIMESTAMP()-10 AND day_no=$day"
            "click" -> "clicked=UNIX_TIMESTAMP() WHERE clicked IS NULL AND viewed IS NOT NULL AND tracking=1 AND clickable=1"
            else -> throw ResponseStatusException(HttpStatus.BAD_REQUEST,"广告事件无效")
        }
        val count = db.update("UPDATE local_ad_view SET $condition AND ticket=? AND uid=?",ticket.toString(),uid)
        return mapOf("applied" to (count==1))
    }
}
