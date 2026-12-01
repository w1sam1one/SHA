package se.sha.sha.profile

import android.app.Activity
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorSpace
import android.graphics.ImageDecoder
import android.graphics.Paint
import android.graphics.Rect
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.ext.SdkExtensions
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import java.util.concurrent.Executors

/**
 * The user's own picture (F24b, 0015 (A1) and (D1)), with Android's own
 * API and no library.
 *
 * `pick` opens Android's picture chooser: the photo picker where the phone
 * has it, otherwise the document chooser (Android 9 and 10). Neither needs
 * a permission, and the app gets only the picture the user chooses. The
 * entry for the picker that Google Play services can add is not in the
 * manifest (0015, "Manifestet").
 *
 * `remake` makes a new picture from the bytes of one: decoded, turned the
 * way the file says, cut to a square from the middle, scaled to 256 x 256
 * and written as a JPEG, with the quality lowered step by step until it is
 * at most 11 000 bytes. Only the new file leaves this class: nothing of
 * the original's metadata (place, camera, time) is copied, because the new
 * file is written from the pixels alone, and what Android's encoder adds
 * of its own (such as a colour profile) is left out. The original is never
 * saved.
 *
 * Errors give a fixed code only, never details of the file.
 */
class ProfileImageChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var waiting: MethodChannel.Result? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pick" -> pick(result)
            "remake" -> {
                val bytes = call.arguments as? ByteArray
                if (bytes == null) {
                    result.error(UNREADABLE, null, null)
                } else {
                    remakeLater(result) { bytes }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun pick(result: MethodChannel.Result) {
        if (waiting != null) {
            result.error(BUSY, null, null)
            return
        }
        waiting = result
        for (intent in choosers()) {
            try {
                @Suppress("DEPRECATION") // the activity is a plain FlutterActivity
                activity.startActivityForResult(intent, REQUEST)
                return
            } catch (e: RuntimeException) {
                // No such chooser, or not allowed: the next one.
            }
        }
        waiting = null
        result.error(NO_CHOOSER, null, null)
    }

    private fun choosers(): List<Intent> {
        val document = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("image/*")
        if (!hasPhotoPicker()) return listOf(document)
        // MediaStore.ACTION_PICK_IMAGES, as text so that the build does not
        // depend on the constant.
        val picker = Intent("android.provider.action.PICK_IMAGES").setType("image/*")
        return listOf(picker, document)
    }

    private fun hasPhotoPicker(): Boolean =
        Build.VERSION.SDK_INT >= 33 ||
            (Build.VERSION.SDK_INT >= 30 &&
                SdkExtensions.getExtensionVersion(Build.VERSION_CODES.R) >= 2)

    /** True if the result was this channel's. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST) return false
        val result = waiting ?: return true
        waiting = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null) // the user chose nothing
            return true
        }
        remakeLater(result) { read(uri) }
        return true
    }

    private fun remakeLater(result: MethodChannel.Result, bytes: () -> ByteArray) {
        worker.execute {
            val answer = try {
                remake(bytes())
            } catch (e: Throwable) {
                // Also OutOfMemoryError: a picture is never worth a crash.
                null
            }
            main.post {
                if (answer == null) result.error(UNREADABLE, null, null) else result.success(answer)
            }
        }
    }

    /** The chosen file, read once and never kept. At most [MAX_SOURCE] bytes. */
    private fun read(uri: Uri): ByteArray {
        val stream = activity.contentResolver.openInputStream(uri) ?: throw IllegalStateException()
        stream.use { input ->
            val out = ByteArrayOutputStream()
            val buffer = ByteArray(64 * 1024)
            while (true) {
                val n = input.read(buffer)
                if (n < 0) break
                if (out.size() + n > MAX_SOURCE) throw IllegalStateException()
                out.write(buffer, 0, n)
            }
            return out.toByteArray()
        }
    }

    companion object {
        const val NAME = "se.sha.sha/profile_image"
        const val SIDE = 256
        const val MAX_BYTES = 11_000
        private val QUALITIES = listOf(90, 80, 70, 60, 50, 40, 30, 20, 10, 5, 1)
        private const val MAX_PIXELS = 16_000_000L
        private const val MAX_SOURCE = 32 * 1024 * 1024
        private const val REQUEST = 0x5AA2
        private const val UNREADABLE = "unreadable"
        private const val BUSY = "busy"
        private const val NO_CHOOSER = "no_chooser"

        fun remake(source: ByteArray): ByteArray {
            val decoded = ImageDecoder.decodeBitmap(
                ImageDecoder.createSource(ByteBuffer.wrap(source)),
            ) { decoder, info, _ ->
                // In ordinary memory, so that it can be drawn on a canvas.
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                decoder.setTargetColorSpace(ColorSpace.get(ColorSpace.Named.SRGB))
                // A file that is cut off is refused, not shown in part.
                decoder.setOnPartialImageListener { false }
                // A big photo is read smaller at once: at least twice the
                // side that is kept, so the scaling below stays sharp.
                val small = minOf(info.size.width, info.size.height)
                var sample = 1
                while (small / (sample * 2) >= SIDE * 2) sample *= 2
                // A very long picture is read smaller still, so that it
                // never takes more than about 64 MB.
                val pixels = info.size.width.toLong() * info.size.height.toLong()
                while (pixels / (sample.toLong() * sample) > MAX_PIXELS) sample *= 2
                decoder.setTargetSampleSize(sample)
            }
            val side = minOf(decoded.width, decoded.height)
            if (side < 1) throw IllegalStateException()
            val left = (decoded.width - side) / 2
            val top = (decoded.height - side) / 2
            val square = Bitmap.createBitmap(SIDE, SIDE, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(square)
            // JPEG has no transparency: white under a picture that has.
            canvas.drawColor(Color.WHITE)
            canvas.drawBitmap(
                decoded,
                Rect(left, top, left + side, top + side),
                Rect(0, 0, SIDE, SIDE),
                Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG),
            )
            decoded.recycle()
            try {
                for (quality in QUALITIES) {
                    val out = ByteArrayOutputStream()
                    if (!square.compress(Bitmap.CompressFormat.JPEG, quality, out)) {
                        throw IllegalStateException()
                    }
                    val bare = withoutExtras(out.toByteArray())
                    if (bare.size <= MAX_BYTES) return bare
                }
                throw IllegalStateException()
            } finally {
                square.recycle()
            }
        }

        /**
         * [jpeg] with only the picture: the blocks before the picture data
         * that are not a JFIF header, a table or the frame are left out.
         * Android's encoder may add a colour profile (APP2), and other
         * phones may add more. Nothing is changed in the picture data.
         * A file with anything between the blocks is refused, not mended.
         */
        fun withoutExtras(jpeg: ByteArray): ByteArray {
            fun at(i: Int): Int {
                if (i >= jpeg.size) throw IllegalStateException()
                return jpeg[i].toInt() and 0xFF
            }
            if (at(0) != 0xFF || at(1) != 0xD8) throw IllegalStateException()
            val out = ByteArrayOutputStream(jpeg.size)
            out.write(jpeg, 0, 2)
            var i = 2
            while (true) {
                if (at(i) != 0xFF) throw IllegalStateException()
                val marker = at(i + 1)
                if (marker == 0xDA) {
                    // The picture data and the end, as they are.
                    out.write(jpeg, i, jpeg.size - i)
                    return out.toByteArray()
                }
                val length = (at(i + 2) shl 8) or at(i + 3)
                if (length < 2 || i + 2 + length > jpeg.size) throw IllegalStateException()
                // The header, the tables and the frame. The app's own check
                // (`ProfileImage.check`) decides what is accepted.
                val kept = marker == 0xE0 || marker == 0xDB || marker == 0xDD ||
                    marker in 0xC0..0xCF
                if (kept) out.write(jpeg, i, 2 + length)
                i += 2 + length
            }
        }
    }
}
