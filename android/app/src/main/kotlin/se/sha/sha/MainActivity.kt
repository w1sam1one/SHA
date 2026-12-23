package se.sha.sha

import android.content.Intent
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import se.sha.sha.app.AppSignatureChannel
import se.sha.sha.background.BackgroundChannel
import se.sha.sha.background.NewMessageNotice
import se.sha.sha.keystore.KeystoreChannel
import se.sha.sha.lock.AppLockChannel
import se.sha.sha.nfc.NfcChannel
import se.sha.sha.profile.ProfileImageChannel
import se.sha.sha.voice.VoiceChannel

class MainActivity : FlutterActivity() {
    private var appLock: AppLockChannel? = null
    private var profileImage: ProfileImageChannel? = null
    private var voice: VoiceChannel? = null
    private var nfc: NfcChannel? = null
    private var background: BackgroundChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Keep messages and identity out of screenshots, screen recordings
        // and the recent-apps thumbnail.
        window.setFlags(
            WindowManager.LayoutParams.FLAG_SECURE,
            WindowManager.LayoutParams.FLAG_SECURE,
        )
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, KeystoreChannel.NAME)
            .setMethodCallHandler(KeystoreChannel(applicationContext))
        // The app lock (F4) needs the activity: the prompt is shown over it.
        val lock = AppLockChannel(this)
        appLock = lock
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AppLockChannel.NAME)
            .setMethodCallHandler(lock)
        // The app's own signing certificate for "Teknisk information" (F14).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, AppSignatureChannel.NAME)
            .setMethodCallHandler(AppSignatureChannel(applicationContext))
        // The user's own picture (F24b) needs the activity for the chooser.
        val image = ProfileImageChannel(this)
        profileImage = image
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, ProfileImageChannel.NAME)
            .setMethodCallHandler(image)
        // Voice messages (F27) need the activity for the permission.
        val voiceChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, VoiceChannel.NAME)
        val recorder = VoiceChannel(this, voiceChannel)
        voice = recorder
        voiceChannel.setMethodCallHandler(recorder)
        // NFC at the meeting (0026) needs the activity for reader mode. It
        // is never on from an earlier run.
        NfcChannel.disableService(applicationContext)
        val nfcChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NfcChannel.NAME)
        val meeting = NfcChannel(this, nfcChannel)
        nfc = meeting
        nfcChannel.setMethodCallHandler(meeting)
        // The check in the background (F37, 0030) needs the activity for
        // the permission to show notifications.
        val check = BackgroundChannel(this)
        background = check
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BackgroundChannel.NAME)
            .setMethodCallHandler(check)
    }

    override fun onResume() {
        super.onResume()
        voice?.inFront = true
        // SHA is open: it fetches by itself, and the notice "Nytt
        // meddelande" has done its part (0030).
        NewMessageNotice.inFront = true
        NewMessageNotice.cancel(applicationContext)
    }

    // A recording is thrown away when the app is no longer in front
    // (0018 (B1)).
    // NFC is turned off too (0026): only on while the page is in front.
    override fun onPause() {
        voice?.discard()
        nfc?.onPause()
        super.onPause()
    }

    // SHA is no longer seen: the check in the background may run and show
    // its notice again (0030). Not in onPause, which microphone_test locks.
    override fun onStop() {
        NewMessageNotice.inFront = false
        super.onStop()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (voice?.onRequestPermissionsResult(requestCode) == true) return
        if (background?.onRequestPermissionsResult(requestCode) == true) return
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    // The PIN screen on Android 9-10 and the picture chooser answer
    // through this.
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (appLock?.onActivityResult(requestCode, resultCode) == true) return
        if (profileImage?.onActivityResult(requestCode, resultCode, data) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }
}
