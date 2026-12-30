#!/usr/bin/env bash
# Builds Floss IMS v67 from source with patches/floss-rfc3966-tel-uri.patch,
# patches/floss-associated-uri.patch, and patches/floss-vowifi-iwlan.patch applied and prints
# (stdout, last line) a directory holding the module's `system/` tree with the patched FlossIms.apk.
# Any failure -> exit 1 (the caller stops the build).
set -euo pipefail
ROOT="$PWD"
BASE_COMMIT="ee1e82fc2fa54ee3118b93aa91ce3c2a83e5b195"   # clangsdorff/ims "Bump versionCode to 67"
W="$(mktemp -d)"
log() { echo "[floss-build] $*" >&2; }

SDKM=$(ls "$ANDROID_HOME"/cmdline-tools/*/bin/sdkmanager | sort | tail -n 1)
log "installing SDK pieces (platform 33, NDK, cmake)"
yes | "$SDKM" --licenses >/dev/null 2>&1 || true
"$SDKM" "platforms;android-33" "build-tools;35.0.0" "cmake;3.22.1" >&2
PJAR="$ANDROID_HOME/platforms/android-33/android.jar"
cp "$PJAR" "$PJAR.orig"
NDKV="30.0.16248370"
if ! "$SDKM" "ndk;$NDKV" >&2; then
  NDKV=$("$SDKM" --list 2>/dev/null | grep -oE 'ndk;[0-9]+\.[0-9]+\.[0-9]+' | sed 's/ndk;//' | sort -V | tail -n 1)
  [ -n "$NDKV" ] || { log "no NDK available"; exit 1; }
  log "pinned NDK not available, using $NDKV"
  "$SDKM" "ndk;$NDKV" >&2
  FIX_NDK="$NDKV"
fi

log "cloning clangsdorff/ims @ ${BASE_COMMIT:0:7}"
git clone --quiet https://github.com/clangsdorff/ims.git "$W/ims" >&2
cd "$W/ims"
git checkout --quiet "$BASE_COMMIT" >&2
git submodule update --init --recursive --quiet >&2
[ -f app/jni/rnnoise/src/denoise.c ] || { log "rnnoise submodule missing"; exit 1; }

[ -z "${FIX_NDK:-}" ] || sed -i "s/ndkVersion \".*\"/ndkVersion \"$FIX_NDK\"/" app/build.gradle

for p in \
  "$ROOT/patches/floss-rfc3966-tel-uri.patch" \
  "$ROOT/patches/floss-associated-uri.patch" \
  "$ROOT/patches/floss-vowifi-iwlan.patch" \
  "$ROOT/patches/floss-dtmf.patch"
do
  log "applying $(basename "$p")"
  git apply --check "$p" >&2
  git apply "$p" >&2
done
# HD voice (AMR-WB) is optional: delete this patch file to build without it
AMRWB="$ROOT/patches/floss-amr-wb.patch"
if [ -f "$AMRWB" ]; then
  log "applying $(basename "$AMRWB")"
  git apply --check "$AMRWB" >&2
  git apply "$AMRWB" >&2
  # receive every AMR narrowband mode, not only 12.2k (builds on the AMR-WB patch)
  log "applying floss-amr-nb-modes.patch"
  git apply "$ROOT/patches/floss-amr-nb-modes.patch" >&2
  # no SIM keys, phone numbers, SIP headers or per-packet lines in the log
  log "applying floss-log-privacy.patch"
  git apply "$ROOT/patches/floss-log-privacy.patch" >&2
  EXPECTED_VERSION="1.0-vk9"
else
  EXPECTED_VERSION="1.0-vk7"
fi
# Wi-Fi mark on calls over IWLAN (builds on the AMR-WB patch)
if [ -f "$AMRWB" ]; then
  log "applying floss-wifi-icon.patch"
  git apply "$ROOT/patches/floss-wifi-icon.patch" >&2
  EXPECTED_VERSION="1.0-vk10"
  # Experimental Hold/Resume: delete the patch file to build without it
  if [ -f "$ROOT/patches/floss-hold.patch" ]; then
    log "applying floss-hold.patch"
    git apply "$ROOT/patches/floss-hold.patch" >&2
    EXPECTED_VERSION="1.0-vk11"
    # Experimental call waiting (needs Hold): delete the patch file to build without it
    if [ -f "$ROOT/patches/floss-call-waiting.patch" ]; then
      log "applying floss-call-waiting.patch"
      git apply "$ROOT/patches/floss-call-waiting.patch" >&2
      EXPECTED_VERSION="1.0-vk12"
      # Experimental network conference (needs call waiting): delete the patch file to build without it
      if [ -f "$ROOT/patches/floss-conference.patch" ]; then
        log "applying floss-conference.patch"
        git apply --check "$ROOT/patches/floss-conference.patch" >&2
        git apply "$ROOT/patches/floss-conference.patch" >&2
        EXPECTED_VERSION="1.0-vk13"
      fi
      # Message when the person you call is on another call
      if [ -f "$ROOT/patches/floss-waiting-notice.patch" ]; then
        log "applying floss-waiting-notice.patch"
        git apply "$ROOT/patches/floss-waiting-notice.patch" >&2
      fi
    fi
  fi
fi

# Call waiting keeps the first call: park it on hold (re-INVITE sendonly), resume it when the second ends.
# Applied last, on top of the call-waiting and conference patches.
if [ -f "$ROOT/patches/floss-call-waiting.patch" ] && [ -f "$ROOT/patches/floss-call-waiting-hold.patch" ]; then
  log "applying floss-call-waiting-hold.patch"
  git apply "$ROOT/patches/floss-call-waiting-hold.patch" >&2
fi

# UT (supplementary services) over XCAP: advertises CAPABILITY_TYPE_UT, caches PhhUt, auto-derives
# the 3GPP XCAP host (or persist.voltekeeper.xcap_root), supports TS 24.615 communication-waiting
# GET/PUT, and reports CODE_LOCAL_CALL_CS_RETRY_REQUIRED (146) so AOSP ImsPhone falls back to CS
# when XCAP is unavailable or for CSFB-capable unimplemented services.
if [ -f "$ROOT/patches/floss-ut-xcap.patch" ]; then
  log "applying floss-ut-xcap.patch"
  git apply "$ROOT/patches/floss-ut-xcap.patch" >&2
fi

# Call waiting fixes: safer incoming INVITE handling, prevent currentCall overwrite race,
# preserve hold state on re-INVITE, avoid bogus resume on reject/terminate, drop all calls on reconnect.
if [ -f "$ROOT/patches/floss-call-waiting.patch" ] \
  && [ -f "$ROOT/patches/floss-call-waiting-hold.patch" ] \
  && [ -f "$ROOT/patches/floss-ut-xcap.patch" ] \
  && [ -f "$ROOT/patches/floss-call-waiting-fix.patch" ]; then
  log "applying floss-call-waiting-fix.patch"
  git apply --check "$ROOT/patches/floss-call-waiting-fix.patch" >&2
  git apply "$ROOT/patches/floss-call-waiting-fix.patch" >&2
  # Extract application/sdp from multipart/mixed INVITEs before the SDP parser sees the body.
  python3 "$ROOT/scripts/prepare_floss_call_waiting.py" "$PWD" >&2
  EXPECTED_VERSION="1.0-vk15"
fi

# XCAP like the stock firmware: plain HTTP, 3gpp-gba User-Agent and GBA_ME authentication (builds on ut-xcap)
if [ -f "$ROOT/patches/floss-ut-xcap.patch" ] && [ -f "$ROOT/patches/floss-ut-gba.patch" ]; then
  log "applying floss-ut-gba.patch"
  git apply "$ROOT/patches/floss-ut-gba.patch" >&2
fi

# Smoother call audio: jitter buffer, bigger AudioTrack buffer, audio thread priority
if [ -f "$AMRWB" ]; then
  log "applying audio jitter buffer"
  python3 "$ROOT/scripts/apply_audio_jitter.py" "$PWD" >&2
  # volume keys on VoLTE / Wi-Fi calls
  log "applying call volume"
  python3 "$ROOT/scripts/apply_call_volume.py" "$PWD" >&2
fi

# Emergency calls must stay on CS: Floss has no IMS emergency support (no urn:service:sos, no
# emergency registration), and without this feature the platform never sends them over IMS.
log "applying floss-no-ims-emergency.patch"
git apply "$ROOT/patches/floss-no-ims-emergency.patch" >&2
if grep -q "FEATURE_EMERGENCY_MMTEL" app/src/main/java/me/phh/ims/PhhImsService.kt; then
  log "IMS emergency feature is still declared"; exit 1
fi

# SRVCC: hand an IMS call over to CS when LTE gets weak. Delete the patch file to build without it.
if [ -f "$ROOT/patches/floss-srvcc.patch" ]; then
  log "applying floss-srvcc.patch"
  git apply "$ROOT/patches/floss-srvcc.patch" >&2
fi

# Session timer refresh, reg event handling, earlier re-REGISTER for short grants (builds on the srvcc patch)
if [ -f "$ROOT/patches/floss-srvcc.patch" ] && [ -f "$ROOT/patches/floss-refresh.patch" ]; then
  log "applying floss-refresh.patch"
  git apply "$ROOT/patches/floss-refresh.patch" >&2
fi

echo "sdk.dir=$ANDROID_HOME" > local.properties
chmod +x gradlew
# Floss is written against a hidden-API android.jar (app/libs) that must win over the public SDK jar.
# (Replacing the SDK jar wholesale is NOT an option: aapt2 needs the resources inside the SDK jar.)
# Attempts, in order:
#  1. init script that puts app/libs/android.jar first on every JavaCompile bootstrap classpath
#  2. the shadowing classes removed from the SDK jar (what the Floss README does), fresh Gradle home
# No shared system uid: with it, a ROM with another platform key boot loops on this APK.
log "applying floss-privileged-app.patch"
git apply "$ROOT/patches/floss-privileged-app.patch" >&2

# USSD codes over IMS (TS 24.390), used only with persist.voltekeeper.ussi=1. Applied last:
# it sits on top of the conference patch. Delete the file to build without it.
if [ -f "$ROOT/patches/floss-ussd.patch" ]; then
  log "applying floss-ussd.patch"
  git apply "$ROOT/patches/floss-ussd.patch" >&2
  python3 "$ROOT/scripts/apply_ussd_in_call.py" "$PWD" >&2
fi

cat > "$W/bootcp.gradle" <<EOF
allprojects {
  tasks.withType(JavaCompile).configureEach {
    doFirst {
      options.bootstrapClasspath = files("$PWD/app/libs/android.jar") + (options.bootstrapClasspath ?: files())
      println "bootstrapClasspath: " + options.bootstrapClasspath.files
    }
  }
}
EOF
built=0
for attempt in bootcp-first strip-classes; do
  cp "$PJAR.orig" "$PJAR"
  GRADLE_EXTRA=()
  case "$attempt" in
    bootcp-first)  GRADLE_EXTRA=(-I "$W/bootcp.gradle") ;;
    strip-classes) zip -q -d "$PJAR" 'android/telephony/ims/feature/MmTelFeature*' 'android/telephony/ims/feature/ImsFeature*' >&2 || true
                   export GRADLE_USER_HOME="$W/gh-$attempt" ;;
  esac
  log "building (attempt: $attempt)"
  if ./gradlew --no-daemon --stacktrace --rerun-tasks --no-build-cache "${GRADLE_EXTRA[@]}" assembleRelease >&2; then built=1; break; fi
  log "attempt $attempt failed"
done
cp "$PJAR.orig" "$PJAR"
[ "$built" = 1 ] || { log "all build attempts failed"; exit 1; }
UNSIGNED=$(ls app/build/outputs/apk/release/*.apk | head -n 1)
[ -f "$UNSIGNED" ] || { log "no release apk produced"; exit 1; }

BT="$ANDROID_HOME/build-tools/35.0.0"
log "zipalign + sign with the AOSP test platform key (same key as the stock Floss build)"
"$BT/zipalign" -p -f 4 "$UNSIGNED" "$W/aligned.apk" >&2
"$BT/apksigner" sign --key keys/platform.pk8 --cert keys/platform.x509.pem \
  --out "$W/FlossIms.apk" "$W/aligned.apk" >&2
"$BT/apksigner" verify "$W/FlossIms.apk" >&2

log "sanity checks on the result"
if "$BT/aapt2" dump xmltree --file AndroidManifest.xml "$W/FlossIms.apk" | grep -q sharedUserId; then
  log "FlossIms still declares sharedUserId: would boot loop other ROMs"; exit 1
fi
"$BT/aapt2" dump badging "$W/FlossIms.apk" | grep -q "package: name='com.langsdorff.flossims'" \
  || { log "unexpected package name"; exit 1; }
"$BT/aapt2" dump badging "$W/FlossIms.apk" | grep -q "versionName='$EXPECTED_VERSION'" \
  || { log "unexpected versionName (expected $EXPECTED_VERSION)"; exit 1; }
unzip -p "$W/FlossIms.apk" 'classes*.dex' > "$W/all.dex"
grep -qa "stripSeparators" "$W/all.dex" \
  || { log "RFC 3966 patch not present in the built dex"; exit 1; }
grep -qa "onSubscriberAssociatedUriChanged" "$W/all.dex" \
  || { log "P-Associated-URI patch not present in the built dex"; exit 1; }
grep -qa "IEEE-802.11" "$W/all.dex" \
  || { log "VoWiFi IWLAN PANI patch not present in the built dex"; exit 1; }
grep -qa "iwlanCapabilities" "$W/all.dex" \
  || { log "VoWiFi IWLAN capability patch not present in the built dex"; exit 1; }
if [ -f "$AMRWB" ] && ! grep -qa "audio/amr-wb" "$W/all.dex"; then
  log "AMR-WB patch not present in the built dex"; exit 1
fi
if [ -f "$AMRWB" ] && ! grep -qa "me/phh/sip/AmrNb" "$W/all.dex"; then
  log "AMR-NB modes patch not present in the built dex"; exit 1
fi
if [ -f "$AMRWB" ] && ! grep -qa "me/phh/log/Rlog" "$W/all.dex"; then
  log "log privacy patch not present in the built dex"; exit 1
fi
if [ -f "$ROOT/patches/floss-ut-gba.patch" ] && ! grep -qa "me/phh/sip/GbaCrypto" "$W/all.dex"; then
  log "UT GBA patch not present in the built dex"; exit 1
fi
if [ -f "$ROOT/patches/floss-srvcc.patch" ] && ! grep -qa "notifySrvccStarted" "$W/all.dex"; then
  log "SRVCC patch not present in the built dex"; exit 1
fi
if [ -f "$ROOT/patches/floss-refresh.patch" ] && ! grep -qa "Refreshing the session of" "$W/all.dex"; then
  log "refresh patch not present in the built dex"; exit 1
fi
if grep -qa "No response to INVITE" "$W/all.dex"; then
  log "old INVITE timeout patch unexpectedly present in the built dex"; exit 1
fi
if [ -f "$AMRWB" ] && ! grep -qa "me/phh/sip/JitterBuffer" "$W/all.dex"; then
  log "jitter buffer not present in the built dex"; exit 1
fi
if [ -f "$AMRWB" ] && ! grep -qa "me/phh/sip/CallVolume" "$W/all.dex"; then
  log "call volume not present in the built dex"; exit 1
fi
if [ -f "$ROOT/patches/floss-ut-xcap.patch" ]; then
  grep -qa "me/phh/ims/PhhUt" "$W/all.dex" \
    || { log "UT patch (PhhUt) not present in the built dex"; exit 1; }
  grep -qa "communication-waiting" "$W/all.dex" \
    || { log "UT patch (communication-waiting) not present in the built dex"; exit 1; }
  grep -qa "updateCallWaiting" "$W/all.dex" \
    || { log "UT patch (updateCallWaiting) not present in the built dex"; exit 1; }
  grep -qa "notifyCurrentCapabilities" "$W/all.dex" \
    || { log "UT patch (notifyCurrentCapabilities) not present in the built dex"; exit 1; }
  grep -qa "CS retry (CODE_LOCAL_CALL_CS_RETRY_REQUIRED)" "$W/all.dex" \
    || { log "UT CSFB fix (CODE_LOCAL_CALL_CS_RETRY_REQUIRED) not present in the built dex"; exit 1; }
fi
if [ -f "$ROOT/patches/floss-call-waiting-fix.patch" ]; then
  grep -qa "Incoming waiting INVITE" "$W/all.dex" \
    || { log "call waiting fix patch not present in the built dex"; exit 1; }
  grep -qa "multipart/mixed" "$W/all.dex" \
    || { log "multipart call-waiting SDP support not present in the built dex"; exit 1; }
  grep -qa "extractInviteSdp" "$W/all.dex" \
    || { log "multipart SDP extraction helper not present in the built dex"; exit 1; }
fi
if [ -f "$ROOT/patches/floss-ussd.patch" ] && ! grep -qa "g.3gpp.ussd" "$W/all.dex"; then
  log "USSD over IMS not present in the built dex"; exit 1
fi
if [ -f "$ROOT/patches/floss-conference.patch" ]; then
  grep -qa "conf-factory.ims" "$W/all.dex" \
    || { log "IMS conference factory URI not present in the built dex"; exit 1; }
  grep -qa "Merge needs two established calls" "$W/all.dex" \
    || { log "IMS conference merge implementation not present in the built dex"; exit 1; }
  grep -qa "Merge: conference" "$W/all.dex" \
    || { log "IMS conference result handling not present in the built dex"; exit 1; }
fi
unzip -l "$W/FlossIms.apk" | grep -q "librnnoise_jni.so" || { log "rnnoise lib missing"; exit 1; }

cd "$ROOT"
OUT="$W/tree"
mkdir -p "$OUT"
cp -r prebuilt/flossims-v67/system "$OUT/system"
cp "$W/FlossIms.apk" "$OUT/system/priv-app/FlossIms/FlossIms.apk"
log "done"
echo "$OUT"
