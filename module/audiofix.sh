#!/system/bin/sh
# audiofix.sh - fixes the "other side hears his own voice" echo on Floss IMS (VoIP-mode) calls.
#
# Uses Samsung's own /vendor/etc/audio_policy_configuration_sec.xml (known to remove the echo on the
# A05s) with two changes:
#   1) drop the include of Samsung's Bluetooth module, which clashes with the GSI's Bluetooth stack;
#   2) add the volume table includes of the default policy, if _sec lacks them.
# The result is bind-mounted over the default policy. If audio, the VoIP path or Bluetooth A2DP
# is missing afterwards, it is rolled back automatically. Nothing is written to /vendor.
#
# Usage (root):  audiofix.sh apply | revert | status | report | auto
# Kill switch:   resetprop -p persist.voltekeeper.audiofix off      (off | report | apply; default apply)

MODDIR=${0%/*}
VDIR=${AUDIOFIX_VDIR:-/vendor/etc}
WORK=${AUDIOFIX_WORK:-/data/adb/voltekeeper/audiofix}
LOG=${AUDIOFIX_LOG:-/data/local/tmp/voltekeeper.log}
SEC="$VDIR/audio_policy_configuration_sec.xml"
MERGED="$WORK/sec_nobt.xml"
SUM="$WORK/summary.txt"
TRIES="$WORK/tries"

log() { echo "$(date +%H:%M:%S) audiofix: $*" >> "$LOG"; [ -t 1 ] && echo "audiofix: $*"; return 0; }

mkdir -p "$WORK"

TARGET=""
for f in "$VDIR/audio_policy_configuration.xml" "$VDIR/audio/audio_policy_configuration.xml"; do
  [ -f "$f" ] && { TARGET="$f"; break; }
done

is_mounted() { grep -q " $1 " /proc/mounts 2>/dev/null; }

# Restarting audio cuts a running call: wait for it to end first.
# telephony.registry covers Floss IMS calls too (1 = ringing, 2 = active).
in_call() { dumpsys telephony.registry 2>/dev/null | grep -qE 'mCallState=[12]'; }
wait_idle() {
  in_call || return 0
  log "call in progress: waiting before touching audio"
  while in_call; do sleep 5; done
  sleep 3
}

restart_audio() {
  setprop ctl.restart audioserver
  for h in $(getprop | sed -nE 's/.*init\.svc\.(.*audio-hal[^]]*).*/\1/p') vendor.audio-hal-2-0 audio-hal-2-0; do
    setprop ctl.restart "$h"
  done
}

# audioserver must survive and the policy must still know the built-in devices.
# Sets WHY so the log says which check failed.
healthy() {
  WHY=""
  sleep 10
  p1=$(pidof audioserver); [ -n "$p1" ] || { WHY="audioserver not running 10s after restart"; return 1; }
  sleep 10
  p2=$(pidof audioserver); [ "$p1" = "$p2" ] || { WHY="audioserver restarted/crashed again ($p1 -> $p2)"; return 1; }
  dumpsys media.audio_policy > "$WORK/policy_dump.txt" 2>&1
  [ -s "$WORK/policy_dump.txt" ] || { WHY="dumpsys media.audio_policy returned nothing"; return 1; }
  grep -qi "speaker" "$WORK/policy_dump.txt" || { WHY="no speaker in policy dump"; return 1; }
  grep -qiE "voip[-_]rx|VOIP_RX" "$WORK/policy_dump.txt" || { WHY="VoIP path not loaded (our file is not the active policy)"; return 1; }
  if grep -qi "a2dp output" "$WORK/before_dump.txt" 2>/dev/null; then
    grep -qi "a2dp output" "$WORK/policy_dump.txt" || { WHY="Bluetooth A2DP output disappeared"; return 1; }
  fi
  return 0
}

save_failure_logs() {
  logcat -d -b all -t 4000 2>/dev/null | grep -iE "audio|APM_|AudioPolicy|AudioFlinger|DEBUG|tombstone|signal|fatal|libc" > "$WORK/fail_logcat.txt"
  ls -l /data/tombstones 2>/dev/null | tail -n 5 > "$WORK/fail_tombstones.txt"
}

do_unmount() {
  n=0
  while is_mounted "$TARGET" && [ $n -lt 3 ]; do umount "$TARGET" 2>/dev/null; n=$((n+1)); done
  rm -f "$WORK/mounted"
}

