#!/usr/bin/env bash
# Release notes for one build: the CHANGELOG.md section of this version + build details.
# Usage: release_notes.sh <versionName> <floss source> <zip>
set -euo pipefail
VER="$1"; SOURCE="$2"; ZIP="$3"
NOTES=$(awk -v v="v$VER" '/^## /{on=($2==v); next} on' CHANGELOG.md)
[ -n "$NOTES" ] || { echo "CHANGELOG.md has no section '## v$VER'" >&2; exit 1; }
printf '## التغييرات / Changes in v%s\n\n%s\n\n' "$VER" "$NOTES"
printf '## تفاصيل البناء / Build details\n\n'
printf -- '- Floss IMS: `%s`\n' "$SOURCE"
printf -- '- Commit: `%s`\n' "${GITHUB_SHA:-local}"
printf -- '- SHA-256: `%s`\n\n' "$(sha256sum "$ZIP" | cut -d' ' -f1)"
printf 'سطّب ملف `%s` من Magisk / KernelSU / APatch واعمل ريستارت.\nFlash it in Magisk / KernelSU / APatch and reboot.\n' "$(basename "$ZIP")"
