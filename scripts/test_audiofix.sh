#!/usr/bin/env bash
# Offline test of module/audiofix-merge.awk on Samsung-like fixtures. Fails if Bluetooth things leak in.
set -euo pipefail
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
awk -v bfile=scripts/fixtures/policy_sec.xml -v module=primary -v sumfile="$T/sum" \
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
echo "audiofix merge test OK"
