#!/bin/sh
set -eu
cd "$(dirname "$0")"
out=${1:?absolute output directory required}
mkdir -p "$out"
python3 generate.py "$out"
clang -std=c17 -O2 -Wall -Wextra -Werror -fPIC -shared -I"$out" font.c -o "$out/libfont.so"
clang -std=c17 -O2 -Wall -Wextra -Werror -I"$out" -fno-builtin-memcpy copy.c native_test.c -L"$out" -lfont -Wl,-rpath,'$ORIGIN' -Wl,--wrap=malloc,--wrap=memcpy -o "$out/native-test"
"$out/native-test" > "$out/native-output.txt" 2> "$out/native-allocation-counters.tsv"
cmp "$out/font_expected.txt" "$out/native-output.txt"
readelf -SWs -l "$out/libfont.so" > "$out/native-elf.txt"
objdump -d "$out/libfont.so" > "$out/native-disassembly.txt"
objdump -d "$out/native-test" > "$out/copy-disassembly.txt"
clang --target=aarch64-linux-android21 -ffreestanding -O2 -Wall -Wextra -Werror -fPIC -shared -nostdlib -fuse-ld=lld -I"$out" font.c -o "$out/libfont-aarch64.so"
readelf -SWs -l "$out/libfont-aarch64.so" > "$out/aarch64-elf.txt"
llvm-objdump -d "$out/libfont-aarch64.so" > "$out/aarch64-disassembly.txt"
printf 'native-all-rows\tPASS\nnative-copy-isolation\tPASS\n' > "$out/host-status.tsv"
clang --version > "$out/clang-version.txt"
(cd "$out" && sha256sum font.bin libfont.so libfont-aarch64.so > sha256.txt)
