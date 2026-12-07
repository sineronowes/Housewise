#!/usr/bin/env bash
# Signs the release bundle with YOUR upload key so Google Play accepts it.
#   usage: tool/sign_aab.sh /path/to/upload.jks upload
# Flutter's default release build is signed with a debug key, so that signature is
# removed first. Passwords are read from KS_PASS and KEY_PASS (or asked for).
set -euo pipefail
cd "$(dirname "$0")/.."

KEYSTORE="${1:?path to upload.jks}"
ALIAS="${2:?key alias, e.g. upload}"
AAB="build/app/outputs/bundle/release/app-release.aab"
OUT="build/app/outputs/bundle/release/housewise_v1_signed.aab"

[ -f "$AAB" ] || { echo "Build first: flutter build appbundle --release"; exit 1; }

if [ -z "${KS_PASS:-}" ]; then read -r -s -p "Keystore password: " KS_PASS; echo; fi
KEY_PASS="${KEY_PASS:-$KS_PASS}"

cp "$AAB" "$OUT"
zip -q -d "$OUT" 'META-INF/*' || true
jarsigner -sigalg SHA256withRSA -digestalg SHA-256 \
  -keystore "$KEYSTORE" -storepass "$KS_PASS" -keypass "$KEY_PASS" "$OUT" "$ALIAS"
jarsigner -verify "$OUT" | head -3
echo "Signed bundle: $OUT"
