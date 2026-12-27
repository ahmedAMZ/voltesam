#!/usr/bin/env bash
# Builds build/VolteKeeper-<version>.zip (flashable Magisk/KernelSU/APatch module).
# Needs: app/build/outputs/apk/release/app-release.apk (built by gradle) and FLOSS_DIR.
set -euo pipefail

FLOSS_DIR="${FLOSS_DIR:?FLOSS_DIR must point to a directory containing system/}"
APK="app/build/outputs/apk/release/app-release.apk"
[ -f "$APK" ] || { echo "missing $APK"; exit 1; }
[ -f "$FLOSS_DIR/system/priv-app/FlossIms/FlossIms.apk" ] || { echo "FlossIms.apk missing in $FLOSS_DIR"; exit 1; }
[ -f "$FLOSS_DIR/system/product/overlay/FlossImsFrameworkOverlay.apk" ] || { echo "overlay missing in $FLOSS_DIR"; exit 1; }

VER=$(sed -n 's/.*versionName *= *"\(.*\)".*/\1/p' app/build.gradle.kts | head -1)
CODE=$(sed -n 's/.*versionCode *= *\([0-9]*\).*/\1/p' app/build.gradle.kts | head -1)
OUT=build/module
rm -rf build/module
mkdir -p "$OUT"

cp -r module/. "$OUT/"
cp -r "$FLOSS_DIR/system/." "$OUT/system/"
mkdir -p "$OUT/system/priv-app/VolteKeeper"
cp "$APK" "$OUT/system/priv-app/VolteKeeper/VolteKeeper.apk"

sed -i "s/^version=.*/version=v${VER}/; s/^versionCode=.*/versionCode=${CODE}/" "$OUT/module.prop"
# Root managers read this to offer updates. Set only on GitHub, where the repository name is known.
if [ -n "${GITHUB_REPOSITORY:-}" ]; then
  sed -i '/^updateJson=/d' "$OUT/module.prop"
  printf '\nupdateJson=https://github.com/%s/releases/latest/download/update.json\n' "$GITHUB_REPOSITORY" >> "$OUT/module.prop"
fi
chmod 755 "$OUT/service.sh" "$OUT/customize.sh" "$OUT/audiofix.sh" "$OUT/post-fs-data.sh"

ZIP="build/VolteKeeper-v${VER}.zip"
rm -f "$ZIP"
(cd "$OUT" && zip -r9 -X "../../$ZIP" . >/dev/null)
echo "built $ZIP"
unzip -l "$ZIP"
