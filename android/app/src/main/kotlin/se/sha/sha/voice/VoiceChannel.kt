package se.sha.sha.voice

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaDataSource
import android.media.MediaFormat
import android.media.MediaPlayer
import android.media.MediaRecorder
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/**
 * Voice messages (F27, 0018 (R1), (K1), (L1), (B1)): the microphone is
 * read with [AudioRecord] and made into AAC LC by Android's own encoder
 * ([MediaCodec]), all in memory. Nothing is written to the phone's
 * storage here.
 *
 * - `hasPermission` and `requestPermission`: the microphone permission,
 *   asked for only when the app says so, never at start.
 * - `start`: records until `stop`, `cancel`, [discard] or until the file
 *   would pass [MAX_BYTES] (the limit is in bytes, not in time). The app
 *   is told `progress` (the bytes so far) while it records and `full`
 *   when it stopped by itself.
 * - `stop`: the recording as ADTS, one channel, 16 kHz; null if none.
 * - `cancel`: throws the recording away.
 * - `play`: plays a voice message from memory ([MediaPlayer] with a
 *   [MediaDataSource]); nothing is written to the storage for it either.
 *   The app is told `played` when it has ended or was stopped from here,
 *   and `playFailed` if the phone could not play it. `stopPlaying` ends
 *   it. One is played at a time, and none while the app is not in front.
 * - `encode`: the same encoder for sound given as 16-bit samples, or a
 *   map with the samples ("pcm") and a lower limit ("maxBytes"). The
 *   tests use it; it can never raise the limit.
 *
 * Errors give a fixed code only.
 */
