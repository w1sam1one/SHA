package se.sha.sha.nfc

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.nfc.NfcAdapter
import android.nfc.Tag
import android.nfc.cardemulation.CardEmulation
import android.nfc.tech.IsoDep
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import kotlin.random.Random

/**
 * NFC at the meeting (0026, F31). OGRANSKAT (0026).
 *
 * Only bytes go through here: no key and no cryptography. The frame and the
 * rule of a new code for each attempt are in `lib/features/qr/nfc_meeting.dart`
 * and `nfc_protocol.dart`.
 *
 * NFC is on only between "start" and the first of: a finished exchange,
 * "stop", 60 seconds ([TIMEOUT_MS]), or the app leaving the front
 * ([onPause] from MainActivity). While on:
 * - [NfcCardService] is enabled and preferred, so this phone answers as a
 *   card;
 * - reader mode is turned on and off at random times (0026 (A)), since a
 *   phone in reader mode cannot also be a card, and two phones that only
 *   read never find each other.
 * When off, the service is disabled again and reader mode is off.
 */
class NfcChannel(
    private val activity: Activity,
    private val channel: MethodChannel,
) : MethodChannel.MethodCallHandler {
    companion object {
        const val NAME = "se.sha.sha/nfc"

        /** 0026: off after 60 seconds without an exchange. */
        const val TIMEOUT_MS = 60_000L

        private const val READER_MIN_MS = 150L
        private const val READER_MAX_MS = 400L

        /** After a command as a card, stay a card this long. */
        private const val CARD_HOLD_MS = 3_000L

        private const val TRANSCEIVE_TIMEOUT_MS = 2_000

        private const val PREFER_AGAIN_MS = 300L

        private val ERROR = byteArrayOf(0x6F, 0x00)

        /** The meeting that has NFC on, read by [NfcCardService]. */
        @Volatile
        var active: NfcChannel? = null
            private set

        /** Called when the app starts: never on from an earlier run. */
        fun disableService(context: Context) = setService(context, false)

        private fun setService(context: Context, on: Boolean) {
            context.packageManager.setComponentEnabledSetting(
                ComponentName(context, NfcCardService::class.java),
                if (on) {
                    PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                } else {
                    PackageManager.COMPONENT_ENABLED_STATE_DISABLED
                },
                // Without it, Android ends the app's process.
                PackageManager.DONT_KILL_APP,
            )
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private val adapter: NfcAdapter? = NfcAdapter.getDefaultAdapter(activity)

    /** The reader's commands, read on the reader's own thread. */
    @Volatile
    private var commands: List<ByteArray> = emptyList()

    @Volatile
    private var reading = false

    private var readerOn = false
    private var cardUntil = 0L

    private val timeout = Runnable { stop("timeout") }
    private val toggle = object : Runnable {
        override fun run() {
            if (active !== this@NfcChannel) return
            val card = SystemClock.elapsedRealtime() < cardUntil
            when {
                reading -> Unit
                card -> reader(false)
                else -> reader(!readerOn)
            }
            main.postDelayed(this, Random.nextLong(READER_MIN_MS, READER_MAX_MS + 1))
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "state" -> result.success(state())
            "start" -> {
                if (state() != "on") {
                    result.error("OFF", "NFC is not on", null)
                    return
                }
                start(commandsOf(call))
                result.success(null)
            }
            "update" -> {
                if (active === this) commands = commandsOf(call)
                result.success(null)
            }
            "stop" -> {
                stop(null)
                result.success(null)
            }
            "settings" -> {
                openSettings()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun commandsOf(call: MethodCall): List<ByteArray> =
        (call.argument<List<Any?>>("commands") ?: emptyList()).filterIsInstance<ByteArray>()

    private fun state(): String {
        val nfc = adapter ?: return "unsupported"
        val hce = activity.packageManager
            .hasSystemFeature(PackageManager.FEATURE_NFC_HOST_CARD_EMULATION)
        return when {
            !hce -> "unsupported"
            !nfc.isEnabled -> "off"
            else -> "on"
        }
    }

    private fun start(list: List<ByteArray>) {
        stop(null)
        val nfc = adapter ?: return
        commands = list
        cardUntil = 0L
        active = this
        setService(activity, true)
        preferService()
        // Once more a little later: Android may not have registered the
        // service yet when it was just enabled (not verified on a phone).
        main.postDelayed(prefer, PREFER_AGAIN_MS)
        main.postDelayed(timeout, TIMEOUT_MS)
        main.postDelayed(toggle, Random.nextLong(READER_MIN_MS, READER_MAX_MS + 1))
    }

    private val prefer = Runnable { if (active === this) preferService() }

    private fun preferService() {
        val nfc = adapter ?: return
        try {
            CardEmulation.getInstance(nfc).setPreferredService(
                activity,
                ComponentName(activity, NfcCardService::class.java),
            )
        } catch (e: RuntimeException) {
            // Not yet registered, or another app's: the AID still reaches
            // this service unless another app has the same one.
        }
    }

    /** Off, and tells the app why if [reason] is given. */
    fun stop(reason: String?) {
        if (active !== this) return
        active = null
        commands = emptyList()
        main.removeCallbacks(timeout)
        main.removeCallbacks(toggle)
        main.removeCallbacks(prefer)
        reader(false)
        adapter?.let {
            try {
                CardEmulation.getInstance(it).unsetPreferredService(activity)
            } catch (e: RuntimeException) {
                // Nothing was preferred.
            }
        }
        setService(activity, false)
        if (reason != null) channel.invokeMethod("stopped", reason)
    }

    /** From MainActivity: the app left the front or the screen went off. */
    fun onPause() = stop("background")

    private fun reader(on: Boolean) {
        val nfc = adapter ?: return
        if (on == readerOn) return
        readerOn = on
        try {
            if (on) {
                nfc.enableReaderMode(
                    activity,
                    { tag -> read(tag) },
                    NfcAdapter.FLAG_READER_NFC_A or
                        NfcAdapter.FLAG_READER_SKIP_NDEF_CHECK or
                        NfcAdapter.FLAG_READER_NO_PLATFORM_SOUNDS,
                    Bundle(),
                )
            } else {
                nfc.disableReaderMode(activity)
            }
        } catch (e: RuntimeException) {
            // The activity is no longer in front: [onPause] stops it all.
            readerOn = false
        }
    }

    /** On the reader's own thread: sends the commands in order. */
    private fun read(tag: Tag) {
        if (active !== this) return
        val list = commands
        // Empty while a new code is made: nothing is sent.
        if (list.isEmpty()) return
        val iso = IsoDep.get(tag) ?: return
        reading = true
        val responses = ArrayList<ByteArray>()
        var sent = 0
        try {
            iso.connect()
            iso.timeout = TRANSCEIVE_TIMEOUT_MS
            for (command in list) {
                // Counted before it goes out: a command that may have
                // reached the card counts as sent.
                sent++
                // From EXCHANGE on, this phone's code has gone out: never
                // send it again, until the app gives new commands (0026,
                // a new code for each attempt).
                if (sent >= 2) commands = emptyList()
                val response = iso.transceive(command)
                responses.add(response)
                if (!endsOk(response)) break
            }
        } catch (e: IOException) {
            // The link was lost; the app decides from what was sent.
        } catch (e: RuntimeException) {
            // As above.
        } finally {
            try {
                iso.close()
            } catch (e: IOException) {
                // Already closed.
            }
        }
        main.post {
            reading = false
            if (active === this) {
                channel.invokeMethod("read", mapOf("sent" to sent, "responses" to responses))
            }
        }
    }

    private fun endsOk(r: ByteArray): Boolean =
        r.size >= 2 && r[r.size - 2] == 0x90.toByte() && r[r.size - 1] == 0x00.toByte()

    /** From [NfcCardService], on the main thread: the app answers. */
    fun onCommand(apdu: ByteArray, service: NfcCardService) {
        cardUntil = SystemClock.elapsedRealtime() + CARD_HOLD_MS
        channel.invokeMethod(
            "command",
            apdu,
            object : MethodChannel.Result {
                override fun success(result: Any?) {
                    val answer = result as? Map<*, *>
                    // The card's code has gone out: the reader must not send
                    // it either, until the app gives new commands (0026).
                    if (answer?.get("spent") == true) commands = emptyList()
                    service.sendResponseApdu(answer?.get("response") as? ByteArray ?: ERROR)
                    // The exchange went all the way: off at once (0026).
                    if (answer?.get("done") == true) stop(null)
                }

                override fun error(code: String, message: String?, details: Any?) =
                    service.sendResponseApdu(ERROR)

                override fun notImplemented() = service.sendResponseApdu(ERROR)
            },
        )
    }

    /** From [NfcCardService], on the main thread. */
    fun onCardLost() {
        if (active === this) channel.invokeMethod("cardLost", null)
    }

    private fun openSettings() {
        try {
            activity.startActivity(Intent(Settings.ACTION_NFC_SETTINGS))
        } catch (e: ActivityNotFoundException) {
            activity.startActivity(Intent(Settings.ACTION_WIRELESS_SETTINGS))
        }
    }
}
