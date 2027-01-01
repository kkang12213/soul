package com.alico.chat.app.api

import com.alico.chat.app.common.JWTUtil
import org.springframework.context.annotation.Profile
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.transaction.annotation.Transactional
import org.springframework.web.bind.annotation.*
import org.springframework.web.server.ResponseStatusException
import org.springframework.http.HttpStatus
import java.time.LocalDate
import java.time.ZoneId

@RestController
@Profile("local")
@RequestMapping("/local")
class LocalSocial(private val admission: LocalAdmission, private val hub:LocalHub, private val push: LocalPush, private val db: JdbcTemplate, private val tx: org.springframework.transaction.support.TransactionTemplate) {
    private val packs = listOf(800, 1710, 5220, 11880, 26820, 53820, 115200, 268920, 449820)
    private val original = packs.zip(listOf(8,19,58,132,298,598,1280,2988,4998)).toMap()
    private fun rules(): Map<String,Int> {
        val values = db.queryForList("SELECT `key` AS code,value FROM oc_custom_config WHERE `key` LIKE 'local.%'")
            .associate { it["code"].toString().removePrefix("local.") to it["value"].toString() }
        return (listOf("initial","daily","member") + packs.map { "pack$it" }).associateWith { key ->
            val min = if (key=="daily" || key=="member") 1 else 0
            values[key]?.toIntOrNull()?.takeIf { it in min..100000 } ?: reject("运营配置缺失或无效，请联系管理员")
        }
    }
    private fun me() = JWTUtil.getSecurityUser()?.user?.userId ?: throw ResponseStatusException(HttpStatus.UNAUTHORIZED)
    private fun day() = "day-" + LocalDate.now(ZoneId.of("Asia/Shanghai"))
    private fun reject(reason: String): Nothing = throw ResponseStatusException(HttpStatus.BAD_REQUEST, reason)
    private fun wallet(id: Int, initial:Int) {
        db.update("INSERT INTO oc_user_wallet(user_id,gold) VALUES (?,?) ON DUPLICATE KEY UPDATE gold=gold", id,initial)
    }

    @PostMapping("/profile")
    @Transactional
    fun profile(@RequestParam name: String, @RequestParam bio: String, @RequestParam interests: String,
                @RequestParam(required=false) birthday:String?, @RequestParam(required=false) height:String?,
                @RequestParam(required=false) weight:String?, @RequestParam(required=false) city:String?, @RequestParam(required=false) profession:String?): Map<String,Boolean> {
        if (name.isBlank() || name.length > 20 || bio.length > 80 || interests.length > 100) reject("资料长度无效")
        val id = me()
        hub.requireEnabled("profile")
        admission.validateEdit(birthday)
        if (!birthday.isNullOrEmpty()) {
            val born = try { LocalDate.parse(birthday) } catch (e: java.time.format.DateTimeParseException) { reject("生日无效") }
            if (born.isAfter(LocalDate.now(ZoneId.of("Asia/Shanghai"))) || born.year < 1900) reject("生日无效")
        }
        for (number in listOf(height,weight)) {
            if (!number.isNullOrEmpty() && !number.matches(Regex("[1-9][0-9]{0,2}"))) reject("身高体重需填写正整数")
        }
        if ((city?.length ?: 0)>30) reject("城市名称过长")
        if ((profession?.length ?: 0)>30) reject("职业过长")
        db.update("UPDATE oc_user SET nickname=? WHERE user_id=?",name.trim(),id)
        db.update("""INSERT INTO oc_user_info(user_id,`describe`,act_clas_name) VALUES (?,?,?)
            ON DUPLICATE KEY UPDATE `describe`=?,act_clas_name=?""",id,bio,interests,bio,interests)
        db.update("""UPDATE oc_user_info SET birthday=COALESCE(?,birthday),height=COALESCE(?,height),
            weight=COALESCE(?,weight),profession=COALESCE(?,profession),live_city=COALESCE(?,live_city) WHERE user_id=?""",birthday,height,weight,profession,city,id)
        return mapOf("saved" to true)
    }

