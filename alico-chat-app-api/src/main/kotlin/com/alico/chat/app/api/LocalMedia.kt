package com.alico.chat.app.api

import com.alico.chat.app.common.JWTUtil
import com.alico.chat.app.sql.bean.Activity
import com.alico.chat.app.sql.mapper.ActivityMapper
import org.springframework.context.annotation.Profile
import org.springframework.http.HttpStatus
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.transaction.annotation.Transactional
import org.springframework.web.bind.annotation.*
import org.springframework.web.multipart.MultipartFile
import org.springframework.web.server.ResponseStatusException
import java.awt.image.BufferedImage
import java.io.ByteArrayOutputStream
import java.util.UUID
import javax.imageio.ImageIO

@RestController
@Profile("local")
@RequestMapping("/local/media")
class LocalMedia(private val hub:LocalHub, private val push: LocalPush, private val db: JdbcTemplate, private val activities: ActivityMapper) {
    private fun invalid(): Nothing = throw ResponseStatusException(HttpStatus.BAD_REQUEST, "请选择 5 MB 内的有效 JPEG 或 PNG 图片")
    private fun jpeg(file: MultipartFile): ByteArray {
        if (file.isEmpty || file.size > 5 * 1024 * 1024) invalid()
        try {
            file.inputStream.use { input ->
                ImageIO.createImageInputStream(input).use { stream ->
                    val reader = ImageIO.getImageReaders(stream).asSequence().firstOrNull() ?: invalid()
                    try {
                        reader.input = stream
                        if (reader.formatName.lowercase() !in listOf("jpeg","png")) invalid()
                        val w = reader.getWidth(0)
                        val h = reader.getHeight(0)
                        if (w !in 1..8192 || h !in 1..8192 || w.toLong()*h > 20000000) invalid()
                        val scale = minOf(1.0, 1600.0 / maxOf(w,h))
                        val out = BufferedImage(maxOf(1,(w*scale).toInt()),maxOf(1,(h*scale).toInt()),BufferedImage.TYPE_INT_RGB)
                        val g = out.createGraphics()
                        try { g.drawImage(reader.read(0),0,0,out.width,out.height,java.awt.Color.WHITE,null) }
                        finally { g.dispose() }
                        return ByteArrayOutputStream().apply { ImageIO.write(out,"jpeg",this) }.toByteArray()
                    } finally { reader.dispose() }
                }
            }
        } catch (e: java.io.IOException) { invalid() }
    }

