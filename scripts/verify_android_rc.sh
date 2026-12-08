#!/usr/bin/env bash
# Verify actual Android outputs; does not build, sign, publish, or access backend.
# Usage: bash scripts/verify_android_rc.sh app.aab app.apk report-directory
set -euo pipefail
export LC_ALL=C
aab="$(realpath "$1")"
apk="$(realpath "$2")"
report="$(realpath -m "$3")"
mkdir -p "$report"
test -s "$aab" && test -s "$apk"
sdk="$ANDROID_HOME"
tools="$sdk/build-tools/36.0.0"
test -x "$tools/apksigner" && test -x "$tools/zipalign" && test -x "$tools/aapt"
# Pin the official release asset digest (GitHub release metadata checked 2026-12-08).
# No unauthenticated metadata API request at build time (previously HTTP 403).
# A failed asset download or SHA mismatch still fails closed.
bundletool_version="1.18.3"
jar="$RUNNER_TEMP/bundletool-all-$bundletool_version.jar"
digest="a099cfa1543f55593bc2ed16a70a7c67fe54b1747bb7301f37fdfd6d91028e29"
curl -fsSL --retry 2 \
  "https://github.com/google/bundletool/releases/download/$bundletool_version/bundletool-all-$bundletool_version.jar" -o "$jar"
printf '%s  %s\n' "$digest" "$jar" | sha256sum --check
printf '%s %s\n' "$bundletool_version" "$digest" > "$report/bundletool-version.txt"
jarsigner -verify "$aab" > "$report/aab-signature.txt" 2>&1
grep -Fq 'jar verified.' "$report/aab-signature.txt"
keytool -printcert -jarfile "$aab" > "$report/aab-certificate.txt"
"$tools/apksigner" verify --verbose --print-certs "$apk" > "$report/apk-signature.txt"
aab_cert="$(awk '/SHA256:/{gsub(":","",$2); print tolower($2); exit}' "$report/aab-certificate.txt")"
apk_cert="$(awk -F': ' '/Signer #1 certificate SHA-256 digest/{print tolower($2)}' "$report/apk-signature.txt")"
[[ "$aab_cert" =~ ^[a-f0-9]{64}$ && "$aab_cert" == "$apk_cert" ]]
printf '%s\n' "$aab_cert" > "$report/signer-sha256.txt"
java -jar "$jar" validate --bundle="$aab" > "$report/bundle-validation.txt" 2>&1
java -jar "$jar" dump config --bundle="$aab" > "$report/bundle-config.txt"
java -jar "$jar" dump manifest --bundle="$aab" --module=base > "$report/aab-manifest.xml"
"$tools/zipalign" -c -P 16 -v 4 "$apk" > "$report/apk-zipalign.txt"
"$tools/aapt" dump badging "$apk" > "$report/apk-badging.txt"
version="$(awk '/^version: /{print $2;exit}' pubspec.yaml)"
version_name="$(cut -d+ -f1 <<< "$version")"
version_code="$(cut -d+ -f2 <<< "$version")"
[[ "$version_code" =~ ^[0-9]+$ ]]
grep -Fq "package: name='fr.autoclair.autoclair_app' versionCode='$version_code' versionName='$version_name'" "$report/apk-badging.txt"
grep -Fxq "sdkVersion:'24'" "$report/apk-badging.txt"
grep -Fxq "targetSdkVersion:'36'" "$report/apk-badging.txt"
if grep -Fq 'application-debuggable' "$report/apk-badging.txt"; then
  echo 'Release APK is debuggable' >&2
  exit 1
fi
python3 scripts/test_android_rc_verify.py
python3 scripts/android_rc_verify.py \
  --aab "$aab" --apk "$apk" --manifest "$report/aab-manifest.xml" \
  --bundle-config "$report/bundle-config.txt" --version-name "$version_name" \
  --version-code "$version_code" --report "$report/verification.json"
git rev-parse HEAD > "$report/source-commit.txt"
flutter --version --machine > "$report/flutter-version.json"
java -version > "$report/java-version.txt" 2>&1
sha256sum pubspec.lock > "$report/lockfile-sha256.txt"
printf 'PASS: signed, non-debuggable AAB and APK; target API 36; ZIP and ELF alignment 16 KB; same signer.\n'