# build_policy OUT : _sec minus Samsung's Bluetooth include, plus the volume includes.
build_policy() {
  out=$1
  removed=$(grep -c '<xi:include.*bluetooth_audio_policy_configuration' "$SEC")
  grep -v '<xi:include.*bluetooth_audio_policy_configuration' "$SEC" | grep -v '</audioPolicyConfiguration>' > "$out"
  added=0
  for inc in audio_policy_volumes.xml default_volume_tables.xml; do
    grep -q "$inc" "$SEC" && continue
    # only reference files that really exist next to the policy (a broken include kills the policy)
    [ -f "$(dirname "$TARGET")/$inc" ] || continue
    echo "    <xi:include href=\"$inc\"/>" >> "$out"
    added=$((added+1))
  done
  echo "</audioPolicyConfiguration>" >> "$out"
  printf 'removed_bt=%s\nadded_volumes=%s\n' "$removed" "$added" > "$SUM"
  grep -q '</modules>' "$out" && grep -q 'voip' "$out" || { log "built policy is not usable (no <modules> or VoIP ports)"; return 1; }
  return 0
}

sig() { cat "$SEC" "$MODDIR/audiofix.sh" 2>/dev/null | cksum; }

# Runs from post-fs-data.sh, BEFORE audioserver starts: mounting here needs no audio restart
# (a restart at runtime breaks effect modules such as ViPER4Android).
# TRIES counts boots that were never confirmed healthy; after 2 the fix stays off (no boot loop).
do_boot() {
  rm -f "$WORK/mounted" "$WORK/early"
  mode=$(getprop persist.voltekeeper.audiofix)
  [ -z "$mode" ] || [ "$mode" = "apply" ] || return 0
  [ -n "$TARGET" ] && [ -f "$SEC" ] || return 0
  case "$(getprop persist.sys.phh.caf.audio_policy)" in 1|true) return 2 ;; esac
  is_mounted "$TARGET" && return 2
  [ -f "$WORK/bad" ] && [ "$(cat "$WORK/bad")" = "$(sig)" ] && return 1
  n=$(cat "$TRIES" 2>/dev/null); n=${n:-0}
  [ "$n" -lt 2 ] || { log "2 boots without a healthy check: early mount disabled (rm $TRIES to retry)"; return 1; }
  build_policy "$MERGED" || return 1
  # "0" left by TrebleApp's switch makes phh-prop-handler.sh unmount the policy later in boot and
  # restart audio (that detaches ViPER4Android). Deleting it keeps the switch off without the trigger.
  if [ "$(getprop persist.sys.phh.caf.audio_policy)" = "0" ]; then
    resetprop -p --delete persist.sys.phh.caf.audio_policy && log "cleared persist.sys.phh.caf.audio_policy=0"
  fi
  echo $((n+1)) > "$TRIES"
  mount_policy || return 1
  touch "$WORK/early"
  log "mounted at boot (no audio restart)"
}

# After boot: confirm the early mount, or roll it back.
verify_boot() {
  if ! is_mounted "$TARGET"; then
    log "boot mount was removed by the system; applying now (restarts audio). persist.sys.phh.caf.audio_policy=$(getprop persist.sys.phh.caf.audio_policy)"
    rm -f "$WORK/early" "$WORK/mounted" "$TRIES"
    do_apply; return
  fi
  if healthy; then
    rm -f "$TRIES"; log "boot mount is healthy"; return 0
  fi
  log "audio unhealthy after boot mount: $WHY -> rolling back"
  save_failure_logs
  wait_idle; do_unmount; restart_audio
  sig > "$WORK/bad"; rm -f "$TRIES" "$WORK/early"
  return 1
}

mount_policy() {
  ctx=$(ls -Z "$TARGET" 2>/dev/null | cut -d' ' -f1)
  [ -n "$ctx" ] && chcon "$ctx" "$MERGED" 2>/dev/null
  chmod 644 "$MERGED"
  mount -o bind "$MERGED" "$TARGET" || { log "bind mount failed"; return 1; }
  touch "$WORK/mounted"
}

