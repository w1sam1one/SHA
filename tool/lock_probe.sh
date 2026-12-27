#!/usr/bin/env bash
# Prov på grenen prov/skarmlas-borttaget. Ska inte mergas.
set -uo pipefail
app=io.github.w1sam1one.sha
apk=build/app/outputs/flutter-apk/app-debug.apk
out="$(mktemp)"
say() { echo "== $*" | tee -a "$out"; }

phase() { # namn, beskrivning
  say "$1: $2"
  adb shell am force-stop "$app"
  adb shell run-as "$app" sh -c "'mkdir -p files; echo $1 > files/probe_phase'" || say "run-as misslyckades"
  adb logcat -c || true
  adb shell am start -W -n "$app/se.sha.sha.MainActivity" > /dev/null
  for _ in $(seq 1 60); do
    adb logcat -d -s flutter:I | grep -q "LOCKPROBE slut $1" && break
    sleep 2
  done
  adb logcat -d -s flutter:I | grep -o 'LOCKPROBE.*' | tee -a "$out"
  adb logcat -d -s flutter:I | grep -q "LOCKPROBE slut $1" || say "INGET SVAR från appen"
  adb logcat -d | grep -E "keystore2" | grep -v " D " | tail -n 8
  sleep 8
  for _ in 1 2 3; do
    adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1
    sleep 2
  done
  echo "skärm: $(adb shell cat /sdcard/ui.xml | grep -oE '(text|content-desc)="[^"]+"' | head -n 12 | tr '\n' ' ')" | tee -a "$out"
}

say "Android $(adb shell getprop ro.build.version.release | tr -d '\r'), API $(adb shell getprop ro.build.version.sdk | tr -d '\r'), $(adb shell getprop ro.build.fingerprint | tr -d '\r')"
adb shell svc power stayon true
adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard
adb install -r "$apk"

phase create-utan-las "ny identitet, telefonen har aldrig haft skärmlås"
adb shell pm clear "$app"

say "sätter PIN: $(adb shell locksettings set-pin 1234)"
phase create-med-pin "ny identitet med PIN"
phase load-med-pin "omstart, PIN kvar (kontroll)"
say "tar bort låset: $(adb shell locksettings clear --old 1234)"
phase load-efter-borttaget "omstart efter borttaget skärmlås (PROVET)"
phase reset-utan-las "Skapa ny identitet utan skärmlås"
say "sätter PIN igen: $(adb shell locksettings set-pin 1234)"
phase reset-med-pin "Skapa ny identitet med PIN igen"

{ echo '```'; cat "$out"; echo '```'; } >> "$GITHUB_STEP_SUMMARY"
echo "##### SAMMANFATTNING"; cat "$out"
# Jobbet är grönt när provet gav svar, vad svaret än är.
[ "$(grep -c 'LOCKPROBE slut' "$out")" -eq 6 ]
