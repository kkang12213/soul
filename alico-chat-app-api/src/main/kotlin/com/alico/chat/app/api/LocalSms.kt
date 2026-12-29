package com.alico.chat.app.api

import com.alico.chat.app.common.JWTUtil
import com.alico.chat.app.sql.bean.User
import com.alico.chat.app.sql.mapper.UserMapper
import com.aliyun.teaopenapi.Client
import com.aliyun.teaopenapi.models.*
import com.aliyun.teautil.models.RuntimeOptions
import org.springframework.context.annotation.Profile
import org.springframework.core.env.Environment
import org.springframework.data.redis.core.StringRedisTemplate
import org.springframework.data.redis.core.script.DefaultRedisScript
import org.springframework.http.HttpStatus
import org.springframework.jdbc.core.JdbcTemplate
import org.springframework.transaction.support.TransactionTemplate
import org.springframework.web.bind.annotation.*
import org.springframework.web.server.ResponseStatusException
import java.security.SecureRandom
import java.time.Duration
import java.util.UUID
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec
import javax.servlet.http.HttpServletRequest

@Profile("local")
@RestController
@RequestMapping("/local/sms")
class LocalSms(private val hub:LocalHub, private val env:Environment, private val redis:StringRedisTemplate,
               private val db:JdbcTemplate, private val users:UserMapper, private val tx:TransactionTemplate) {
    private val random=SecureRandom()
    private fun fail(msg:String,status:HttpStatus=HttpStatus.BAD_REQUEST):Nothing=throw ResponseStatusException(status,msg)
    private fun config(key:String)=env.getProperty("SMS_"+key)?.trim()?.takeIf{it.isNotEmpty()}
        ?: fail("短信服务尚未配置",HttpStatus.SERVICE_UNAVAILABLE)
    private fun digest(value:String):String {
        val key=config("PHONE_KEY")
        if(key.length<32) fail("短信服务配置不完整",HttpStatus.SERVICE_UNAVAILABLE)
        return Mac.getInstance("HmacSHA256").run {
            init(SecretKeySpec(key.toByteArray(),"HmacSHA256"))
            doFinal(value.toByteArray()).joinToString(""){"%02x".format(it)}
        }
    }
    private fun phoneKey(phone:String):String {
        if(!Regex("1[3-9][0-9]{9}").matches(phone)) fail("请填写大陆手机号")
        return digest(phone)
    }
    private fun limit(key:String,max:Int,seconds:Int) {
        val script=DefaultRedisScript<Long>("local n=redis.call('incr',KEYS[1]); if n==1 then redis.call('expire',KEYS[1],ARGV[1]) end; return n",Long::class.javaObjectType)
        if((redis.execute(script,listOf("sms:limit:$key"),seconds.toString())?:error("redis"))>max)
            fail("请求过于频繁，请稍后重试",HttpStatus.TOO_MANY_REQUESTS)
    }
    @PostMapping("/send")
    fun send(@RequestParam phone:String,request:HttpServletRequest):Map<String,Int> {
        hub.requireEnabled("sms")
        val key=phoneKey(phone)
        if(env.getProperty("SMS_ENABLED")!="true") fail("短信发送未开启",HttpStatus.SERVICE_UNAVAILABLE)
        val sign=config("SIGN_NAME")
        val template=config("TEMPLATE_CODE")
        val client=Client(Config().setAccessKeyId(config("ACCESS_KEY_ID")).setAccessKeySecret(config("ACCESS_KEY_SECRET"))
            .setEndpoint("dysmsapi.aliyuncs.com").setRegionId("cn-hangzhou"))
        limit("ip:"+digest(request.remoteAddr),20,3600)
        limit("minute:$key",1,60)
        limit("day:$key",10,86400)
        limit("global",100,86400)
        val code=random.nextInt(1000000).toString().padStart(6,'0')
        val params=Params().setAction("SendSms").setVersion("2017-05-25").setProtocol("HTTPS")
            .setMethod("POST").setAuthType("AK").setStyle("RPC").setPathname("/").setReqBodyType("formData").setBodyType("json")
        val req=OpenApiRequest().setBody(mapOf("PhoneNumbers" to phone,"SignName" to sign,
            "TemplateCode" to template,"TemplateParam" to "{\"code\":\"$code\"}"))
        val accepted=try {
            val response=client.callApi(params,req,RuntimeOptions().setAutoretry(false).setConnectTimeout(4000).setReadTimeout(6000))
            (response["body"] as? Map<*,*>)?.get("Code")=="OK"
        } catch(e:Exception){false}
        db.update("INSERT INTO local_sms_log(masked,state) VALUES (?,?)",phone.take(3)+"****"+phone.takeLast(4),if(accepted)"accepted" else "unconfirmed")
        if(!accepted) fail("短信服务未确认发送，请稍后重试",HttpStatus.BAD_GATEWAY)
        redis.opsForValue().set("sms:otp:$key",digest("$key:$code"),Duration.ofMinutes(5))
        return mapOf("cooldown" to 60)
    }

    @PostMapping("/login")
    fun login(@RequestParam phone:String,@RequestParam code:String):Map<String,Any> {
        hub.requireEnabled("sms")
        val key=phoneKey(phone)
        if(!code.matches(Regex("[0-9]{6}"))) fail("请输入6位验证码")
        limit("attempt:$key",5,300)
        val check=DefaultRedisScript<Long>("if redis.call('get',KEYS[1])==ARGV[1] then return redis.call('del',KEYS[1]) end return 0",Long::class.javaObjectType)
        if(redis.execute(check,listOf("sms:otp:$key"),digest("$key:$code"))!=1L) fail("验证码错误或已过期")
        val uid=tx.execute {
            db.update("INSERT INTO local_sms_account(phone_key) VALUES (?) ON DUPLICATE KEY UPDATE phone_key=phone_key",key)
            val found=db.queryForMap("SELECT uid FROM local_sms_account WHERE phone_key=? FOR UPDATE",key)["uid"] as Int?
            found ?: run {
                val u=User(deviceId="sms:"+UUID.randomUUID(),nickname="新朋友"+random.nextInt(10000))
                users.insert(u)
                db.update("UPDATE local_sms_account SET uid=? WHERE phone_key=?",u.userId,key)
                u.userId
            }
        } ?: error("registration")
        val user=users.selectById(uid) ?: fail("账号不可用")
        return mapOf("userId" to uid,"nickname" to user.nickname,"token" to JWTUtil.generateUserIdToken(JWTUtil.CLAIM_TYPE_USER,uid.toString()))
    }
}