    @GetMapping("/home")
    @Transactional
    fun home(): Map<String,Any> {
        val id = me()
        val settings = rules()
        wallet(id,settings.getValue("initial"))
        val available = packs.filter { settings.getValue("pack$it")>0 }
        val people = db.queryForList("""SELECT u.user_id AS uid,u.nickname AS name,u.avatar,u.vip_expire_time AS expiry,IF(u.vip=1 AND u.vip_expire_time>UNIX_TIMESTAMP(),1,0) AS member,u.sex,TIMESTAMPDIFF(YEAR,NULLIF(i.birthday,''),CURDATE()) AS age,i.height,i.weight,i.live_city AS city,i.profession,i.`describe` AS bio,i.act_clas_name AS interests,
            (SELECT COUNT(*) FROM oc_like_user f WHERE f.user_id=? AND f.like_user_id=u.user_id) AS following,
            (SELECT COUNT(*) FROM oc_like_user f WHERE f.user_id=u.user_id AND f.like_user_id=?) AS fan,
            m.gift_cost AS giftCost,
            CASE
              WHEN EXISTS(SELECT 1 FROM local_chat_gate g WHERE g.owner=u.user_id AND g.peer=? AND g.enabled=1
                AND EXISTS(SELECT 1 FROM local_feature WHERE feature='chatPaidSession' AND enabled=1)
                AND NOT EXISTS(SELECT 1 FROM local_chat_gate_unlock x WHERE x.owner=g.owner AND x.payer=?)) THEN '需付费进入'
              WHEN EXISTS(SELECT 1 FROM local_recalled WHERE message=m.id) THEN '消息已撤回'
              WHEN m.sender=u.user_id AND EXISTS(SELECT 1 FROM local_chat_paid p WHERE p.message_id=m.id)
                AND NOT EXISTS(SELECT 1 FROM local_chat_unlock k WHERE k.message_id=m.id AND k.user_id=?) THEN '[付费内容]'
              ELSE m.body
            END AS lastText,m.id AS lastId,DATE_FORMAT(m.created_at,'%H:%i') AS stamp
            FROM oc_user u LEFT JOIN oc_user_info i ON i.user_id=u.user_id LEFT JOIN local_message m ON m.id=(
            SELECT MAX(x.id) FROM local_message x WHERE NOT EXISTS(SELECT 1 FROM local_hidden WHERE owner=? AND message=x.id) AND (
            (x.sender=? AND x.recipient=u.user_id) OR (x.sender=u.user_id AND x.recipient=?)))
            WHERE u.user_id<>? ORDER BY m.id DESC,u.user_id""", id,id,id,id,id,id,id,id,id)
        val today = LocalDate.now(ZoneId.of("Asia/Shanghai"))
        val signedDays = db.queryForList("SELECT request_id FROM local_ledger WHERE user_id=? AND kind='签到' ORDER BY id DESC LIMIT 7",String::class.java,id)
        return mapOf("profile" to db.queryForMap("""SELECT i.birthday,i.height,i.weight,i.live_city AS city,i.profession,u.nickname AS name,u.avatar,u.vip_expire_time AS expiry,IF(u.vip=1 AND u.vip_expire_time>UNIX_TIMESTAMP(),1,0) AS member,i.`describe` AS bio,i.act_clas_name AS interests
            FROM oc_user u LEFT JOIN oc_user_info i ON u.user_id=i.user_id WHERE u.user_id=?""",id),
            "week" to (1..7).map { "day-" + today.plusDays((it-today.dayOfWeek.value).toLong()) in signedDays },
            "presents" to db.queryForList("""SELECT m.sender,m.body,m.gift_cost AS cost,u.nickname AS name,u.avatar,u.vip_expire_time AS expiry,IF(u.vip=1 AND u.vip_expire_time>UNIX_TIMESTAMP(),1,0) AS member,DATE_FORMAT(m.created_at,'%m-%d %H:%i') AS stamp
            FROM local_message m JOIN oc_user u ON u.user_id=IF(m.sender=?,m.recipient,m.sender)
            WHERE (m.sender=? OR m.recipient=?) AND m.gift_cost>0 ORDER BY m.id DESC LIMIT 100""",id,id,id),
            "hub" to hub.summary(id),"users" to people, "packs" to available,
            "prices" to available.map { settings.getValue("pack$it") },
            "daily" to settings.getValue("daily"), "memberDaily" to settings.getValue("member"),
            "recharges" to db.queryForList("SELECT l.id,l.user_id AS uid,l.amount,r.channel,r.yuan,DATE_FORMAT(l.created_at,'%Y-%m-%d %H:%i') AS stamp FROM local_recharge r JOIN local_ledger l ON l.id=r.ledger_id WHERE l.user_id=? ORDER BY l.id DESC LIMIT 30",id),
            "catalog" to db.queryForList("SELECT slot,name,price,premium,enabled FROM local_gift ORDER BY slot"),
            "bag" to db.queryForList("""SELECT g.slot,g.name,b.paid AS price,b.quantity FROM local_bag b
              JOIN local_gift g ON g.slot=b.slot WHERE b.user_id=? AND b.quantity>0 ORDER BY g.slot,b.paid""",id),
            "photos" to db.queryForList("SELECT ref_id AS post,media_id AS media FROM local_media WHERE target='post' AND photo IS NOT NULL AND EXISTS (SELECT 1 FROM oc_activity WHERE activity_id=ref_id AND is_hidden=0) ORDER BY ref_id DESC LIMIT 50"),
            "gold" to db.queryForObject("SELECT gold FROM oc_user_wallet WHERE user_id=?",Long::class.java,id),
            "ledger" to db.queryForList("SELECT kind,amount,request_id AS ref FROM local_ledger WHERE user_id=? ORDER BY id DESC LIMIT 30",id),
            "signed" to (db.queryForList("SELECT id FROM local_ledger WHERE user_id=? AND request_id=?",id,day()).isNotEmpty()))
    }