class VoiceChannel(
    private val activity: Activity,
    private val channel: MethodChannel,
) : MethodChannel.MethodCallHandler {
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var asking: MethodChannel.Result? = null
    private var recording: Recording? = null
    private var player: MediaPlayer? = null

    /** Whether the app is in front: set by the activity when it resumes. */
    var inFront = false

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasPermission" -> result.success(hasPermission())
            "requestPermission" -> requestPermission(result)
            "start" -> start(result)
            "stop" -> stop(result)
            "cancel" -> {
                drop(tell = false)
                result.success(null)
            }
            "encode" -> encode(call, result)
            "play" -> play(call, result)
            "stopPlaying" -> {
                stopPlaying()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun hasPermission(): Boolean =
        activity.checkSelfPermission(Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

    private fun requestPermission(result: MethodChannel.Result) {
        if (hasPermission()) {
            result.success(true)
            return
        }
        if (asking != null) {
            result.error(BUSY, null, null)
            return
        }
        asking = result
        activity.requestPermissions(arrayOf(Manifest.permission.RECORD_AUDIO), REQUEST)
    }

    /** True if the answer was this channel's. */
    fun onRequestPermissionsResult(requestCode: Int): Boolean {
        if (requestCode != REQUEST) return false
        val result = asking ?: return true
        asking = null
        result.success(hasPermission())
        return true
    }

    private fun start(result: MethodChannel.Result) {
        if (!hasPermission() || !inFront) {
            result.error(NO_PERMISSION, null, null)
            return
        }
        if (recording != null) {
            result.error(BUSY, null, null)
            return
        }
        val next = Recording()
        recording = next
        result.success(null)
        worker.execute { next.run() }
    }

    private fun stop(result: MethodChannel.Result) {
        val current = recording
        if (current == null) {
            result.success(null)
            return
        }
        recording = null
        current.stop = true
        // Answered when the worker has ended this recording.
        worker.execute {
            val bytes = current.bytes
            main.post { if (bytes == null) result.error(FAILED, null, null) else result.success(bytes) }
        }
    }

    /**
     * The app is no longer in front (0018 (B1)): what is being recorded
     * is thrown away, and nothing is recorded until it is in front again.
     */
    fun discard() {
        inFront = false
        drop(tell = true)
        stopPlaying()
    }

    private fun play(call: MethodCall, result: MethodChannel.Result) {
        val bytes = call.arguments as? ByteArray
        if (bytes == null || bytes.isEmpty() || bytes.size > MAX_BYTES || !inFront) {
            result.error(FAILED, null, null)
            return
        }
        stopPlaying()
        val next = MediaPlayer()
        try {
            next.setDataSource(BytesSource(bytes))
            next.setOnPreparedListener { if (player === next) next.start() }
            next.setOnCompletionListener { ended(next, "played") }
            next.setOnErrorListener { _, _, _ ->
                ended(next, "playFailed")
                true
            }
            player = next
            next.prepareAsync()
            result.success(null)
        } catch (e: Exception) {
            player = null
            next.release()
            result.error(FAILED, null, null)
        }
    }

    /** [which] has ended by itself; the app is told [signal]. */
    private fun ended(which: MediaPlayer, signal: String) {
        if (player !== which) return
        player = null
        which.release()
        channel.invokeMethod(signal, null)
    }

    private fun stopPlaying() {
        val current = player ?: return
        player = null
        try {
            current.stop()
        } catch (e: Exception) {
            // Not started yet.
        }
        current.release()
        channel.invokeMethod("played", null)
    }

    private fun drop(tell: Boolean) {
        val current = recording ?: return
        recording = null
        current.discarded = true
        current.stop = true
        if (tell) channel.invokeMethod("discarded", null)
    }

    private fun encode(call: MethodCall, result: MethodChannel.Result) {
        val arguments = call.arguments
        val pcm = arguments as? ByteArray ?: (arguments as? Map<*, *>)?.get("pcm") as? ByteArray
        val lower = (arguments as? Map<*, *>)?.get("maxBytes") as? Int
        if (pcm == null || (lower != null && lower < 1)) {
            result.error(FAILED, null, null)
            return
        }
        worker.execute {
            val made = try {
                val encoder = AdtsEncoder(minOf(lower ?: MAX_BYTES, MAX_BYTES))
                try {
                    var offset = 0
                    while (offset < pcm.size && !encoder.full) {
                        val length = minOf(CHUNK, pcm.size - offset)
                        encoder.feed(pcm.copyOfRange(offset, offset + length), length)
                        offset += length
                    }
                    encoder.finish()
                } finally {
                    encoder.release()
                }
            } catch (e: Exception) {
                null
            }
            main.post { if (made == null) result.error(FAILED, null, null) else result.success(made) }
        }
    }

    /** One recording, run on the worker. */
    private inner class Recording {
        @Volatile var stop = false
        @Volatile var discarded = false

        /** The file, once [run] has ended; null if it failed or was discarded. */
        @Volatile var bytes: ByteArray? = null

        @SuppressLint("MissingPermission") // checked in start()
        fun run() {
            var record: AudioRecord? = null
            var encoder: AdtsEncoder? = null
            try {
                val least = AudioRecord.getMinBufferSize(
                    RATE,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                )
                if (least <= 0) throw IllegalStateException()
                record = AudioRecord(
                    MediaRecorder.AudioSource.MIC,
                    RATE,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    maxOf(least, 4 * CHUNK),
                )
                if (record.state != AudioRecord.STATE_INITIALIZED) throw IllegalStateException()
                encoder = AdtsEncoder(MAX_BYTES)
                record.startRecording()
                val buffer = ByteArray(CHUNK)
                var told = 0L
                var idle = 0
                while (!stop && !encoder.full) {
                    val read = record.read(buffer, 0, buffer.size)
                    if (read < 0) throw IllegalStateException()
                    // A microphone that gives nothing for long has failed.
                    idle = if (read == 0) idle + 1 else 0
                    if (idle > MAX_EMPTY_READS) throw IllegalStateException()
                    encoder.feed(buffer, read)
                    val now = System.nanoTime()
                    if (now - told >= PROGRESS_NANOS) {
                        told = now
                        val size = encoder.size
                        main.post { if (recording === this) channel.invokeMethod("progress", size) }
                    }
                }
                record.stop()
                if (!discarded) {
                    val full = encoder.full
                    bytes = encoder.finish()
                    if (full) main.post { if (recording === this) channel.invokeMethod("full", null) }
                }
            } catch (e: Exception) {
                bytes = null
                main.post {
                    if (recording === this) {
                        recording = null
                        channel.invokeMethod("failed", null)
                    }
                }
            } finally {
                try {
                    record?.release()
                } catch (e: Exception) {
                    // Already released.
                }
                encoder?.release()
            }
        }
    }

    companion object {
        const val NAME = "se.sha.sha/voice"
        private const val REQUEST = 0x5AF1

        /** The largest file: 20 pieces of 48 000 bytes (0017, 0018 (L1)). */
        const val MAX_BYTES = 960_000
        const val RATE = 16_000
        private const val CHUNK = 2048
        private const val PROGRESS_NANOS = 250_000_000L
        private const val MAX_EMPTY_READS = 1000

        private const val BUSY = "busy"
        private const val NO_PERMISSION = "no-permission"
        private const val FAILED = "failed"
    }
}

/** A voice message in memory, as [MediaPlayer] reads it. */
private class BytesSource(private val bytes: ByteArray) : MediaDataSource() {
    override fun readAt(position: Long, buffer: ByteArray, offset: Int, size: Int): Int {
        if (position < 0 || position >= bytes.size) return -1
        val n = minOf(size, bytes.size - position.toInt())
        System.arraycopy(bytes, position.toInt(), buffer, offset, n)
        return n
    }

    override fun getSize(): Long = bytes.size.toLong()

    override fun close() {}
}

/**
 * 16-bit samples, one channel at 16 kHz, in; AAC LC at 32 kbit/s out, each
 * frame behind an ADTS header of 7 bytes. A frame that would take the file
 * past [maxBytes] is not written, and [full] is then true.
 */
internal class AdtsEncoder(private val maxBytes: Int) {
    private val codec = MediaCodec.createEncoderByType(MIME)
    private val out = ByteArrayOutputStream()
    private val info = MediaCodec.BufferInfo()
    private var samples = 0L
    private var released = false

    @Volatile var full = false
        private set

    val size: Int get() = out.size()

    init {
        val format = MediaFormat.createAudioFormat(MIME, VoiceChannel.RATE, 1)
        format.setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
        format.setInteger(MediaFormat.KEY_BIT_RATE, BIT_RATE)
        format.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16_384)
        try {
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
        } catch (e: Exception) {
            codec.release()
            throw e
        }
    }

    fun feed(pcm: ByteArray, length: Int) {
        var offset = 0
        var idle = 0
        while (offset < length && !full) {
            val index = codec.dequeueInputBuffer(WAIT_MICROS)
            if (index >= 0) {
                val buffer = codec.getInputBuffer(index) ?: throw IllegalStateException()
                buffer.clear()
                val n = minOf(buffer.remaining(), length - offset)
                buffer.put(pcm, offset, n)
                codec.queueInputBuffer(index, 0, n, samples * 1_000_000L / VoiceChannel.RATE, 0)
                samples += n / 2
                offset += n
                idle = 0
            } else if (++idle > MAX_IDLE) {
                throw IllegalStateException()
            }
            drain(toEnd = false)
        }
    }

    /** Ends the sound and gives the file. */
    fun finish(): ByteArray {
        if (!full) {
            var idle = 0
            while (true) {
                val index = codec.dequeueInputBuffer(WAIT_MICROS)
                if (index >= 0) {
                    codec.queueInputBuffer(
                        index,
                        0,
                        0,
                        samples * 1_000_000L / VoiceChannel.RATE,
                        MediaCodec.BUFFER_FLAG_END_OF_STREAM,
                    )
                    break
                }
                if (++idle > MAX_IDLE) throw IllegalStateException()
                drain(toEnd = false)
            }
            drain(toEnd = true)
        }
        return out.toByteArray()
    }

    fun release() {
        if (released) return
        released = true
        try {
            codec.stop()
        } catch (e: Exception) {
            // Not started, or already stopped.
        }
        codec.release()
    }

    private fun drain(toEnd: Boolean) {
        var idle = 0
        while (!full) {
            val index = codec.dequeueOutputBuffer(info, if (toEnd) WAIT_MICROS else 0)
            if (index == MediaCodec.INFO_TRY_AGAIN_LATER) {
                if (!toEnd) return
                if (++idle > MAX_IDLE) throw IllegalStateException()
                continue
            }
            if (index < 0) continue // the format or the buffers changed
            idle = 0
            val config = info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0
            if (!config && info.size > 0) {
                if (out.size() + HEADER + info.size > maxBytes) {
                    full = true
                } else {
                    val buffer = codec.getOutputBuffer(index) ?: throw IllegalStateException()
                    val frame = ByteArray(info.size)
                    buffer.position(info.offset)
                    buffer.get(frame)
                    out.write(header(frame.size + HEADER))
                    out.write(frame)
                }
            }
            val ended = info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
            codec.releaseOutputBuffer(index, false)
            if (ended) return
        }
    }

    companion object {
        private const val MIME = "audio/mp4a-latm"
        private const val BIT_RATE = 32_000
        private const val HEADER = 7
        private const val WAIT_MICROS = 10_000L

        /** 5 seconds without the encoder taking or giving anything. */
        private const val MAX_IDLE = 500

        /**
         * The ADTS header of a frame that is [length] bytes with the
         * header: MPEG-4, no checksum, AAC LC, 16 kHz (index 8), one
         * channel, one block.
         */
        fun header(length: Int): ByteArray = byteArrayOf(
            0xFF.toByte(),
            0xF1.toByte(),
            0x60.toByte(),
            (0x40 or (length shr 11)).toByte(),
            ((length shr 3) and 0xFF).toByte(),
            (((length and 7) shl 5) or 0x1F).toByte(),
            0xFC.toByte(),
        )
    }
}
