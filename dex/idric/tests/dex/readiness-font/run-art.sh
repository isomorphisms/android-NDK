#!/bin/sh
# Separate runtime gate. Does not install or change Tablature.
set -eu
out=${1:?run-dex.sh output directory}
serial=${ANDROID_SERIAL:?explicit authorized serial}
adb=${ADB:-adb}
remote=/data/local/tmp/readiness-font-$$
"$adb" -s "$serial" get-state
"$adb" -s "$serial" shell mkdir "$remote"
trap '"$adb" -s "$serial" shell rm -rf "$remote" >/dev/null 2>&1 || true' EXIT HUP INT TERM
"$adb" -s "$serial" shell 'getprop ro.build.fingerprint; getprop ro.product.cpu.abi; getprop ro.build.version.sdk' > "$out/runtime-identity.txt"
for name in font-assembled font-candidate oracle-runner candidate-runner; do
  "$adb" -s "$serial" push "$out/$name.dex" "$remote/$name.dex" >/dev/null
  "$adb" -s "$serial" shell chmod 444 "$remote/$name.dex"
done
for name in font-assembled font-candidate; do
  runner=oracle-runner; main=Readiness.FontRunner
  if [ "$name" = font-candidate ]; then runner=candidate-runner; main=Readiness.CandidateRunner; fi
  "$adb" -s "$serial" shell "CLASSPATH=$remote/$runner.dex:$remote/$name.dex app_process /system/bin $main" > "$out/$name.art.txt" 2> "$out/$name.art.err"
  tr -d '\r' < "$out/$name.art.txt" > "$out/$name.art.normalized.txt"
  cmp "$out/font_expected.txt" "$out/$name.art.normalized.txt"
done
printf 'assembled-ART\tPASS\ndirect-DEX-ART\tPASS\nphysical-app-startup\tNOT_RUN\n' > "$out/art-receipt.tsv"
