package com.example.alico_chat

import android.app.Activity
import android.app.KeyguardManager
import android.content.Intent
import android.os.Bundle
import android.os.SystemClock

// Keep ntfy's task flags away from a running call. Only the authenticated
// current-call response can authorize this one-shot request.
class AnswerActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val uri = intent.data
        val ticket = uri?.lastPathSegment
        if (savedInstanceState == null && intent.action == Intent.ACTION_VIEW &&
            uri?.scheme == "alico-local" && uri.host == "answer" &&
            ticket != null && ticket.matches(Regex("[a-f0-9-]{36}"))) {
            pending = ticket
            expires = SystemClock.elapsedRealtime() + 45000
            startActivity(Intent(this, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP))
        }
        finish()
    }

    companion object {
        private var pending: String? = null
        private var expires = 0L

        fun hasPending() = pending != null && SystemClock.elapsedRealtime() < expires

        fun take(activity: Activity): String? {
            if (!hasPending()) return null
            val guard = activity.getSystemService(KEYGUARD_SERVICE) as KeyguardManager
            if (guard.isKeyguardLocked) return null
            val value = pending
            pending = null
            return value?.takeIf { SystemClock.elapsedRealtime() < expires }
        }
    }
}
