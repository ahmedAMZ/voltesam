package me.phh.sip

import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.AudioTrack
import me.phh.log.Rlog
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.abs
import kotlin.math.tanh

/**
 * Applies the in-call volume to the decoded PCM. Some HALs (Samsung A05s on a GSI) ignore the
 * voice call volume on their VoIP path, so the volume keys did nothing on VoLTE / Wi-Fi calls.
 * Bluetooth and hearing aids have their own volume and are left alone.
 *
 * On top of the volume keys there is a small fixed boost for calls that are a bit quiet
 * (system property persist.voltekeeper.call_boost_db, default 3 dB, 0 = off, max 6 dB).
 * It only applies to the earpiece, speaker and wired/USB headset paths, and a soft limiter
 * keeps loud peaks from clipping. With the boost at 0 the audio is exactly as before.
 */
class CallVolume(private val audio: AudioManager, private val track: AudioTrack) {
    private var gain = 1f
    private var chunks = 0
    private var lastIndex = -1
    private val boost = boostFromDb(readBoostDb())

    private fun refresh() {
        val device = track.routedDevice?.type ?: AudioDeviceInfo.TYPE_BUILTIN_EARPIECE
        if (device != AudioDeviceInfo.TYPE_BUILTIN_EARPIECE && device != AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
            && device != AudioDeviceInfo.TYPE_WIRED_HEADSET && device != AudioDeviceInfo.TYPE_WIRED_HEADPHONES
            && device != AudioDeviceInfo.TYPE_USB_HEADSET) {
            gain = 1f
            return
        }
        val stream = AudioManager.STREAM_VOICE_CALL
        val index = audio.getStreamVolume(stream)
        val max = audio.getStreamMaxVolume(stream).coerceAtLeast(1)
        // the system volume curve; a linear one if it cannot be read
        val db = runCatching { audio.getStreamVolumeDb(stream, index, device) }.getOrNull()
        gain = gainFor(db, index, max) * boost
        if (index != lastIndex) Rlog.d("PHH CallVolume", "call volume $index/$max, gain ${(gain * 100).toInt()}%")
        lastIndex = index
    }

    /** [pcm] is 16 bit mono and may be read-only (MediaCodec output), so a scaled copy is returned */
    fun apply(pcm: ByteBuffer, size: Int): ByteBuffer {
        // chunks are 20 ms: look at the volume about five times a second
        if (chunks++ % 10 == 0) runCatching { refresh() }
        return scale(pcm, size, gain)
    }

    companion object {
        const val BOOST_PROP = "persist.voltekeeper.call_boost_db"
        const val DEFAULT_BOOST_DB = 3f
        private const val MAX_BOOST_DB = 6f
        private const val KNEE = 26214f            // 0.8 of full scale, where the limiter starts
        private const val CEILING = 32767f

        fun gainFor(db: Float?, index: Int, max: Int): Float =
            if (db != null && !db.isNaN() && db <= 0f) {
                Math.pow(10.0, db.coerceAtLeast(-45f) / 20.0).toFloat()
            } else {
                (index.toFloat() / max).coerceIn(0.05f, 1f)
            }

        /** Linear factor for a boost in dB; 0 dB (or a bad value) gives 1.0 */
        fun boostFromDb(db: Float): Float =
            Math.pow(10.0, db.coerceIn(0f, MAX_BOOST_DB).toDouble() / 20.0).toFloat()

        private fun readBoostDb(): Float {
            val text = runCatching {
                val c = Class.forName("android.os.SystemProperties")
                val m = c.getMethod("get", String::class.java, String::class.java)
                m.invoke(null, BOOST_PROP, DEFAULT_BOOST_DB.toInt().toString()) as? String
            }.getOrNull()
            return text?.toFloatOrNull() ?: DEFAULT_BOOST_DB
        }

        /** Keeps |x| below CEILING: linear up to KNEE, then a smooth curve towards CEILING */
        fun softLimit(x: Float): Float {
            val a = abs(x)
            if (a <= KNEE) return x
            val room = CEILING - KNEE
            val y = KNEE + room * tanh((a - KNEE) / room)
            return if (x < 0f) -y else y
        }

        fun scale(pcm: ByteBuffer, size: Int, gain: Float): ByteBuffer {
            val src = pcm.duplicate().order(ByteOrder.nativeOrder())
            src.limit(src.position() + size)
            val out = ByteBuffer.allocateDirect(size).order(ByteOrder.nativeOrder())
            // the limiter is only needed when the gain can push peaks above full scale
            val limit = gain > 1f
            while (src.remaining() >= 2) {
                val s = src.short * gain
                val v = if (limit) softLimit(s) else s
                out.putShort(v.toInt().coerceIn(-32768, 32767).toShort())
            }
            out.flip()
            return out
        }
    }
}
