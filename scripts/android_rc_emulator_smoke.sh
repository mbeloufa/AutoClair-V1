#!/usr/bin/env bash
# Clean, unauthenticated startup test of the exact signed APK. No paid API calls.
set -euo pipefail
expected="$1"
apk="$2"
out="$3"
mkdir -p "$out"
pkg=fr.autoclair.autoclair_app
adb wait-for-device
actual="$(adb shell getconf PAGE_SIZE | tr -d '\r\n')"
printf '%s\n' "$actual" | tee "$out/page-size.txt"
test "$actual" = "$expected"
adb shell getprop ro.build.version.sdk > "$out/api-level.txt"
adb logcat -c
adb install "$apk" | tee "$out/install.txt"
grep -Fxq Success "$out/install.txt"
adb shell am start -W -n "$pkg/.MainActivity" | tee "$out/start.txt"
grep -Eq '^Status: ok' "$out/start.txt"
sleep 12
adb shell pidof "$pkg" | tee "$out/pid.txt"
test -s "$out/pid.txt"
adb shell dumpsys activity activities | grep -E 'topResumedActivity|mResumedActivity|ResumedActivity' > "$out/resumed-activity.txt"
grep -Fq "$pkg" "$out/resumed-activity.txt"
adb logcat -d -b crash > "$out/crashes.txt"
if grep -Fq "$pkg" "$out/crashes.txt"; then
  echo 'AutoClair crashed during launch' >&2
  exit 1
fi
adb exec-out screencap -p > "$out/startup.png"
test -s "$out/startup.png"
printf 'PASS: installed and launched AutoClair, PAGE_SIZE=%s, foreground process, no app crash in crash buffer.\n' "$actual" | tee "$out/result.txt"
