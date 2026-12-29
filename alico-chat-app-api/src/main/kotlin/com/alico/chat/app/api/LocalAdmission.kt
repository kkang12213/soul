package com.alico.chat.app.api

import com.alico.chat.app.common.JWTUtil
import com.fasterxml.jackson.databind.ObjectMapper
import org.springframework.context.annotation.Profile
import org.springframework.http.HttpStatus
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.transaction.annotation.Transactional
import org.springframework.web.bind.annotation.PostMapping
import org.springframework.web.bind.annotation.RequestParam
import org.springframework.web.bind.annotation.RestController
import org.springframework.web.server.ResponseStatusException
import org.springframework.web.servlet.HandlerInterceptor
import org.springframework.web.servlet.HandlerMapping
import org.springframework.web.servlet.config.annotation.InterceptorRegistry
import org.springframework.web.servlet.config.annotation.WebMvcConfigurer
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeParseException
import javax.servlet.http.HttpServletRequest
import javax.servlet.http.HttpServletResponse

/** 仅用于本地客户端的自报生日筛选，不作为实名核验结论。 */
@Profile("local")
@RestController
class LocalAdmission(private val db: JdbcTemplate, private val json: ObjectMapper) : HandlerInterceptor, WebMvcConfigurer {
    override fun addInterceptors(registry: InterceptorRegistry) {
        registry.addInterceptor(this).addPathPatterns(
            "/local/**", "/v1/activityComment", "/v1/activityLike", "/v1/people/like",
            "/v2/blog", "/v2/pubBlog/talk"
        ).excludePathPatterns("/local/sms/**", "/local/admission")
    }

    private fun enabled() = db.queryForList(
        "SELECT enabled FROM local_feature WHERE feature='adult'", Int::class.java
    ).singleOrNull() == 1

    private fun birthday(id: Int) = db.queryForList(
        "SELECT birthday FROM oc_user_info WHERE user_id=?", String::class.java, id
    ).singleOrNull()

    private fun dateError(raw: String): String? {
        val date = try {
            LocalDate.parse(raw)
        } catch (e: DateTimeParseException) {
            return "请填写有效生日"
        }
        val today = LocalDate.now(ZoneId.of("Asia/Shanghai"))
        if (date.year < 1900 || date > today) return "生日无效"
        if (date > today.minusYears(18)) return "未满18岁，暂不能进入"
        return null
    }

    override fun preHandle(request: HttpServletRequest, response: HttpServletResponse, handler: Any): Boolean {
        val id = JWTUtil.getSecurityUser()?.user?.userId ?: return true
        if (!enabled()) return true
        val path = request.getAttribute(HandlerMapping.BEST_MATCHING_PATTERN_ATTRIBUTE)
        if (path == "/local/hub/act" && request.getParameterValues("kind")?.singleOrNull() in
            setOf("举报", "客服", "注销申请", "block", "unheart", "unfavorite", "unmute", "unpin")) return true
        if (path == "/local/calls/signal" && request.getParameter("op") == "end") return true
        if (path == "/local/notify/bind" && request.getParameter("enabled") == "false") return true
        val current = birthday(id)
        val reason = if (current.isNullOrBlank()) "请先填写生日" else dateError(current)
        if (reason == null) return true
        val missing = current.isNullOrBlank()
        response.status = if (missing) 428 else 403
        response.contentType = "application/json;charset=UTF-8"
        json.writeValue(response.outputStream, mapOf(
            "status" to response.status, "message" to reason,
            "code" to if (missing) "BIRTHDAY_REQUIRED" else "AGE_RESTRICTED"
        ))
        return false
    }

    fun validateEdit(value: String?) {
        if (value != null && enabled()) dateError(value)?.let { throw ResponseStatusException(HttpStatus.BAD_REQUEST, it) }
    }

    @PostMapping("/local/admission")
    @Transactional
    fun declare(@RequestParam birthday: String): Map<String,Boolean> {
        val id = JWTUtil.getSecurityUser()?.user?.userId ?: throw ResponseStatusException(HttpStatus.UNAUTHORIZED)
        if (!enabled()) throw ResponseStatusException(HttpStatus.BAD_REQUEST, "准入设置已变化，请刷新")
        dateError(birthday)?.let { throw ResponseStatusException(HttpStatus.BAD_REQUEST, it) }
        db.queryForMap("SELECT user_id FROM oc_user WHERE user_id=? FOR UPDATE", id)
        if (!this.birthday(id).isNullOrBlank()) throw ResponseStatusException(HttpStatus.CONFLICT, "已有生日，请刷新")
        db.update("""INSERT INTO oc_user_info(user_id,birthday) VALUES (?,?)
            ON DUPLICATE KEY UPDATE birthday=?""", id, birthday, birthday)
        return mapOf("saved" to true)
    }
}
