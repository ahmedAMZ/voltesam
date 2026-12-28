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

f.write_text(code)
shutil.copy(pathlib.Path(__file__).parent / "floss/JitterBuffer.kt", src / "JitterBuffer.kt")
print("audio jitter: applied")
