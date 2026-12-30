#!/bin/sh
# Use existing direct DEX writer and independent smali/baksmali from android-NDK.
# Must run on a machine with the pinned compiler and prepared toolchain.
set -eu
src=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
: "${ANDROID_NDK_REPO:?backend checkout}" "${IDRIC_REPO:?compiler checkout}" "${IDRIC:?absolute compiler executable}"
out=${1:?absolute fresh output directory}; mkdir "$out"
test "$(git -C "$IDRIC_REPO" rev-parse HEAD)" = "${IDRIC_EXPECTED_REF:-e7e03fdc896d3740c735c603b5fed792e6172d83}"
test "$(git -C "$ANDROID_NDK_REPO" rev-parse HEAD)" = "${BACKEND_EXPECTED_REF:-6e1c9619a96f28494ad891a32a06edfb72f3e25b}"
backend=$ANDROID_NDK_REPO/dex/idric
"$IDRIC" --version > "$out/compiler-version.txt"
git -C "$IDRIC_REPO" rev-parse HEAD > "$out/compiler-commit.txt"
git -C "$ANDROID_NDK_REPO" rev-parse HEAD > "$out/backend-commit.txt"
python3 "$src/generate.py" "$out"
make -C "$backend" driver IDRIC="$IDRIC"
# These are the existing hash-pinned independent tools, not production compilation.
make -C "$backend" build/oracles/smali-3.0.10.jar build/oracles/baksmali-3.0.10.jar
smali=$backend/build/oracles/smali-3.0.10.jar
baksmali=$backend/build/oracles/baksmali-3.0.10.jar
java -jar "$smali" assemble "$out/smali" -o "$out/font-assembled.dex"
for file in font-assembled; do
  python3 "$backend/tests/dex/check_dex.py" "$out/$file.dex"
  java -jar "$baksmali" disassemble "$out/$file.dex" -o "$out/$file-decoded"
done
python3 "$src/inspect_fixture.py" "$out/font-assembled.dex" "$out/font.bin" > "$out/assembled-inspection.tsv"
# Candidate is compiled from ordinary Idriç source, not the test oracle.
"$IDRIC" -Werror --check --source-dir "$out" --build-dir "$out/checked" "$out/FontRows.idric"
for name in font-candidate font-repeat; do
  IDRIS2_PATH="$backend/build/ttc${IDRIS2_PATH:+:$IDRIS2_PATH}" "$backend/build/exec/idric-dex" --cg dex --source-dir "$out" --build-dir "$out/checked" --output-dir "$out" "$out/FontRows.idric" -o "$name"
  python3 "$backend/tests/dex/check_dex.py" "$out/$name.dex"
done
cmp "$out/font-candidate.dex" "$out/font-repeat.dex"
java -jar "$baksmali" disassemble "$out/font-candidate.dex" -o "$out/font-candidate-decoded"
test -s "$out/font-candidate.checked.anf"; test -s "$out/font-candidate.dex.plan"
grep -F '.method public static row(I)I' "$out/font-candidate-decoded/Idric/Generated.smali"
# Keep evidence instead of guessing at ART/JIT behavior.
(cd "$out" && sha256sum FontRows.idric font-*.dex > dex-sha256.txt)
java -jar "$smali" assemble "$out/runner" -o "$out/oracle-runner.dex"
java -jar "$smali" assemble "$out/candidate-runner" -o "$out/candidate-runner.dex"
printf 'direct-dex-emission\tPASS\nindependent-decode\tPASS\nart-execution\tNOT_RUN\n' > "$out/receipt.tsv"
