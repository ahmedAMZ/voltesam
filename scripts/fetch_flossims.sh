#!/usr/bin/env bash
# Prints (stdout, last line) the directory that contains the FlossIms module's `system/` tree.
# FLOSS_SOURCE=patched (default)  -> Floss v67 built from source with RFC 3966 tel URI + P-Associated-URI + VoWiFi/IWLAN patches;
#                                    on any failure falls back to the bundled v67
# FLOSS_SOURCE=latest              -> newest release of clangsdorff/ims, only if it passes check_floss.py
# FLOSS_SOURCE=bundled            -> prebuilt/flossims-v67 (also the fallback on any problem)
set -uo pipefail
BUNDLED="prebuilt/flossims-v67"
SRC="${FLOSS_SOURCE:-patched}"

if [ "$SRC" = "patched" ]; then
  if D=$(bash scripts/build_floss_patched.sh | tail -n 1) && [ -n "$D" ] \
     && python3 scripts/check_floss.py "$D" >&2; then
    echo "$D"
    exit 0
  fi
  echo "patched Floss build failed or did not pass the boot-safety check, falling back to the bundled copy" >&2
  SRC="bundled"
fi

if [ "$SRC" = "latest" ]; then
  W=$(mktemp -d)
  if gh release download --repo clangsdorff/ims --pattern '*.zip' --dir "$W" >&2 2>&1 \
     && [ "$(ls "$W"/*.zip 2>/dev/null | wc -l)" -ge 1 ]; then
    for z in "$W"/*.zip; do
      mkdir -p "$W/x" && unzip -q -o "$z" -d "$W/x" 2>/dev/null
      if [ -f "$W/x/system/priv-app/FlossIms/FlossIms.apk" ] \
         && [ -f "$W/x/system/product/overlay/FlossImsFrameworkOverlay.apk" ]; then
        if python3 scripts/check_floss.py "$W/x" >&2; then
          echo "using latest release asset: $(basename "$z")" >&2
          echo "$W/x"
          exit 0
        fi
        echo "latest FlossIms failed the boot-safety check" >&2
      fi
    done
  fi
  echo "latest FlossIms not usable, falling back to the bundled copy" >&2
fi
echo "$BUNDLED"