    @PostMapping
    @Transactional
    fun upload(@RequestParam file: MultipartFile, @RequestParam target: String,
               @RequestParam(defaultValue="0") peer: Int, @RequestParam(defaultValue="") text: String,
               @RequestParam(defaultValue="0") paid: Int, @RequestParam(defaultValue="0") price: Int,
               @RequestParam(defaultValue="") hint: String): Map<String,String> {
        val id = JWTUtil.getSecurityUser()?.user?.userId ?: throw ResponseStatusException(HttpStatus.UNAUTHORIZED)
        val key = UUID.randomUUID().toString()
        if (target !in listOf("avatar","post","chat") || text.codePointCount(0, text.length) > 255 ||
            (target == "chat" && (peer == id || db.queryForList("SELECT user_id FROM oc_user WHERE user_id=?",peer).isEmpty())))
            throw ResponseStatusException(HttpStatus.BAD_REQUEST,"图片用途或收件人错误")
        when (target) {
            "avatar" -> hub.requireEnabled("avatar")
            "post" -> {
                hub.requireEnabled("feed")
                hub.requireEnabled("publish")
                hub.requireEnabled("postImage")
            }
            "chat" -> {
                hub.requireEnabled("chatImage")
                hub.allowed(id,peer)
                if (paid !in listOf(0,1)) throw ResponseStatusException(HttpStatus.BAD_REQUEST,"付费设置无效")
                if (paid == 1) {
                    hub.requireEnabled("chatPaidContent")
                    if (price !in 1..99999) throw ResponseStatusException(HttpStatus.BAD_REQUEST,"价格需为1至99999的整数金币")
                    if (hint.trim().let { it.codePointCount(0, it.length) } > 20) throw ResponseStatusException(HttpStatus.BAD_REQUEST,"解锁说明不能超过20字")
                }
            }
        }
        val bytes = jpeg(file)
        val ref = when(target) {
            "avatar" -> {
                db.update("UPDATE oc_user SET avatar=? WHERE user_id=?",key,id)
                null
            }
            "post" -> {
                val post = Activity(userId=id,content=text.trim(),images=key,imagesCount=1,activityType=1,labelCode="DEFAULT")
                activities.insert(post)
                post.activityId.toLong()
            }
            else -> {
                db.update("INSERT INTO local_message(sender,recipient,body,request_id) VALUES (?,?,'[图片]',?)",id,peer,key)
                db.queryForObject("SELECT LAST_INSERT_ID()",Long::class.java)
            }
        }
        db.update("INSERT INTO local_media(media_id,owner_id,target,peer,ref_id,photo) VALUES (?,?,?,?,?,?)",key,id,target,peer,ref,bytes)
        if (target=="chat" && paid==1 && ref!=null) {
            db.update("INSERT INTO local_chat_paid(message_id,price,hint) VALUES (?,?,?)", ref, price, hint.trim())
        }
        if (target=="chat" && ref!=null) {
            push.message(id,peer,ref)
        }
        return mapOf("media" to key)
    }

    @PostMapping("/clip")
    @Transactional
    fun clip(@RequestParam peer:Int,@RequestParam file: MultipartFile): Map<String,String> {
        val id = JWTUtil.getSecurityUser()?.user?.userId ?: throw ResponseStatusException(HttpStatus.UNAUTHORIZED)
        val audio = file.contentType?.substringBefore(';')=="audio/webm"
        if (!audio && file.contentType?.substringBefore(';')!="video/webm")
            throw ResponseStatusException(HttpStatus.BAD_REQUEST,"仅支持 WebM 音频或视频")
        hub.requireEnabled(if(audio) "voice" else "video")
        hub.allowed(id,peer)
        if(peer==id || db.queryForList("SELECT user_id FROM oc_user WHERE user_id=?",peer).isEmpty())
            throw ResponseStatusException(HttpStatus.BAD_REQUEST,"请选择其他用户")
        if(file.size !in 32L..921600L) throw ResponseStatusException(HttpStatus.BAD_REQUEST,"文件需在 900 KB 以内")
        val bytes=file.bytes
        if (!bytes.copyOfRange(0,4).contentEquals(byteArrayOf(26,69,-33,-93)) ||
            !String(bytes,0,minOf(128,bytes.size),Charsets.ISO_8859_1).contains("webm"))
            throw ResponseStatusException(HttpStatus.BAD_REQUEST,"文件不是 WebM 格式")
        val key=UUID.randomUUID().toString()
        db.update("INSERT INTO local_message(sender,recipient,body,request_id) VALUES (?,?,?,?)",id,peer,if(audio) "[语音]" else "[短视频]",key)
        val ref=db.queryForObject("SELECT LAST_INSERT_ID()",Long::class.java)!!
        db.update("INSERT INTO local_media(media_id,owner_id,target,peer,ref_id,photo) VALUES (?,?,?,?,?,?)",key,id,if(audio) "chatAudio" else "chatVideo",peer,ref,bytes)
        push.message(id,peer,ref)
        return mapOf("media" to key)
    }

