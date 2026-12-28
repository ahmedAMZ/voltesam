package me.phh.sip

import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.AudioTrack
import me.phh.log.Rlog
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Applies the in-call volume to the decoded PCM. Some HALs (Samsung A05s on a GSI) ignore the
 * voice call volume on their VoIP path, so the volume keys did nothing on VoLTE / Wi-Fi calls.
 * Bluetooth and hearing aids have their own volume and are left alone.
 */
class CallVolume(private val audio: AudioManager, private val track: AudioTrack) {
    private var gain = 1f
    private var chunks = 0
    private var lastIndex = -1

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
        gain = gainFor(db, index, max)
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
        fun gainFor(db: Float?, index: Int, max: Int): Float =
            if (db != null && !db.isNaN() && db <= 0f) {
                Math.pow(10.0, db.coerceAtLeast(-45f) / 20.0).toFloat()
            } else {
                (index.toFloat() / max).coerceIn(0.05f, 1f)
            }

        fun scale(pcm: ByteBuffer, size: Int, gain: Float): ByteBuffer {
            val src = pcm.duplicate().order(ByteOrder.nativeOrder())
            src.limit(src.position() + size)
            val out = ByteBuffer.allocateDirect(size).order(ByteOrder.nativeOrder())
            while (src.remaining() >= 2) out.putShort((src.short * gain).toInt().coerceIn(-32768, 32767).toShort())
            out.flip()
            return out
        }
    }
}
