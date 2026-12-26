#!/usr/bin/env bash
# Offline test of the policy that module/audiofix.sh builds from the real A05s files.
set -euo pipefail
cd "$(dirname "$0")/.."
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
cp scripts/fixtures/a05s_default.xml "$T/audio_policy_configuration.xml"
cp scripts/fixtures/a05s_sec.xml "$T/audio_policy_configuration_sec.xml"
touch "$T/audio_policy_volumes.xml" "$T/default_volume_tables.xml"
AUDIOFIX_VDIR="$T" AUDIOFIX_WORK="$T/work" AUDIOFIX_LOG="$T/log" sh module/audiofix.sh build
O="$T/work/sec_nobt.xml"
! grep -q 'bluetooth_audio_policy_configuration' "$O" || { echo "FAIL: BT include still there"; exit 1; }
for x in a2dpsink_audio r_submix_audio usb_audio audio_policy_volumes default_volume_tables voip-rx voip-tx; do
  grep -q "$x" "$O" || { echo "FAIL: $x missing"; exit 1; }
done
python3 -c "import xml.dom.minidom; xml.dom.minidom.parse('$O')" || { echo "FAIL: XML invalid"; exit 1; }
cat "$T/work/summary.txt"; echo "audiofix test OK"
