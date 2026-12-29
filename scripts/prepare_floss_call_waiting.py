#!/usr/bin/env python3
"""Wire multipart SDP extraction into Floss SipHandler after applying patches."""
from pathlib import Path
import sys

if len(sys.argv) != 2:
    raise SystemExit("usage: prepare_floss_call_waiting.py <floss-source-root>")
source = Path(sys.argv[1]) / "app/src/main/java/me/phh/sip/SipHandler.kt"
text = source.read_text(encoding="utf-8")
marker = "val sdpBody = extractInviteSdp(contentType, request.body)"
if marker not in text:
    raise SystemExit("call-waiting SDP extraction marker not found; refusing unsafe source rewrite")
start = text.index(marker) + len(marker)
# The incoming-call SDP parser is the first subsequent direct body access in handleCall.
body_pos = text.find("request.body", start)
if body_pos < 0:
    raise SystemExit("could not find the incoming INVITE SDP body access")
# Avoid silently changing a later method if the source layout changes unexpectedly.
next_method = text.find("\n    fun ", start)
if next_method >= 0 and body_pos > next_method:
    raise SystemExit("request.body was not found inside handleCall; refusing unsafe rewrite")
text = text[:body_pos] + "sdpBody" + text[body_pos + len("request.body"):]
source.write_text(text, encoding="utf-8")
print("Prepared Floss incoming INVITE parser to consume extracted SDP")