do_apply() {
  [ -n "$TARGET" ] || { log "no /vendor/etc/audio_policy_configuration.xml found"; return 1; }
  [ -f "$SEC" ] || { log "vendor has no audio_policy_configuration_sec.xml: cannot apply (use report)"; return 1; }
  if [ "$(getprop persist.sys.phh.caf.audio_policy)" = "1" ] || [ "$(getprop persist.sys.phh.caf.audio_policy)" = "true" ]; then
    log "TrebleApp 'alternate audio policy' is ON -> turn it OFF, it conflicts with this fix"; return 2
  fi
  if is_mounted "$TARGET"; then
    if [ -f "$WORK/mounted" ]; then log "already applied"; return 0; fi
    log "$TARGET is already bind-mounted by someone else (TrebleApp?) - not touching it"; return 2
  fi
  S=$(sig)
  if [ -f "$WORK/bad" ] && [ "$(cat "$WORK/bad")" = "$S" ]; then
    log "this policy failed before; skipping (rm $WORK/bad to retry)"; return 1
  fi
  wait_idle
  dumpsys media.audio_policy > "$WORK/before_dump.txt" 2>&1
  build_policy "$MERGED" || return 1
  log "built: $(tr '\n' ' ' < "$SUM")"

  mount_policy || return 1
  restart_audio
  if healthy; then
    log "applied OK (Samsung policy without its Bluetooth module)"
    return 0
  fi
  log "audio unhealthy after apply: $WHY -> rolling back"
  save_failure_logs
  wait_idle; do_unmount; restart_audio
  echo "$S" > "$WORK/bad"
  return 1
}

do_report() {
  R="$WORK/report"; rm -rf "$R"; mkdir -p "$R"
  {
    echo "== files =="; ls -lZ "$VDIR"/audio* "$VDIR"/*policy* 2>/dev/null
    echo; echo "== props =="; getprop | grep -iE "audio|bluetooth|a2dp|phh|ims|sku"
    echo; echo "== mounts =="; grep -E "audio|vendor/etc" /proc/mounts
  } > "$R/info.txt" 2>&1
  [ -f "$TARGET" ] && is_mounted "$TARGET" || cp "$TARGET" "$R/audio_policy_configuration.xml" 2>/dev/null
  cp "$SEC" "$R/audio_policy_configuration_sec.xml" 2>/dev/null
  for f in $(grep -ho 'href="[^"]*"' "$R"/*.xml 2>/dev/null | sed 's/href="//;s/"//' | sort -u); do
    for d in "$VDIR" /vendor/etc/audio /system/etc; do [ -f "$d/$f" ] && { cp "$d/$f" "$R/inc_$(echo "$f" | tr '/' '_')" 2>/dev/null; break; }; done
  done
  cp "$VDIR"/audio_effects*.xml "$R/" 2>/dev/null
  [ -f "$MERGED" ] && cp "$MERGED" "$R/applied_policy.xml"
  cp "$WORK/before_dump.txt" "$SUM" "$R/" 2>/dev/null
  cp "$WORK"/fail_logcat.txt "$WORK"/fail_tombstones.txt "$WORK"/policy_dump.txt "$R/" 2>/dev/null
  dumpsys media.audio_policy > "$R/dumpsys_audio_policy.txt" 2>&1
  logcat -d -b main,system -t 1500 2>/dev/null | grep -iE "AudioPolicy|APM_|audioserver|AudioFlinger|AudioEffect|aec|echo" > "$R/logcat_audio.txt"
  OUT=${AUDIOFIX_OUT:-/sdcard/audiofix-report.tgz}
  tar -czf "$OUT" -C "$WORK" report 2>/dev/null && log "report written: $OUT" || log "report folder: $R"
}

case "$1" in
  apply)  do_apply ;;
  boot)   do_boot ;;
  build)  build_policy "$MERGED" ;;   # used by scripts/test_audiofix.sh
  revert) [ -n "$TARGET" ] && { wait_idle; do_unmount; restart_audio; log "reverted"; } ;;
  report) do_report ;;
  status)
    echo "target=$TARGET"; echo "sec=$([ -f "$SEC" ] && echo present || echo absent)"
    echo "mounted=$(is_mounted "$TARGET" && echo yes || echo no)  by_us=$([ -f "$WORK/mounted" ] && echo yes || echo no)"
    echo "treble_alt_policy=$(getprop persist.sys.phh.caf.audio_policy)  mode=$(getprop persist.voltekeeper.audiofix)"
    [ -f "$SUM" ] && cat "$SUM"; grep audiofix "$LOG" 2>/dev/null | tail -n 8 ;;
  auto)
    mode=$(getprop persist.voltekeeper.audiofix); [ -z "$mode" ] && mode=apply
    case "$mode" in
      off) exit 0 ;;
      report) [ -f "$WORK/reported" ] || { do_report; touch "$WORK/reported"; } ;;
      *) if [ -f "$WORK/early" ]; then verify_boot; else do_apply; fi; rc=$?; [ $rc -eq 1 ] && { do_report; } ;;
    esac ;;
  *) echo "usage: $0 apply|revert|status|report|auto" ;;
esac
exit 0
