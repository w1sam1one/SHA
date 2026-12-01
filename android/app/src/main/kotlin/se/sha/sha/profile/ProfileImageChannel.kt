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
 * The user's own picture (F24b, 0015 (A1) and (D1)) and a picture in a
 * chat (F26b, 0017), with Android's own API and no library.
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
 * `pickLarge` and `remakeLarge` do the same for a picture in a chat
 * ([Shape.LARGE]): the whole picture, not cut, made smaller only if its
 * long side is over 1 600, at the quality 80. If the file is over 960 000
 * bytes the quality is lowered step by step, and then the size.
 *
 * Errors give a fixed code only, never details of the file.
 */
class ProfileImageChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var waiting: MethodChannel.Result? = null
    private var waitingShape = Shape.PROFILE

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pick" -> pick(result, Shape.PROFILE)
            "pickLarge" -> pick(result, Shape.LARGE)
            "remake" -> remakeGiven(call, result, Shape.PROFILE)
            "remakeLarge" -> remakeGiven(call, result, Shape.LARGE)
            else -> result.notImplemented()
        }
    }

    private fun remakeGiven(call: MethodCall, result: MethodChannel.Result, shape: Shape) {
        // The bytes, or a map with the bytes and a lower limit for the
        // file's size ("maxBytes"): the tests use it to reach the step
        // that makes the picture smaller. It can never raise the limit.
        val arguments = call.arguments
        val bytes = arguments as? ByteArray ?: (arguments as? Map<*, *>)?.get("bytes") as? ByteArray
        val lower = (arguments as? Map<*, *>)?.get("maxBytes") as? Int
        if (bytes == null || (lower != null && lower < 1)) {
            result.error(UNREADABLE, null, null)
        } else {
            remakeLater(result, shape, minOf(lower ?: shape.maxBytes, shape.maxBytes)) { bytes }
        }
    }

    private fun pick(result: MethodChannel.Result, shape: Shape) {
        if (waiting != null) {
            result.error(BUSY, null, null)
            return
        }
        waiting = result
        waitingShape = shape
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
        val shape = waitingShape
        remakeLater(result, shape, shape.maxBytes) { read(uri) }
        return true
    }

    private fun remakeLater(
        result: MethodChannel.Result,
        shape: Shape,
        maxBytes: Int,
        bytes: () -> ByteArray,
    ) {
        worker.execute {
            val answer = try {
                remake(bytes(), shape, maxBytes)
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

    /** What a remade picture is like. */
    enum class Shape(
        /** The side of a square, or the longest side otherwise. */
        val side: Int,
        val maxBytes: Int,
        /** Cut to a square from the middle and scaled to [side]. */
        val square: Boolean,
        val qualities: List<Int>,
    ) {
        PROFILE(256, 11_000, true, listOf(90, 80, 70, 60, 50, 40, 30, 20, 10, 5, 1)),
        LARGE(1600, 960_000, false, listOf(80, 70, 60, 50, 40, 30)),
    }

    companion object {
        const val NAME = "se.sha.sha/profile_image"
        private const val MAX_PIXELS = 16_000_000L
        private const val MAX_SOURCE = 32 * 1024 * 1024

        /** A large picture is never made smaller than this on its long side. */
        private const val MIN_SIDE = 64
        private const val REQUEST = 0x5AA2
        private const val UNREADABLE = "unreadable"
        private const val BUSY = "busy"
        private const val NO_CHOOSER = "no_chooser"

        fun remake(
            source: ByteArray,
            shape: Shape = Shape.PROFILE,
            maxBytes: Int = shape.maxBytes,
        ): ByteArray {
            val decoded = ImageDecoder.decodeBitmap(
                ImageDecoder.createSource(ByteBuffer.wrap(source)),
            ) { decoder, info, _ ->
                // In ordinary memory, so that it can be drawn on a canvas.
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                decoder.setTargetColorSpace(ColorSpace.get(ColorSpace.Named.SRGB))
                // A file that is cut off is refused, not shown in part.
                decoder.setOnPartialImageListener { false }
                // A big photo is read smaller at once: at least twice the
                // side that is kept, so the scaling below stays sharp. For
                // a square that is the short side, which fills it.
                val edge = if (shape.square) {
                    minOf(info.size.width, info.size.height)
                } else {
                    maxOf(info.size.width, info.size.height)
                }
                var sample = 1
                while (edge / (sample * 2) >= shape.side * 2) sample *= 2
                // A very long picture is read smaller still, so that it
                // never takes more than about 64 MB.
                val pixels = info.size.width.toLong() * info.size.height.toLong()
                while (pixels / (sample.toLong() * sample) > MAX_PIXELS) sample *= 2
                decoder.setTargetSampleSize(sample)
            }
            try {
                if (decoded.width < 1 || decoded.height < 1) throw IllegalStateException()
                var limit = shape.side
                while (true) {
                    val drawn = draw(decoded, limit, shape.square)
                    val drawnSide = maxOf(drawn.width, drawn.height)
                    try {
                        for (quality in shape.qualities) {
                            val out = ByteArrayOutputStream()
                            if (!drawn.compress(Bitmap.CompressFormat.JPEG, quality, out)) {
                                throw IllegalStateException()
                            }
                            val bare = withoutExtras(out.toByteArray())
                            if (bare.size <= maxBytes) return bare
                        }
                    } finally {
                        drawn.recycle()
                    }
                    // Still too large at the lowest quality. A square keeps
                    // its size; any other picture is made smaller.
                    if (shape.square) throw IllegalStateException()
                    // From the side it had, which may be under the limit.
                    limit = minOf(limit, drawnSide) * 3 / 4
                    if (limit < MIN_SIDE) throw IllegalStateException()
                }
            } finally {
                decoded.recycle()
            }
        }

        /**
         * [decoded] drawn on white. A square: cut from the middle and
         * scaled to [limit] x [limit]. Otherwise: the whole picture, made
         * smaller if its long side is over [limit], and never larger.
         */
        private fun draw(decoded: Bitmap, limit: Int, square: Boolean): Bitmap {
            val from: Rect
            val width: Int
            val height: Int
            if (square) {
                val side = minOf(decoded.width, decoded.height)
                val left = (decoded.width - side) / 2
                val top = (decoded.height - side) / 2
                from = Rect(left, top, left + side, top + side)
                width = limit
                height = limit
            } else {
                from = Rect(0, 0, decoded.width, decoded.height)
                val long = maxOf(decoded.width, decoded.height)
                if (long <= limit) {
                    width = decoded.width
                    height = decoded.height
                } else {
                    width = maxOf(1, (decoded.width.toLong() * limit / long).toInt())
                    height = maxOf(1, (decoded.height.toLong() * limit / long).toInt())
                }
            }
            val drawn = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(drawn)
            // JPEG has no transparency: white under a picture that has.
            canvas.drawColor(Color.WHITE)
            canvas.drawBitmap(
                decoded,
                from,
                Rect(0, 0, width, height),
                Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG),
            )
            return drawn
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
                // (`CleanJpeg`) decides what is accepted.
                val kept = marker == 0xE0 || marker == 0xDB || marker == 0xDD ||
                    marker in 0xC0..0xCF
                if (kept) out.write(jpeg, i, 2 + length)
                i += 2 + length
            }
        }
    }
}
