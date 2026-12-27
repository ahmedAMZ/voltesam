#!/usr/bin/env python3
"""Pre-build safety checks (run in CI). Exits non-zero on any problem.

1. Every XML file is well-formed.
2. Privileged permissions declared by the app == the privapp-permissions whitelist.
   (A priv-app that declares a privileged permission that is not whitelisted can
   bootloop devices that enforce the whitelist.)
3. The app has no launcher activity (so it stays hidden from the app drawer).
"""
import glob
import sys
import xml.etree.ElementTree as ET

A = "{http://schemas.android.com/apk/res/android}"
errors = []

for f in glob.glob("**/*.xml", recursive=True):
    if "/build/" in f or f.startswith("build/"):
        continue
    try:
        ET.parse(f)
    except ET.ParseError as e:
        errors.append(f"{f}: not well-formed: {e}")

# Permissions that are normal/dangerous (not privileged): they do not need the whitelist.
NOT_PRIVILEGED = {
    "android.permission.READ_PHONE_STATE",
    "android.permission.ACCESS_NETWORK_STATE",
    "android.permission.CHANGE_NETWORK_STATE",
    "android.permission.INTERNET",
    "android.permission.WAKE_LOCK",
    "android.permission.RECEIVE_BOOT_COMPLETED",
}

man = ET.parse("app/src/main/AndroidManifest.xml").getroot()
declared = {e.get(A + "name") for e in man.iter("uses-permission")}
priv = declared - NOT_PRIVILEGED

wl_root = ET.parse(
    "module/system/etc/permissions/privapp-permissions-com.ahmad.voltekeeper.xml"
).getroot()
whitelist = set()
for pp in wl_root.iter("privapp-permissions"):
    if pp.get("package") != "com.ahmad.voltekeeper":
        errors.append("whitelist has the wrong package name")
    whitelist |= {p.get("name") for p in pp.iter("permission")}

missing = priv - whitelist
if missing:
    errors.append("declared privileged permissions missing from the whitelist: %s" % sorted(missing))
extra = whitelist - priv
if extra:
    print("note: whitelisted but not declared (harmless): %s" % sorted(extra))

for cat in man.iter("category"):
    if cat.get(A + "name") == "android.intent.category.LAUNCHER":
        errors.append("a LAUNCHER activity exists: the app would show in the app drawer")

if errors:
    print("CHECK FAILED")
    for e in errors:
        print(" -", e)
    sys.exit(1)
print("checks ok: xml well-formed, whitelist matches the manifest, no launcher entry")
