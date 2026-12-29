#!/usr/bin/env python3
"""Usage: check_floss.py <dir containing system/>

Boot-safety check for a Floss IMS tree: every permission FlossIms.apk declares must be either
a known normal/dangerous one or listed in the privapp whitelist that ships with it.
Exit 0 = safe, 1 = unsafe, 2 = could not check (aapt2 missing).
"""
import glob
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET

root = sys.argv[1]
apk = os.path.join(root, "system/priv-app/FlossIms/FlossIms.apk")

NORMAL = {
    "ACCESS_BACKGROUND_LOCATION", "ACCESS_COARSE_LOCATION", "ACCESS_FINE_LOCATION",
    "ACCESS_NETWORK_STATE", "ACCESS_WIFI_STATE", "CHANGE_NETWORK_STATE", "CHANGE_WIFI_STATE",
    "FOREGROUND_SERVICE", "FOREGROUND_SERVICE_PHONE_CALL", "FOREGROUND_SERVICE_MICROPHONE",
    "FOREGROUND_SERVICE_SPECIAL_USE", "INTERNET", "MODIFY_AUDIO_SETTINGS", "POST_NOTIFICATIONS",
    "READ_PHONE_STATE", "RECEIVE_BOOT_COMPLETED", "RECORD_AUDIO", "VIBRATE", "WAKE_LOCK",
    "BIND_IMS_SERVICE", "USE_SIP", "REQUEST_IGNORE_BATTERY_OPTIMIZATIONS",
}

cands = glob.glob(os.path.expandvars("$ANDROID_HOME/build-tools/*/aapt2")) + \
        glob.glob(os.path.expandvars("$ANDROID_SDK_ROOT/build-tools/*/aapt2"))
if not cands:
    print("aapt2 not found: cannot verify")
    sys.exit(2)
aapt2 = sorted(cands)[-1]
out = subprocess.run([aapt2, "dump", "permissions", apk], capture_output=True, text=True).stdout
declared = set(re.findall(r"uses-permission(?:-sdk-23)?: name='([^']+)'", out))
if not declared:
    print("aapt2 returned no permissions: cannot verify")
    sys.exit(2)

tree = subprocess.run([aapt2, "dump", "xmltree", "--file", "AndroidManifest.xml", apk],
                      capture_output=True, text=True).stdout
if "sharedUserId" in tree:
    print("UNSAFE: sharedUserId ties the APK to the ROM's platform key (boot loop)")
    sys.exit(1)

wl = set()
for f in glob.glob(os.path.join(root, "system/etc/permissions/privapp-permissions-*.xml")):
    for p in ET.parse(f).getroot().iter("permission"):
        wl.add(p.get("name"))

unknown = sorted(
    d for d in declared
    if d.startswith("android.permission.") and d.split(".")[-1] not in NORMAL and d not in wl
)
if unknown:
    print("UNSAFE: declared but neither normal nor whitelisted:", unknown)
    sys.exit(1)
print("floss ok: %d declared permissions, all covered" % len(declared))