    @GetMapping("/clip/{key}")
    fun download(@PathVariable key:String): org.springframework.http.ResponseEntity<ByteArray> {
        val id = JWTUtil.getSecurityUser()?.user?.userId ?: throw ResponseStatusException(HttpStatus.UNAUTHORIZED)
        val row=db.queryForList("""SELECT owner_id,target,photo FROM local_media
            WHERE media_id=? AND target IN ('chatAudio','chatVideo') AND (owner_id=? OR peer=?) AND photo IS NOT NULL
            AND NOT EXISTS(SELECT 1 FROM local_recalled WHERE message=ref_id)
            AND NOT EXISTS(SELECT 1 FROM local_hidden WHERE owner=? AND message=ref_id)
            AND (owner_id=? OR NOT EXISTS(SELECT 1 FROM local_chat_gate g WHERE g.owner=local_media.owner_id AND g.peer=? AND g.enabled=1
                AND EXISTS(SELECT 1 FROM local_feature WHERE feature='chatPaidSession' AND enabled=1)
                AND NOT EXISTS(SELECT 1 FROM local_chat_gate_unlock x WHERE x.owner=g.owner AND x.payer=g.peer)))""",
            key,id,id,id,id,id).singleOrNull() ?: throw ResponseStatusException(HttpStatus.NOT_FOUND)
        val type=if(row["target"]=="chatAudio") "audio/webm" else "video/webm"
        return org.springframework.http.ResponseEntity.ok().header("Content-Type",type)
            .header("Cache-Control","private, no-store").header("X-Content-Type-Options","nosniff").body(row["photo"] as ByteArray)
    }

    @GetMapping("/{key}",produces=["image/jpeg"])
    fun get(@PathVariable key: String): ByteArray {
        val id = JWTUtil.getSecurityUser()?.user?.userId ?: throw ResponseStatusException(HttpStatus.UNAUTHORIZED)
        return db.queryForList("""SELECT photo FROM local_media WHERE media_id=? AND photo IS NOT NULL AND target NOT IN ('chatAudio','chatVideo')
            AND (target NOT IN ('splash','banner','stream','popup','floating') OR EXISTS(SELECT 1 FROM local_feature f
                JOIN local_ad_plan p ON p.slot=f.feature AND p.pos=local_media.ref_id
                JOIN oc_user u ON u.user_id=?
                WHERE f.feature=local_media.target AND f.enabled=1 AND p.active=1 AND p.starts<=UNIX_TIMESTAMP()
                AND (p.slot<>'stream' OR EXISTS(SELECT 1 FROM local_feature WHERE feature='feed' AND enabled=1))
                AND (p.ends=0 OR p.ends>UNIX_TIMESTAMP())
                AND (p.vip_free=0 OR IFNULL(u.vip,0)<>1 OR IFNULL(u.vip_expire_time,0)<=UNIX_TIMESTAMP())))
            AND (target<>'post' OR EXISTS(SELECT 1 FROM oc_activity WHERE activity_id=ref_id AND is_hidden=0))
            AND (target<>'chat' OR ((owner_id=? OR peer=?) AND NOT EXISTS(SELECT 1 FROM local_recalled WHERE message=ref_id)))
            AND (target<>'chat' OR owner_id=? OR NOT EXISTS(
                SELECT 1 FROM local_chat_gate g
                WHERE g.owner=local_media.owner_id AND g.peer=? AND g.enabled=1
                  AND EXISTS(SELECT 1 FROM local_feature WHERE feature='chatPaidSession' AND enabled=1)
                  AND NOT EXISTS(SELECT 1 FROM local_chat_gate_unlock x WHERE x.owner=g.owner AND x.payer=?)))
            AND (target<>'chat' OR owner_id=? OR NOT EXISTS(SELECT 1 FROM local_chat_paid p WHERE p.message_id=local_media.ref_id)
                OR EXISTS(SELECT 1 FROM local_chat_unlock u WHERE u.message_id=local_media.ref_id AND u.user_id=?))""",
            ByteArray::class.java,key,id,id,id,id,id,id,id,id).firstOrNull()
            ?: throw ResponseStatusException(HttpStatus.NOT_FOUND)
    }
}
