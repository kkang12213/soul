package com.alico.chat.app.api

import com.alico.chat.app.common.JWTUtil
import org.springframework.context.annotation.Profile
import org.springframework.http.HttpStatus
import org.springframework.scheduling.annotation.EnableScheduling
import org.springframework.scheduling.annotation.Scheduled
import org.springframework.transaction.event.TransactionalEventListener
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.RestController
import org.springframework.web.server.ResponseStatusException
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter
import java.io.IOException
import java.util.concurrent.ConcurrentHashMap
import javax.servlet.http.HttpServletRequest

data class MessageCommitted(val sender: Int, val recipient: Int, val messageId: Long, val muted: Boolean)

@Profile("local")
@EnableScheduling
@RestController
class LocalEvents {
    private class Client(val token: String, val stream: SseEmitter)
    private val clients = ConcurrentHashMap<Int,Client>()
    fun online() = clients.keys.toList()

    @GetMapping("/local/events", produces=["text/event-stream"])
    fun subscribe(request: HttpServletRequest): SseEmitter {
        val id = JWTUtil.getSecurityUser()?.user?.userId ?: throw ResponseStatusException(HttpStatus.UNAUTHORIZED)
        val stream = SseEmitter(0L)
        val client = Client(JWTUtil.getToken(request),stream)
        stream.onCompletion { clients.remove(id,client) }
        stream.onTimeout { clients.remove(id,client) }
        stream.onError { clients.remove(id,client) }
        clients.put(id,client)?.stream?.complete()
        send(id,mapOf("type" to "ready"))
        return stream
    }

    fun send(id: Int, event: Map<String,Any>): Boolean {
        val client = clients[id] ?: return false
        if (!JWTUtil.isValidToken(id.toString(),client.token)) {
            clients.remove(id,client)
            client.stream.complete()
            return false
        }
        return try {
            client.stream.send(SseEmitter.event().data(event))
            true
        } catch (e: IOException) {
            clients.remove(id,client)
            false
        } catch (e: IllegalStateException) {
            clients.remove(id,client)
            false
        }
    }

    @Scheduled(fixedDelay=15000)
    fun heartbeat() {
        clients.keys.forEach { send(it,mapOf("type" to "ping")) }
    }

    @TransactionalEventListener
    fun message(event: MessageCommitted) {
        val type = if (event.muted) "refresh" else "message"
        send(event.recipient,mapOf("type" to type,"peer" to event.sender,"id" to event.messageId))
    }
}
