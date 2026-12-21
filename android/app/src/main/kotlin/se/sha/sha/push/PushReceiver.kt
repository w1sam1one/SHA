package se.sha.sha.push

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import java.security.MessageDigest

/**
 * The Messaging Broadcast Receiver of UnifiedPush AND_3 (F35, 0024): the
 * distributor (the ntfy app) sends the endpoint, the signal and the end of
 * a registration here. Exported, because the distributor is another app,
 * but on only while notifications are (PushStore.setComponents), and a
 * request without SHA's own token is ignored, as the standard says.
 *
 * A signal only shows the notice "Nytt meddelande". Nothing is fetched or
 * decrypted, the vault is never touched, and the content of the push
 * message is never read: the relay's signal is empty. The worst another app
 * on the phone that learned the token could do is show a false notice
 * (0024, question 38). Nothing is logged. OGRANSKAT (0024).
 */
class PushReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val store = PushStore(context)
        val mine = store.token ?: return
        val token = intent.getStringExtra(EXTRA_TOKEN) ?: return
        if (!sameToken(token, mine)) return
        when (intent.action) {
            ACTION_NEW_ENDPOINT -> {
                val endpoint = intent.getStringExtra(EXTRA_ENDPOINT) ?: return
                // AND_3: at most 1000 bytes. The relay checks the server.
                if (endpoint.toByteArray().size > MAX_ENDPOINT || !endpoint.startsWith("https://")) return
                store.endpoint = endpoint
                store.failed = null
                ack(context, store, mine, intent)
            }
            ACTION_MESSAGE -> {
                if (!PushNotice.inFront) PushNotice.show(context, store.language)
                ack(context, store, mine, intent)
            }
            ACTION_UNREGISTERED -> {
                store.clear()
                PushNotice.cancel(context)
                PushStore.setComponents(context, false)
            }
            ACTION_REGISTRATION_FAILED -> {
                // AND_3: ignored after an endpoint for the same token; else
                // the next registration needs a new token.
                if (store.endpoint != null) return
                store.failed = intent.getStringExtra(EXTRA_REASON)?.take(MAX_REASON) ?: "INTERNAL_ERROR"
                store.clear()
                PushStore.setComponents(context, false)
            }
        }
    }

    /** MESSAGE_ACK when the distributor gave an id (AND_3). */
    private fun ack(context: Context, store: PushStore, token: String, intent: Intent) {
        val id = intent.getStringExtra(EXTRA_ID) ?: return
        val distributor = store.distributor ?: return
        if (id.toByteArray().size > MAX_ID) return
        context.sendBroadcast(
            Intent(ACTION_MESSAGE_ACK)
                .setPackage(distributor)
                .putExtra(EXTRA_TOKEN, token)
                .putExtra(EXTRA_ID, id),
        )
    }

    private fun sameToken(a: String, b: String): Boolean =
        MessageDigest.isEqual(a.toByteArray(), b.toByteArray())

    companion object {
        const val ACTION_NEW_ENDPOINT = "org.unifiedpush.android.connector.NEW_ENDPOINT"
        const val ACTION_REGISTRATION_FAILED = "org.unifiedpush.android.connector.REGISTRATION_FAILED"
        const val ACTION_MESSAGE = "org.unifiedpush.android.connector.MESSAGE"
        const val ACTION_UNREGISTERED = "org.unifiedpush.android.connector.UNREGISTERED"
        const val ACTION_REGISTER = "org.unifiedpush.android.distributor.REGISTER"
        const val ACTION_UNREGISTER = "org.unifiedpush.android.distributor.UNREGISTER"
        const val ACTION_MESSAGE_ACK = "org.unifiedpush.android.distributor.MESSAGE_ACK"
        const val EXTRA_TOKEN = "token"
        const val EXTRA_ENDPOINT = "endpoint"
        const val EXTRA_ID = "id"
        const val EXTRA_PI = "pi"
        const val EXTRA_REASON = "reason"
        const val MAX_ENDPOINT = 1000
        const val MAX_ID = 100
        const val MAX_REASON = 32
    }
}
