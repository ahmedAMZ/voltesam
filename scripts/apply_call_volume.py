#!/usr/bin/env python3
"""Usage: apply_call_volume.py <Floss IMS source dir>   (run after apply_audio_jitter.py)

Makes the volume keys work on VoLTE / Wi-Fi calls (see scripts/floss/CallVolume.kt).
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
        sys.exit(f"call volume: expected 1 match, found {n}: {old}")
    code = code.replace(old, new)


PLAY = "audioTrack.play()\n"
edit(PLAY, PLAY + "                val callVolume = CallVolume(ctxt.getSystemService(AudioManager::class.java), audioTrack)\n")
edit("audioTrack.write(outBuf, outBufInfo.size, AudioTrack.WRITE_BLOCKING)",
     "val pcm = callVolume.apply(outBuf, outBufInfo.size)\n"
     "                        audioTrack.write(pcm, pcm.remaining(), AudioTrack.WRITE_BLOCKING)")

f.write_text(code)
shutil.copy(pathlib.Path(__file__).parent / "floss/CallVolume.kt", src / "CallVolume.kt")
print("call volume: applied")
