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
               @RequestParam(defaultValue="0") peer: Int, @RequestParam(defaultValue="") text: String): Map<String,String> {
        val id = JWTUtil.getSecurityUser()?.user?.userId ?: throw ResponseStatusException(HttpStatus.UNAUTHORIZED)
        val key = UUID.randomUUID().toString()
        if (target !in listOf("avatar","post","chat") || text.length > 255 ||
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
        if (target=="chat" && ref!=null) {
            push.message(id,peer,ref)
        }
        return mapOf("media" to key)
    }

    @GetMapping("/{key}",produces=["image/jpeg"])
    fun get(@PathVariable key: String): ByteArray {
        val id = JWTUtil.getSecurityUser()?.user?.userId ?: throw ResponseStatusException(HttpStatus.UNAUTHORIZED)
        return db.queryForList("""SELECT photo FROM local_media WHERE media_id=? AND photo IS NOT NULL
            AND (target NOT IN ('splash','banner','stream','popup','floating') OR EXISTS(SELECT 1 FROM local_feature f
                JOIN local_ad_plan p ON p.slot=f.feature AND p.pos=local_media.ref_id
                JOIN oc_user u ON u.user_id=?
                WHERE f.feature=local_media.target AND f.enabled=1 AND p.active=1 AND p.starts<=UNIX_TIMESTAMP()
                AND (p.slot<>'stream' OR EXISTS(SELECT 1 FROM local_feature WHERE feature='feed' AND enabled=1))
                AND (p.ends=0 OR p.ends>UNIX_TIMESTAMP())
                AND (p.vip_free=0 OR IFNULL(u.vip,0)<>1 OR IFNULL(u.vip_expire_time,0)<=UNIX_TIMESTAMP())))
            AND (target<>'post' OR EXISTS(SELECT 1 FROM oc_activity WHERE activity_id=ref_id AND is_hidden=0))
            AND (target<>'chat' OR ((owner_id=? OR peer=?) AND NOT EXISTS(SELECT 1 FROM local_recalled WHERE message=ref_id)))""",ByteArray::class.java,key,id,id,id).firstOrNull()
            ?: throw ResponseStatusException(HttpStatus.NOT_FOUND)
    }
}
