package se.sha.sha.push

import android.app.Service
import android.content.Intent
import android.os.Binder
import android.os.IBinder

/**
 * The "Service to raise to the foreground" that UnifiedPush AND_3 requires
 * (F35, 0024): the distributor may bind to it for 5 seconds while it sends
 * a signal, so that the receiver may run although SHA is in the background.
 * It does nothing else. On only while notifications are.
 */
class PushRaiseService : Service() {
    private val binder = Binder()

    override fun onBind(intent: Intent?): IBinder = binder
}
