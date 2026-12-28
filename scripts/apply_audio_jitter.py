#!/usr/bin/env python3
"""Usage: apply_audio_jitter.py <Floss IMS source dir>   (run after all patches)

Adds the RTP jitter buffer, a larger AudioTrack buffer and audio thread priority.
Fails the build if an expected line is missing or appears more than once.
"""
import pathlib
import shutil
import sys

src = pathlib.Path(sys.argv[1]) / "app/src/main/java/me/phh/sip"
f = src / "SipHandler.kt"
code = f.read_text()


def edit(old, new):
    global code
    n = code.count(old)
    if n != 1:
        sys.exit(f"audio jitter: expected 1 match, found {n}: {old}")
    code = code.replace(old, new)


PRIO = "\n            android.os.Process.setThreadPriority(android.os.Process.THREAD_PRIORITY_URGENT_AUDIO)"
for name in ("rtp-encode", "rtp-decode"):
    old = f'thread(name = "{name}") {{'
    edit(old, old + PRIO)

# AudioTrack: room for 200 ms (at least twice the minimum), start after 60 ms
edit("minBufferSize, AudioTrack.MODE_STREAM)",
     "maxOf(minBufferSize * 2, sampleRate * 2 / 5), AudioTrack.MODE_STREAM)\n"
     "                audioTrack.setStartThresholdInFrames(sampleRate / 50 * 3)\n"
     "                val jitter = JitterBuffer(rtpSocket, call.amrTrack, sampleRate)")
edit("rtpSocket.receive(dgram)", "jitter.take(dgram)")

# Louder received voice: off by default, persist.voltekeeper.gain in millibels (600 = +6 dB).
# A device that refuses the effect keeps the normal volume.
edit("var audioTrack: AudioTrack? = null",
     "var audioTrack: AudioTrack? = null\n"
     "            var louder: android.media.audiofx.LoudnessEnhancer? = null")
edit("audioTrack.setStartThresholdInFrames(sampleRate / 50 * 3)\n",
     "audioTrack.setStartThresholdInFrames(sampleRate / 50 * 3)\n"
     "                runCatching {\n"
     "                    val gain = (Class.forName(\"android.os.SystemProperties\")\n"
     "                        .getMethod(\"getInt\", String::class.java, Int::class.javaPrimitiveType)\n"
     "                        .invoke(null, \"persist.voltekeeper.gain\", 0) as Int).coerceIn(0, 1200)\n"
     "                    if (gain > 0) louder = android.media.audiofx.LoudnessEnhancer(audioTrack.audioSessionId)\n"
     "                        .apply { setTargetGain(gain); enabled = true }\n"
     "                }.onFailure { Rlog.w(TAG, \"Loudness boost unavailable: $it\") }\n")
edit("audioTrack?.let { runCatching { it.stop() }; it.release() }",
     "louder?.release()\n"
     "                audioTrack?.let { runCatching { it.stop() }; it.release() }")

# Samsung's call flag is off by default (volume keys test); persist.voltekeeper.gcs=1 sends it again (reboot after changing)
edit('ctxt.getSystemService(AudioManager::class.java).setParameters("g_call_state=1")',
     'if (Class.forName("android.os.SystemProperties")\n'
     '                .getMethod("get", String::class.java, String::class.java)\n'
     '                .invoke(null, "persist.voltekeeper.gcs", "0") == "1")\n'
     '            ctxt.getSystemService(AudioManager::class.java).setParameters("g_call_state=1")')

f.write_text(code)
shutil.copy(pathlib.Path(__file__).parent / "floss/JitterBuffer.kt", src / "JitterBuffer.kt")
print("audio jitter: applied")
