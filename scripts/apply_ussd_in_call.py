#!/usr/bin/env python3
"""Usage: apply_ussd_in_call.py <Floss IMS source dir>   (run after floss-ussd.patch)

A USSD code dialled during an IMS call must never fall back to CS: that moves the
phone to 3G and drops the call. It is tried over IMS only, and simply fails if the
network does not take it. With no call up, CS is used as before (IMS first only
with persist.voltekeeper.ussi=1).
"""
import pathlib
import sys

root = pathlib.Path(sys.argv[1]) / "app/src/main/java/me/phh"


def edit(name, old, new):
    f = root / name
    code = f.read_text()
    if code.count(old) != 1:
        sys.exit(f"ussd in call: expected 1 match in {name}, found {code.count(old)}: {old}")
    f.write_text(code.replace(old, new))


edit("sip/SipHandler.kt",
     "    /** Returns the SIP call id; onStarted(false) means",
     "    fun hasVoiceCall() = activeCallId != null\n\n"
     "    /** Returns the SIP call id; onStarted(false) means")
edit("sip/SipHandler.kt",
     "if (!imsReady || controlSocketOrNull() == null) { fail(); return@worker }\n            val address",
     "if (!imsReady || controlSocketOrNull() == null) { fail(); return@worker }\n"
     '            val overIms = Class.forName("android.os.SystemProperties")\n'
     '                .getMethod("get", String::class.java, String::class.java)\n'
     '                .invoke(null, "persist.voltekeeper.ussi", "0") == "1"\n'
     "            if (!overIms && !hasVoiceCall()) { fail(); return@worker }\n"
     "            val address")
edit("ims/PhhMmTelFeature.kt",
     'ImsReasonInfo.CODE_LOCAL_CALL_CS_RETRY_REQUIRED, 0, "USSD over IMS failed"',
     "if (sipHandler.hasVoiceCall()) ImsReasonInfo.CODE_UNSPECIFIED\n"
     "                            else ImsReasonInfo.CODE_LOCAL_CALL_CS_RETRY_REQUIRED,\n"
     '                            0, "USSD over IMS failed"')
print("ussd in call: applied")
