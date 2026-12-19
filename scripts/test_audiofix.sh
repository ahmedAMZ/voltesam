#!/usr/bin/env bash
# Offline test of module/audiofix-merge.awk on Samsung-like fixtures. Fails if Bluetooth things leak in.
set -euo pipefail
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
awk -v bfile=scripts/fixtures/policy_sec.xml -v module=primary -v only=voip -v sumfile="$T/sum" \
    -f module/audiofix-merge.awk scripts/fixtures/policy_default.xml scripts/fixtures/policy_default.xml > "$T/merged.xml"
cat "$T/sum"
grep -q '^added_mix=2' "$T/sum"            || { echo "FAIL: voip mixPorts not added"; exit 1; }
grep -q 'sink="voip_tx"' "$T/merged.xml"   || { echo "FAIL: voip_tx route missing"; exit 1; }
grep -q 'primary output,voip_rx' "$T/merged.xml" || { echo "FAIL: existing route not extended"; exit 1; }
grep -qi 'sco' "$T/merged.xml"             && { echo "FAIL: Bluetooth SCO leaked into merged policy"; exit 1; }
grep -q 'a2dp_audio_policy_configuration_7_0.xml' "$T/merged.xml" || { echo "FAIL: A2DP include lost"; exit 1; }
for t in module mixPorts devicePorts routes; do
  [ "$(grep -o "</$t>" scripts/fixtures/policy_default.xml | wc -l)" = "$(grep -o "</$t>" "$T/merged.xml" | wc -l)" ] || { echo "FAIL: <$t> unbalanced"; exit 1; }
done
python3 -c "import xml.dom.minidom,sys; xml.dom.minidom.parse('$T/merged.xml')" || { echo "FAIL: merged XML not well-formed"; exit 1; }
# real Galaxy A05s policy files (from a device report): only voip-rx/voip-tx may be imported
awk -v bfile=scripts/fixtures/a05s_sec.xml -v module=primary -v only=voip -v sumfile="$T/sum2" \
    -f module/audiofix-merge.awk scripts/fixtures/a05s_default.xml scripts/fixtures/a05s_default.xml > "$T/m2.xml"
cat "$T/sum2"
grep -q '^added_mix=2' "$T/sum2" && grep -q '^added_dev=0' "$T/sum2" || { echo "FAIL: A05s import is not exactly voip-rx/voip-tx"; exit 1; }
grep -qE 'USB Device|FM Tuner|Telephony|compressed-offload' "$T/m2.xml" && { echo "FAIL: non-VoIP ports leaked (A05s)"; exit 1; }
grep -q 'sink="voip-tx"' "$T/m2.xml" || { echo "FAIL: A05s voip-tx route missing"; exit 1; }
python3 -c "import xml.dom.minidom; xml.dom.minidom.parse('$T/m2.xml')" || { echo "FAIL: A05s merged XML invalid"; exit 1; }
# regression (v1.3.3): base is format 7.0 -> imported lists must be SPACE separated, never comma/pipe
grep -qE 'samplingRates="[0-9]+,' "$T/m2.xml" && { echo "FAIL: comma-separated samplingRates in a 7.0 policy (audioserver abort)"; exit 1; }
grep -q 'samplingRates="8000 16000 32000 48000"' "$T/m2.xml" || { echo "FAIL: voip-rx/tx rates not converted"; exit 1; }
echo "audiofix merge test OK"
