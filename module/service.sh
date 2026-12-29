#!/system/bin/sh
# VoLTE Keeper - root side. The Android app does the watching; this script only does what
# needs root/shell: bind the IMS service, grant a permission, start the app.

MODDIR=${0%/*}
IMS=com.langsdorff.flossims
APP=com.ahmad.voltekeeper
LOG=/data/local/tmp/voltekeeper.log

log() { echo "$(date +%H:%M:%S) $*" >> "$LOG"; }

[ -f "$LOG" ] && [ "$(wc -c < "$LOG")" -gt 50000 ] && : > "$LOG"

until [ "$(getprop sys.boot_completed)" = "1" ]; do sleep 2; done
sleep 5

# com.android.phone keeps this binding only in memory, so it has to be repeated whenever
# the phone process restarts (see the loop below). Same call the Floss IMS module made.
bind_ims() {
  for slot in 0 1; do
    out=$(cmd phone ims set-ims-service -s "$slot" -d -f 0,1 "$IMS" 2>&1)
    log "bind slot $slot: ${out:-ok}"
  done
}

# The GSI's APN list has no "ims" APN for some carriers; without it there is no IMS data
# network and VoLTE cannot register. For every inserted SIM whose PLMN has no ims-type APN:
#   - use the verified entry from apn-ims.conf (numeric|apn|protocol|roaming_protocol), or
#   - else the GSMA default ("ims", IPv4v6), unless persist.voltekeeper.generic_apn=0.
# A wrong guess is harmless: the IMS network just fails and the phone stays on 2G/3G/CS voice.
ensure_apn() {
  SIMS=$(getprop gsm.sim.operator.numeric | tr ',' ' ')
  DONE=" "
  for num in $SIMS; do
    case "$DONE" in *" $num "*) continue ;; esac
    DONE="$DONE$num "
    [ "${#num}" -ge 5 ] || continue
    have=$(content query --uri content://telephony/carriers --projection _id \
           --where "numeric='$num' AND type LIKE '%ims%'" 2>&1)
    case "$have" in *Row:*) log "ims APN for $num already present"; continue ;; esac
    line=$(grep -m1 "^$num|" "$MODDIR/apn-ims.conf" 2>/dev/null)
    if [ -n "$line" ]; then
      IFS='|' read -r _ apn proto roam <<EOF2
$line
EOF2
      src=verified
    elif [ "$(getprop persist.voltekeeper.generic_apn)" = "0" ]; then
      log "no ims APN for $num and generic fallback is off"; continue
    else
      apn=ims; proto=IPV4V6; roam=IPV4V6; src=generic
    fi
    mcc=${num%??}; mnc=${num#???}
    [ "${#num}" -eq 6 ] && { mcc=${num%???}; mnc=${num#???}; }
    out=$(content insert --uri content://telephony/carriers \
      --bind name:s:IMS --bind numeric:s:"$num" --bind mcc:s:"$mcc" --bind mnc:s:"$mnc" \
      --bind apn:s:"$apn" --bind type:s:ims --bind protocol:s:"$proto" \
      --bind roaming_protocol:s:"$roam" --bind carrier_enabled:i:1 --bind user_visible:i:0 2>&1)
    log "ims APN ($src) for $num added: ${out:-ok}"
  done
}

# Verified from stock One UI 7 boot log (Galaxy A05s, Vodafone Egypt 60202):
# supplementary services (UT/XCAP) use a dedicated "hos" APN of type "xcap" (IPv6 / IP roaming).
ensure_xcap_apn() {
  SIMS=$(getprop gsm.sim.operator.numeric | tr ',' ' ')
  case " $SIMS " in *" 60202 "*) ;; *) return 0 ;; esac
  have=$(content query --uri content://telephony/carriers --projection _id \
         --where "numeric='60202' AND type LIKE '%xcap%'" 2>&1)
  case "$have" in
    *Row:*)
      # The network refuses this APN as IPv6 only (v2.1.0 set that): put IPV4V6 back
      content update --uri content://telephony/carriers --bind protocol:s:IPV4V6 --bind roaming_protocol:s:IP \
        --where "numeric='60202' AND apn='hos'" >/dev/null 2>&1
      log "xcap APN for 60202 already present"; return 0 ;;
  esac
  out=$(content insert --uri content://telephony/carriers \
    --bind name:s:hos --bind numeric:s:60202 --bind mcc:s:602 --bind mnc:s:02 \
    --bind apn:s:hos --bind type:s:xcap --bind protocol:s:IPV4V6 \
    --bind roaming_protocol:s:IP --bind carrier_enabled:i:1 --bind user_visible:i:0 2>&1)
  log "xcap APN (hos) for 60202 added: ${out:-ok}"
}

# Same idea as the call-fix module v5.4: keep the IMS/IWLAN/QNS apps out of Doze/standby (once, at boot).
exempt_doze() {
  for pkg in "$IMS" "$APP" com.google.android.iwlan com.android.telephony.qns; do
    cmd deviceidle whitelist +"$pkg" >/dev/null 2>&1
  done
}

log_vowifi_env() {
  iw=$(pm list packages com.google.android.iwlan 2>/dev/null | grep -q com.google.android.iwlan && echo yes || echo no)
  qn=$(pm list packages com.android.telephony.qns 2>/dev/null | grep -q com.android.telephony.qns && echo yes || echo no)
  log "vowifi env: wfc_ovr=$(getprop persist.dbg.wfc_avail_ovr) iwlan=$iw qns=$qn"
}

log "service started (module $(grep -m1 '^version=' "$MODDIR/module.prop"))"
exempt_doze
log_vowifi_env
pm grant "$APP" android.permission.READ_PHONE_STATE >/dev/null 2>&1
# Floss IMS is a normal privileged app (no system uid), so these need a grant.
for p in RECORD_AUDIO READ_PHONE_STATE ACCESS_FINE_LOCATION ACCESS_BACKGROUND_LOCATION; do
  out=$(pm grant "$IMS" "android.permission.$p" 2>&1) || log "grant $p failed: $out"
done
am start-service "$APP/.KeeperService" >/dev/null 2>&1
bind_ims

( sleep 20; ensure_apn; ensure_xcap_apn; sleep 60; ensure_apn; ensure_xcap_apn ) &

# Echo fix (other side hears himself): merge Samsung's VoIP audio paths into the DEFAULT audio policy,
# leaving the Bluetooth part stock. Self-validating with automatic rollback; see audiofix.sh.
# Disable with: resetprop -p persist.voltekeeper.audiofix off
( sleep 45; sh "$MODDIR/audiofix.sh" auto ) &

# One more pass a bit later (idempotent), in case telephony was still starting.
( sleep 25; bind_ims ) &

# Re-bind when com.android.phone restarts. pidof every 30 s costs almost nothing.
(
  LAST=$(pidof com.android.phone)
  while true; do
    sleep 30
    P=$(pidof com.android.phone)
    if [ -n "$P" ] && [ "$P" != "$LAST" ]; then
      log "com.android.phone restarted ($LAST -> $P), binding again"
      sleep 15
      bind_ims
      am start-service "$APP/.KeeperService" >/dev/null 2>&1
      LAST=$P
    fi
  done
) &