    @GetMapping("/ledger")
    fun ledger(@RequestParam(required=false) before:Long?,
               @RequestParam(defaultValue="all") direction:String): List<Map<String,Any?>> {
        val id = me()
        hub.requireEnabled("ledger")
        if (before != null && before <= 0) reject("账单游标无效")
        val condition = when (direction) {
            "all" -> ""
            "in" -> "AND amount>0"
            "out" -> "AND amount<0"
            else -> reject("收支类型无效")
        }
        return db.queryForList("""SELECT id,kind,amount,DATE_FORMAT(created_at,'%Y-%m-%d %H:%i:%s') AS stamp
            FROM local_ledger WHERE user_id=? AND id<? $condition ORDER BY id DESC LIMIT 30""",
            id,before ?: Long.MAX_VALUE)
    }

    @GetMapping("/thread")
    fun thread(@RequestParam peer: Int, @RequestParam(required=false) before:Long?): List<Map<String,Any?>> {
        val id = me()
        if (db.queryForList("""SELECT 1 FROM local_chat_gate g WHERE g.owner=? AND g.peer=? AND g.enabled=1
            AND EXISTS(SELECT 1 FROM local_feature WHERE feature='chatPaidSession' AND enabled=1)
            AND NOT EXISTS(SELECT 1 FROM local_chat_gate_unlock x WHERE x.owner=g.owner AND x.payer=?)""", peer, id, id).isNotEmpty()) {
            return emptyList()
        }
        if (before != null) {
            hub.requireEnabled("history")
            if (before <= 0) reject("消息游标无效")
        }
        val rows = db.queryForList("""SELECT id,sender,IF(r.message IS NULL,body,'消息已撤回') AS body,gift_cost AS cost,
            IF(r.message IS NULL,0,1) AS recalled,
            IF(EXISTS(SELECT 1 FROM local_feature WHERE feature='receipt' AND enabled=1) AND EXISTS(SELECT 1 FROM local_receipt WHERE owner=recipient AND peer=sender AND seen>=local_message.id),1,0) AS seen,
            (SELECT media_id FROM local_media WHERE target='chat' AND ref_id=local_message.id AND r.message IS NULL AND photo IS NOT NULL) AS media,
            (SELECT media_id FROM local_media WHERE target IN ('chatAudio','chatVideo') AND ref_id=local_message.id AND r.message IS NULL AND photo IS NOT NULL) AS clip,
            (SELECT price FROM local_chat_paid p WHERE p.message_id=local_message.id) AS paidPrice,
            (SELECT hint FROM local_chat_paid p WHERE p.message_id=local_message.id) AS paidHint,
            EXISTS(SELECT 1 FROM local_chat_unlock k WHERE k.message_id=local_message.id AND k.user_id=?) AS unlocked,
            DATE_FORMAT(created_at,IF(?,'%Y-%m-%d %H:%i','%H:%i')) AS stamp
            FROM local_message LEFT JOIN local_recalled r ON r.message=local_message.id
            WHERE local_message.id<? AND NOT EXISTS(SELECT 1 FROM local_hidden WHERE owner=? AND message=local_message.id)
            AND ((sender=? AND recipient=?) OR (sender=? AND recipient=?)) ORDER BY id DESC LIMIT 100""",
            id, before != null,before ?: Long.MAX_VALUE,id,id,peer,peer,id)
        rows.forEach { row ->
            val paidPrice = row["paidPrice"]
            val sender = (row["sender"] as Number).toInt()
            val recalled = (row["recalled"] as Number).toInt() == 1
            val unlocked = (row["unlocked"] as Number).toInt() == 1
            val locked = paidPrice != null && sender != id && !unlocked && !recalled
            row["paid"] = if (paidPrice != null) 1 else 0
            row["locked"] = if (locked) 1 else 0
            row["price"] = paidPrice
            row["hint"] = row.remove("paidHint")
            row.remove("paidPrice")
            row.remove("unlocked")
            row["unlocked"] = if (paidPrice != null && (unlocked || sender == id)) 1 else 0
            if (locked) {
                row["body"] = "[付费内容]"
                row["media"] = null
            }
        }
        return rows
    }

