#!/system/bin/sh
# audiofix.sh - fixes the "other side hears his own voice" echo on Floss IMS (VoIP-mode) calls
# WITHOUT the Bluetooth/media breakage of TrebleApp's "alternate audio policy".
#
# What TrebleApp's switch does (phh-prop-handler.sh, persist.sys.phh.caf.audio_policy=1):
#   bind-mounts the vendor's /vendor/etc/audio_policy_configuration_sec.xml (Samsung's own policy)
#   OVER /vendor/etc/audio_policy_configuration.xml and restarts audioserver + audio HAL.
#   The _sec file has the Samsung VoIP paths (echo cancellation) but its Bluetooth/A2DP part does
#   not fit the GSI's Bluetooth stack -> BT media goes to the speaker.
# What this script does instead: keep the DEFAULT policy (Bluetooth intact) and only ADD the
#   non-Bluetooth ports/routes that exist in _sec (see audiofix-merge.awk).
#
# Usage (root):  audiofix.sh apply | revert | status | report | auto
# Kill switch:   resetprop -p persist.voltekeeper.audiofix off      (off | report | apply; default apply)

MODDIR=${0%/*}
VDIR=${AUDIOFIX_VDIR:-/vendor/etc}
WORK=${AUDIOFIX_WORK:-/data/adb/voltekeeper/audiofix}
LOG=${AUDIOFIX_LOG:-/data/local/tmp/voltekeeper.log}
SEC="$VDIR/audio_policy_configuration_sec.xml"
BASE="$WORK/base.xml"
MERGED="$WORK/merged.xml"
SUM="$WORK/summary.txt"
# Which NEW ports to import from _sec (regex on lower-case names). Default: only the VoIP paths.
ONLY=$(getprop persist.voltekeeper.audiofix.only); [ -z "$ONLY" ] && ONLY=voip

log() { echo "$(date +%H:%M:%S) audiofix: $*" >> "$LOG"; [ -t 1 ] && echo "audiofix: $*"; return 0; }

mkdir -p "$WORK"

AWK=""
for b in /data/adb/magisk/busybox /data/adb/ksu/bin/busybox /data/adb/ap/bin/busybox; do
  [ -x "$b" ] && { AWK="$b awk"; break; }
done
[ -z "$AWK" ] && command -v awk >/dev/null 2>&1 && AWK=awk

TARGET=""
for f in "$VDIR/audio_policy_configuration.xml" "$VDIR/audio/audio_policy_configuration.xml"; do
  [ -f "$f" ] && { TARGET="$f"; break; }
done

is_mounted() { grep -q " $1 " /proc/mounts 2>/dev/null; }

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

do_merge() {
  [ -n "$AWK" ] || { log "no awk available (Magisk/KSU busybox missing)"; return 1; }
  $AWK -v bfile="$SEC" -v module=primary -v only="$ONLY" -v sumfile="$SUM" \
       -f "$MODDIR/audiofix-merge.awk" "$BASE" "$BASE" > "$MERGED" 2> "$WORK/merge.err" || { log "merge failed: $(head -c 200 "$WORK/merge.err")"; return 1; }
  [ -s "$MERGED" ] || { log "merged file is empty"; return 1; }
  # structural sanity: same number of module / mixPorts / routes sections as BASE
  for t in module mixPorts devicePorts routes; do
    a=$(grep -o "</$t>" "$BASE" | wc -l); b=$(grep -o "</$t>" "$MERGED" | wc -l)
    [ "$a" = "$b" ] || { log "sanity check failed for <$t> ($a vs $b)"; return 1; }
  done
  head -n 1 "$MERGED" | grep -q "<?xml" || { log "merged file lost its XML header"; return 1; }
  return 0
}

sig() { cksum "$SEC" "$BASE" "$MODDIR/audiofix-merge.awk" 2>/dev/null | awk '{print $1}' | tr '\n' '-'; echo "$ONLY"; }

do_apply() {
  [ -n "$TARGET" ] || { log "no /vendor/etc/audio_policy_configuration.xml found"; return 1; }
  [ -f "$SEC" ] || { log "vendor has no audio_policy_configuration_sec.xml: nothing to merge (use report)"; return 1; }
  if [ "$(getprop persist.sys.phh.caf.audio_policy)" = "1" ] || [ "$(getprop persist.sys.phh.caf.audio_policy)" = "true" ]; then
    log "TrebleApp 'alternate audio policy' is ON -> turn it OFF, it conflicts with this fix"; return 2
  fi
  if is_mounted "$TARGET"; then
    if [ -f "$WORK/mounted" ]; then log "already applied"; return 0; fi
    log "$TARGET is already bind-mounted by someone else (TrebleApp?) - not touching it"; return 2
  fi
  cp "$TARGET" "$BASE" || { log "cannot read $TARGET"; return 1; }
  S=$(sig)
  if [ -f "$WORK/bad" ] && [ "$(cat "$WORK/bad")" = "$S" ]; then
    log "this policy combination failed before; skipping (rm $WORK/bad to retry)"; return 1
  fi
  do_merge || return 1
  tot=$(sed -nE 's/^(added_mix|added_dev|added_route|extended_route)=//p' "$SUM" | tr '\n' '+')0
  if [ "$(( $tot ))" -eq 0 ]; then log "no additive differences between default and _sec policy: see 'report'"; return 3; fi
  log "merge: $(tr '\n' ' ' < "$SUM")"

  ctx=$(ls -Z "$TARGET" 2>/dev/null | cut -d' ' -f1)
  [ -n "$ctx" ] && chcon "$ctx" "$MERGED" 2>/dev/null
  chmod 644 "$MERGED"
  mount -o bind "$MERGED" "$TARGET" || { log "bind mount failed"; return 1; }
  touch "$WORK/mounted"
  restart_audio
  if healthy; then
    log "applied OK (Bluetooth part of the policy is the stock one)"
    return 0
  fi
  log "audio unhealthy after apply: $WHY -> rolling back"
  save_failure_logs
  do_unmount; restart_audio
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
  [ -f "$BASE" ] && cp "$BASE" "$R/base_used.xml"
  cp "$SEC" "$R/audio_policy_configuration_sec.xml" 2>/dev/null
  for f in $(grep -ho 'href="[^"]*"' "$R"/*.xml 2>/dev/null | sed 's/href="//;s/"//' | sort -u); do
    for d in "$VDIR" /vendor/etc/audio /system/etc; do [ -f "$d/$f" ] && { cp "$d/$f" "$R/inc_$(echo "$f" | tr '/' '_')" 2>/dev/null; break; }; done
  done
  cp "$VDIR"/audio_effects*.xml "$R/" 2>/dev/null
  if [ -f "$R/audio_policy_configuration.xml" ] && [ -f "$SEC" ] && [ -n "$AWK" ]; then
    cp "$R/audio_policy_configuration.xml" "$BASE"
    do_merge && { cp "$MERGED" "$R/merged_preview.xml"; cp "$SUM" "$R/merge_summary.txt"; diff -u "$BASE" "$MERGED" > "$R/merge.diff" 2>&1; }
  fi
  cp "$WORK"/fail_logcat.txt "$WORK"/fail_tombstones.txt "$WORK"/policy_dump.txt "$R/" 2>/dev/null
  dumpsys media.audio_policy > "$R/dumpsys_audio_policy.txt" 2>&1
  logcat -d -b main,system -t 1500 2>/dev/null | grep -iE "AudioPolicy|APM_|audioserver|AudioFlinger|AudioEffect|aec|echo" > "$R/logcat_audio.txt"
  OUT=${AUDIOFIX_OUT:-/sdcard/audiofix-report.tgz}
  tar -czf "$OUT" -C "$WORK" report 2>/dev/null && log "report written: $OUT" || log "report folder: $R"
}

case "$1" in
  apply)  do_apply ;;
  revert) [ -n "$TARGET" ] && { do_unmount; restart_audio; log "reverted"; } ;;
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
      *) do_apply; rc=$?; [ $rc -eq 3 ] && [ ! -f "$WORK/reported" ] && { do_report; touch "$WORK/reported"; } ;;
    esac ;;
  *) echo "usage: $0 apply|revert|status|report|auto" ;;
esac
exit 0
