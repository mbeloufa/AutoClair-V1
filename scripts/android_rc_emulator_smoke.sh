#!/usr/bin/env bash
# Exact signed APK; unauthenticated startup, no paid calls. Fail closed.
set -euo pipefail
expected="$1"
apk="$2"
out="$3"
mkdir -p "$out"
pkg=fr.autoclair.autoclair_app
stage=initialization
capture() {
  local rc=$?
  trap - EXIT
  set +e
  adb shell dumpsys activity activities > "$out/activities-final.txt" 2>&1
  adb shell ps -A > "$out/processes-final.txt" 2>&1
  adb logcat -d -b crash > "$out/crashes.txt" 2>&1
  adb logcat -d -b main -b system -b events -t 2000 > "$out/logcat-tail.txt" 2>&1
  if [[ ! -s "$out/startup.png" ]]; then adb exec-out screencap -p > "$out/startup.png" 2>/dev/null; fi
  if [[ "$rc" != 0 ]]; then
    printf 'FAIL: stage=%s exit=%s\n' "$stage" "$rc" | tee "$out/result.txt" >&2
  fi
  exit "$rc"
}
trap capture EXIT
stage=page-size
adb wait-for-device
actual="$(adb shell getconf PAGE_SIZE | tr -d '\r\n')"
printf '%s\n' "$actual" | tee "$out/page-size.txt"
test "$actual" = "$expected"
adb shell getprop ro.build.version.sdk > "$out/api-level.txt"
adb logcat -c
stage=install
adb install "$apk" | tee "$out/install.txt"
grep -Fxq Success "$out/install.txt"
stage=start
adb shell am start -W -n "$pkg/.MainActivity" | tee "$out/start.txt"
grep -Eq '^Status: ok' "$out/start.txt"
stage=foreground
sleep 12
# Poll boundedly for genuine foreground + live process; never treat am start
# alone or a screenshot as proof of startup. Preserve every failed sample.
confirmed=0
for attempt in $(seq 1 30); do
  pid="$(adb shell pidof "$pkg" 2>/dev/null | tr -d '\r' || true)"
  adb shell dumpsys activity activities > "$out/activities-$attempt.txt" 2>&1 || true
  grep -E 'topResumedActivity|mResumedActivity|ResumedActivity' "$out/activities-$attempt.txt" > "$out/resumed-activity.txt" || true
  printf '%s pid=%s\n' "$attempt" "$pid" >> "$out/poll.txt"
  if [[ -n "$pid" ]] && grep -Fq "$pkg" "$out/resumed-activity.txt"; then
    # Require two successive samples, so a short-lived startup is not enough.
    confirmed=$((confirmed + 1))
    printf '%s\n' "$pid" > "$out/pid.txt"
    [[ "$confirmed" -ge 2 ]] && break
  else
    confirmed=0
  fi
  sleep 2
done
test "$confirmed" -ge 2
stage=crash-check
adb logcat -d -b crash > "$out/crashes.txt"
if grep -Fq "$pkg" "$out/crashes.txt"; then
  echo 'RoadMap Auto crashed during launch' >&2
  exit 1
fi
stage=screenshot
adb exec-out screencap -p > "$out/startup.png"
test -s "$out/startup.png"
printf 'PASS: exact signed APK; PAGE_SIZE=%s, two foreground samples, no app crash in crash buffer.\n' "$actual" | tee "$out/result.txt"
