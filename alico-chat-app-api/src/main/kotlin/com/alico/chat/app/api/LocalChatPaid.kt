package com.alico.chat.app.api

import com.alico.chat.app.common.JWTUtil
import org.springframework.context.annotation.Profile
import org.springframework.http.HttpStatus
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.transaction.support.TransactionTemplate
import org.springframework.web.bind.annotation.*
import org.springframework.web.server.ResponseStatusException

@RestController
@Profile("local")
@RequestMapping("/local/chat")
class LocalChatPaid(
    private val hub: LocalHub,
    private val db: JdbcTemplate,
    private val tx: TransactionTemplate,
) {
    private fun me() = JWTUtil.getSecurityUser()?.user?.userId ?: throw ResponseStatusException(HttpStatus.UNAUTHORIZED)
    private fun reject(reason: String): Nothing = throw ResponseStatusException(HttpStatus.BAD_REQUEST, reason)
    private fun checkPrice(price: Int) {
        if (price !in 1..99999) reject("价格需为1至99999的整数金币")
    }
    private fun checkRequest(requestId: String) {
        if (!requestId.matches(Regex("[0-9]{10,24}"))) reject("请求编号无效")
    }
    private fun wallet(id: Int) {
        db.update("INSERT INTO oc_user_wallet(user_id,gold) VALUES (?,0) ON DUPLICATE KEY UPDATE gold=gold", id)
    }

    fun sessionLocked(viewer: Int, peer: Int): Boolean {
        if (!hub.enabled("chatPaidSession")) return false
        val gate = db.queryForList(
            "SELECT enabled FROM local_chat_gate WHERE owner=? AND peer=? AND enabled=1",
            peer, viewer
        )
        if (gate.isEmpty()) return false
        return db.queryForList(
            "SELECT owner FROM local_chat_gate_unlock WHERE owner=? AND payer=?",
            peer, viewer
        ).isEmpty()
    }

    @GetMapping("/session")
    fun session(@RequestParam peer: Int): Map<String, Any?> {
        val id = me()
        if (peer == id || db.queryForList("SELECT user_id FROM oc_user WHERE user_id=?", peer).isEmpty()) reject("用户无效")
        val mine = db.queryForList("SELECT enabled,price FROM local_chat_gate WHERE owner=? AND peer=?", id, peer).firstOrNull()
        val theirs = db.queryForList("SELECT enabled,price FROM local_chat_gate WHERE owner=? AND peer=?", peer, id).firstOrNull()
        val locked = sessionLocked(id, peer)
        return mapOf(
            "peer" to peer,
            "enabled" to ((mine?.get("enabled") as? Number)?.toInt() == 1),
            "price" to ((mine?.get("price") as? Number)?.toInt() ?: 0),
            "peerEnabled" to ((theirs?.get("enabled") as? Number)?.toInt() == 1),
            "peerPrice" to ((theirs?.get("price") as? Number)?.toInt() ?: 0),
            "locked" to locked,
            "feature" to hub.enabled("chatPaidSession"),
        )
    }

    @PostMapping("/session")
    fun saveSession(
        @RequestParam peer: Int,
        @RequestParam enabled: Int,
        @RequestParam(defaultValue = "0") price: Int,
    ): Map<String, Any> {
        val id = me()
        hub.requireEnabled("chatPaidSession")
        if (peer == id || db.queryForList("SELECT user_id FROM oc_user WHERE user_id=?", peer).isEmpty()) reject("用户无效")
        if (enabled !in listOf(0, 1)) reject("开关无效")
        if (enabled == 1) checkPrice(price)
        db.update(
            """INSERT INTO local_chat_gate(owner,peer,enabled,price) VALUES (?,?,?,?)
               ON DUPLICATE KEY UPDATE enabled=VALUES(enabled), price=IF(VALUES(enabled)=1, VALUES(price), price)""",
            id, peer, enabled, if (enabled == 1) price else 0
        )
        return mapOf("enabled" to (enabled == 1), "price" to if (enabled == 1) price else 0)
    }

    @PostMapping("/session/unlock")
    fun unlockSession(@RequestParam peer: Int, @RequestParam requestId: String,
                      @RequestParam expectedPrice: Int): Map<String, Any?> {
        val id = me()
        checkRequest(requestId)
        checkPrice(expectedPrice)
        return tx.execute { paySession(id, peer, requestId, expectedPrice) }!!
    }

    private fun paySession(id: Int, peer: Int, requestId: String, expectedPrice: Int): Map<String, Any?> {
        hub.requireEnabled("chatPaidSession")
        if (peer == id || db.queryForList("SELECT user_id FROM oc_user WHERE user_id=?", peer).isEmpty()) reject("用户无效")
        hub.allowed(id, peer)
        wallet(id)
        val balance = db.queryForObject("SELECT gold FROM oc_user_wallet WHERE user_id=? FOR UPDATE", Long::class.java, id) ?: 0
        if (db.queryForList("SELECT id FROM local_ledger WHERE user_id=? AND request_id=? FOR UPDATE", id, requestId).isNotEmpty()) {
            if (db.queryForList("SELECT price FROM local_chat_gate_unlock WHERE owner=? AND payer=? AND request_id=? AND price=? FOR UPDATE",
                    peer, id, requestId, expectedPrice).isEmpty()) reject("请求编号与解锁记录不符")
            return mapOf("applied" to false, "unlocked" to true, "gold" to balance)
        }
        val gate = db.queryForList(
            "SELECT price FROM local_chat_gate WHERE owner=? AND peer=? AND enabled=1 FOR UPDATE",
            peer, id
        ).firstOrNull() ?: reject("该私聊无需支付入口费")
        if (db.queryForList(
                "SELECT owner FROM local_chat_gate_unlock WHERE owner=? AND payer=? FOR UPDATE",
                peer, id
            ).isNotEmpty()
        ) return mapOf("applied" to false, "unlocked" to true, "gold" to balance)
        val price = (gate["price"] as Number).toInt()
        if (price != expectedPrice) reject("价格已变化，请刷新后重新确认")
        if (balance < price) reject("余额不足，当前余额 $balance，还差 ${price - balance}")
        db.update("UPDATE oc_user_wallet SET gold=gold-? WHERE user_id=?", price, id)
        db.update("INSERT INTO local_ledger(user_id,kind,amount,request_id) VALUES (?,?,?,?)", id, "私聊入口", -price, requestId)
        wallet(peer)
        db.update("UPDATE oc_user_wallet SET gold=gold+? WHERE user_id=?", price, peer)
        db.update("INSERT INTO local_ledger(user_id,kind,amount,request_id) VALUES (?,?,?,?)", peer, "私聊入口收入", price, requestId)
        db.update(
            "INSERT INTO local_chat_gate_unlock(owner,payer,price,request_id) VALUES (?,?,?,?)",
            peer, id, price, requestId
        )
        return mapOf("applied" to true, "unlocked" to true, "gold" to (balance - price))
    }

    @PostMapping("/unlock")
    fun unlockMessage(@RequestParam messageId: Long, @RequestParam requestId: String,
                      @RequestParam expectedPrice: Int): Map<String, Any?> {
        val id = me()
        checkRequest(requestId)
        checkPrice(expectedPrice)
        return tx.execute { payMessage(id, messageId, requestId, expectedPrice) }!!
    }

    private fun payMessage(id: Int, messageId: Long, requestId: String, expectedPrice: Int): Map<String, Any?> {
        hub.requireEnabled("chatPaidContent")
        wallet(id)
        val balance = db.queryForObject("SELECT gold FROM oc_user_wallet WHERE user_id=? FOR UPDATE", Long::class.java, id) ?: 0
        if (db.queryForList("SELECT id FROM local_ledger WHERE user_id=? AND request_id=? FOR UPDATE", id, requestId).isNotEmpty()) {
            if (db.queryForList("SELECT price FROM local_chat_unlock WHERE message_id=? AND user_id=? AND request_id=? AND price=? FOR UPDATE",
                    messageId, id, requestId, expectedPrice).isEmpty()) reject("请求编号与解锁记录不符")
            return mapOf("applied" to false, "unlocked" to true, "gold" to balance)
        }
        val msg = db.queryForList(
            "SELECT sender,recipient FROM local_message WHERE id=? FOR UPDATE",
            messageId
        ).firstOrNull() ?: reject("消息不可用")
        val sender = (msg["sender"] as Number).toInt()
        val recipient = (msg["recipient"] as Number).toInt()
        if (id != recipient) reject("只能解锁发给自己的付费内容")
        if (sessionLocked(id, sender)) reject("请先支付私聊入口费")
        hub.allowed(id, sender)
        if (db.queryForList("SELECT message FROM local_recalled WHERE message=?", messageId).isNotEmpty()) reject("消息已撤回")
        val paid = db.queryForList("SELECT price FROM local_chat_paid WHERE message_id=? FOR UPDATE", messageId).firstOrNull()
            ?: reject("该内容无需付费")
        if (db.queryForList(
                "SELECT message_id FROM local_chat_unlock WHERE message_id=? AND user_id=? FOR UPDATE",
                messageId, id
            ).isNotEmpty()
        ) return mapOf("applied" to false, "unlocked" to true, "gold" to balance)
        val price = (paid["price"] as Number).toInt()
        if (price != expectedPrice) reject("价格已变化，请刷新后重新确认")
        if (balance < price) reject("余额不足，当前余额 $balance，还差 ${price - balance}")
        db.update("UPDATE oc_user_wallet SET gold=gold-? WHERE user_id=?", price, id)
        db.update("INSERT INTO local_ledger(user_id,kind,amount,request_id) VALUES (?,?,?,?)", id, "单条解锁", -price, requestId)
        wallet(sender)
        db.update("UPDATE oc_user_wallet SET gold=gold+? WHERE user_id=?", price, sender)
        db.update("INSERT INTO local_ledger(user_id,kind,amount,request_id) VALUES (?,?,?,?)", sender, "单条解锁收入", price, requestId)
        db.update(
            "INSERT INTO local_chat_unlock(message_id,user_id,price,request_id) VALUES (?,?,?,?)",
            messageId, id, price, requestId
        )
        return mapOf("applied" to true, "unlocked" to true, "gold" to (balance - price))
    }
}