    @PostMapping("/action")
    fun action(@RequestParam kind: String, @RequestParam(defaultValue="legacy") channel:String, @RequestParam requestId: String,
               @RequestParam(defaultValue="0") price: Int, @RequestParam(defaultValue="0") peer: Int, @RequestParam(defaultValue="") value: String): Map<String,Boolean> {
        return tx.execute { applyAction(kind, channel, requestId, price, peer, value) }!!
    }

    private fun applyAction(kind: String, channel: String, requestId: String, price: Int, peer: Int, value: String): Map<String,Boolean> {
        val id = me()
        if (!requestId.matches(Regex("[0-9]{10,24}"))) reject("请求编号无效")
        val key = if (kind == "签到") day() else requestId
        val chat = kind in listOf("聊天","送礼","背包赠送")
        if(chat) hub.allowed(id,peer)
        if (chat && (peer == id || value.isBlank() || value.codePointCount(0, value.length) > 500 ||
            db.queryForList("SELECT user_id FROM oc_user WHERE user_id=?",peer).isEmpty())) reject("收件人或内容无效")
        when (kind) {
            "签到", "购买", "送礼" -> hub.requireEnabled(kind)
            "聊天" -> hub.requireEnabled("textChat")
            "背包赠送" -> hub.requireEnabled("送礼")
        }
        val settings = rules()
        wallet(id,settings.getValue("initial"))
        val balance = db.queryForObject("SELECT gold FROM oc_user_wallet WHERE user_id=? FOR UPDATE",Long::class.java,id)
        if (db.queryForList("SELECT id FROM local_ledger WHERE user_id=? AND request_id=? FOR UPDATE",id,key).isNotEmpty() ||
            db.queryForList("SELECT id FROM local_message WHERE sender=? AND request_id=? FOR UPDATE",id,key).isNotEmpty()) {
            if (kind == "模拟充值") {
                val amount = value.toIntOrNull() ?: reject("档位无效")
                val expected = if (price == 0) original[amount] else price
                if (db.queryForList("""SELECT l.id FROM local_ledger l JOIN local_recharge r ON r.ledger_id=l.id
                    WHERE l.user_id=? AND l.request_id=? AND l.kind=? AND l.amount=? AND r.channel=? AND r.yuan=? FOR UPDATE""",
                        id, key, kind, amount, channel, expected).isEmpty()) reject("请求编号与充值记录不符")
            }
            return mapOf("applied" to false)
        }
        val vip = db.queryForObject("SELECT IF(vip=1 AND vip_expire_time>UNIX_TIMESTAMP(),1,0) FROM oc_user WHERE user_id=? FOR UPDATE",Int::class.java,id)==1
        var cost = 0
        var slot = 0
        if (kind in listOf("送礼","购买","背包赠送")) {
            val gift = db.queryForList("SELECT * FROM local_gift WHERE name=? FOR UPDATE",value).firstOrNull() ?: reject("礼物无效")
            slot = gift["slot"] as Int
            if (kind == "背包赠送") {
                if (db.update("UPDATE local_bag SET quantity=quantity-1 WHERE user_id=? AND slot=? AND paid=? AND quantity>0",id,slot,price)!=1)
                    reject("背包库存不足")
                cost = price
            } else {
                if (gift["enabled"] != 1 || gift["price"] != price) reject("商品已变更，请刷新商城")
                if (gift["premium"] == 1 && !vip) reject("此礼物仅限会员购买")
                cost = price
            }
        }
        if(kind=="模拟充值") hub.requireEnabled("recharge")
        val amount = when (kind) {
            "签到" -> settings.getValue(if(vip) "member" else "daily")
            "模拟充值" -> value.toIntOrNull()?.takeIf { it in packs } ?: reject("档位无效")
            "送礼","购买" -> -cost
            "背包赠送","聊天" -> 0
            "模拟开通" -> {
                if (vip) reject("当前会员仍有效")
                val days=value.ifEmpty { "30" }.toIntOrNull()?.takeIf { it in listOf(30,90,365) } ?: reject("会员期限无效")
                hub.requireEnabled("vip$days")
                db.update("UPDATE oc_user SET vip=1,vip_expire_time=UNIX_TIMESTAMP()+? WHERE user_id=?",days*86400,id)
                0
            }
            else -> reject("操作无效")
        }
        if (kind=="模拟充值") {
            if (channel !in listOf("wechat","alipay","legacy")) reject("充值方式无效")
            hub.requireEnabled(channel)
            val yuan = settings.getValue("pack$amount")
            if (yuan==0 || (if (price==0) original[amount] else price)!=yuan)
                reject("充值档位已变化，请刷新后重选")
        }
        if (balance + amount < 0) reject("余额不足")
        if (kind == "购买") db.update("""INSERT INTO local_bag(user_id,slot,paid,quantity) VALUES (?,?,?,1)
            ON DUPLICATE KEY UPDATE quantity=quantity+1""",id,slot,cost)
        if (amount != 0 || kind == "模拟开通") {
            db.update("UPDATE oc_user_wallet SET gold=gold+? WHERE user_id=?",amount,id)
            db.update("INSERT INTO local_ledger(user_id,kind,amount,request_id) VALUES (?,?,?,?)",id,kind,amount,key)
        }
        if (kind=="模拟充值") {
            db.update("INSERT INTO local_recharge(ledger_id,channel,yuan) VALUES (LAST_INSERT_ID(),?,?)",channel,settings.getValue("pack$amount"))
        }
        if (chat) {
            db.update("INSERT INTO local_message(sender,recipient,body,gift_cost,request_id) VALUES (?,?,?,?,?)",
                id,peer,value.trim(),cost,key)
            val messageId = db.queryForList("SELECT LAST_INSERT_ID()",Long::class.java).single()
            push.message(id,peer,messageId)
        }
        return mapOf("applied" to true)
    }
}
