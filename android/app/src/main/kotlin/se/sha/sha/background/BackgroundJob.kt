package se.sha.sha.background

import android.app.job.JobParameters
import android.app.job.JobService
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * One check in the background (F37, 0030 (M1) and (K1)), started by
 * Android's job scheduler and by nothing else: the service is not exported.
 *
 * It starts a Flutter engine of its own, with no window and no plugins, and
 * runs `backgroundCheckMain` (lib/main.dart). The Dart side gets the saved
 * state, asks the server with the app's own network code, and hands back
 * the state and what it found. Then the notice is shown, if any, and the
 * engine goes. The vault is never touched: its channel is not even set up
 * in this engine.
 *
 * No check runs while SHA is in front: then the app fetches by itself.
 * OGRANSKAT (0030).
 */
class BackgroundJob : JobService() {
    private var engine: FlutterEngine? = null
    private var running: JobParameters? = null
    private val handler = Handler(Looper.getMainLooper())
    private val giveUp = Runnable { end() }

    override fun onStartJob(params: JobParameters): Boolean {
        val store = BackgroundStore(this)
        val state = store.state
        if (!store.on || state == null || NewMessageNotice.inFront) return false
        running = params
        return try {
            start(store, state)
            true
        } catch (e: Throwable) {
            // Also when the engine's library cannot be loaded: no check.
            close()
            false
        }
    }

    private fun start(store: BackgroundStore, state: String) {
        val startedAt = store.generation
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)
        // No plugins: the check uses only dart:io.
        val engine = FlutterEngine(applicationContext, null, false)
        this.engine = engine
        MethodChannel(engine.dartExecutor.binaryMessenger, NAME).setMethodCallHandler { call, result ->
            when (call.method) {
                "load" -> result.success(state)
                "finish" -> {
                    result.success(null)
                    val outcome = call.argument<String>("outcome")
                    val after = call.argument<String>("state")
                    // Not inside the engine's own call: it is destroyed here.
                    handler.post { finished(store, startedAt, outcome, after) }
                }
                else -> result.notImplemented()
            }
        }
        engine.dartExecutor.executeDartEntrypoint(
            DartExecutor.DartEntrypoint(loader.findAppBundlePath(), ENTRYPOINT),
        )
        handler.postDelayed(giveUp, LIMIT_MS)
    }

    private fun finished(store: BackgroundStore, startedAt: Int, outcome: String?, state: String?) {
        if (running == null) return
        if (store.on) {
            // Read before the notice: the app may have been opened, and the
            // message read, while this check ran.
            val untouched = store.generation == startedAt
            if (state != null) store.saveFromCheck(state, startedAt)
            if (untouched && !NewMessageNotice.inFront) {
                when (outcome) {
                    "somethingNew" -> NewMessageNotice.show(this, store.language)
                    "ranOut" -> NewMessageNotice.showRanOut(this, store.language)
                }
            }
        }
        end()
    }

    /** The check is over, or took too long: Android is told, and the engine goes. */
    private fun end() {
        val params = running
        close()
        if (params != null) jobFinished(params, false)
    }

    private fun close() {
        running = null
        handler.removeCallbacks(giveUp)
        engine?.destroy()
        engine = null
    }

    // Android stops the job (no network any more, or out of time): nothing
    // is shown, and the next period tries again.
    override fun onStopJob(params: JobParameters): Boolean {
        close()
        return false
    }

    override fun onDestroy() {
        close()
        super.onDestroy()
    }

    companion object {
        const val JOB_ID = 0x5AF37
        private const val NAME = "se.sha.sha/background_job"
        private const val ENTRYPOINT = "backgroundCheckMain"

        /** Under the ten minutes Android gives a job; the Dart side stops asking after seven. */
        private const val LIMIT_MS = 9 * 60_000L
    }
}
