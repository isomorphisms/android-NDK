# Immutable bitmap font representation — isolated experiment

Synthetic original 5×7 digits, 10 glyphs × 7 rows = 70 bytes, one 5-bit row in each byte; not the complete Tablature font, not an RGB subpixel renderer. No font licensing dependency. The comparison changes storage/access only, not glyph content, text rendering, GPU upload or platform Views.

- `font.c`: compiled `const uint8_t[70]`; `font_rows` returns a stable read-only address and `font_row` performs a checked indexed byte load. No font-owned heap or data copy. `copy.c` is a deliberate copying control. The native test checks every row, bounds and copy isolation; linker wraps count only explicit calls in the test/copy path, not allocator internals or whole-program allocations. Inspect actual ELF segment flags and instructions independently.
- `generate.py`: generate identical source rows, C header, smali reference and candidate `FontRows.idric`. `array()` in smali performs `new-array` then `fill-array-data`; payload embedding is not zero-copy access. Returning an array exposes a mutable object (test demonstrates independent instances). In production, encapsulate the array or use scalar access. `row()` reference returns constants with a packed switch and no explicit array allocation/fill. This trades more bytecode for no explicit array allocation or copy; ART/JIT code size and heap are not known from disassembly alone.
- `FontRows.idric` is an ordinary checked scalar export, not a claim the direct DEX compiler already recognizes a compact read-only blob. The actual candidate may lower to another representation or refuse the pattern; record either. Do not add an undocumented DEX primitive or switch to Java/Kotlin. If a read-only blob primitive is needed, establish typed bounds, representation and verification separately. Native packaging and DEX runtime semantics are distinct choices.

Run host (Clang + readelf + objdump + LLVM objdump + Python):

```
./run-host.sh /tmp/readiness-font-host
```

With the same prepared Idriç environment as the Tablature pinned attempt (compiler `e7e03fdc896d3740c735c603b5fed792e6172d83`), direct DEX backend `6e1c9619a96f28494ad891a32a06edfb72f3e25b`:

```
export ANDROID_NDK_REPO=/absolute/path/android-NDK
./run-dex.sh /tmp/readiness-font-dex
ANDROID_SERIAL=emulator-5554 ./run-art.sh /tmp/readiness-font-dex
```

`run-dex.sh` uses existing `dex/idric/Makefile` targets for the driver and hash-pinned smali/baksmali, and `tests/dex/check_dex.py`. It checks determinism and records candidate checked ANF/plan/actual disassembly. `run-art.sh` uses the same `app_process` pattern as `tests/dex/device-acceptance.sh`; it runs two independent runners, checks output against glyph rows, and does not install an APK or change user data. Runner execution and mutation isolation are not allocation profiling; add ART allocation measurements in a separate controlled harness with GC/heap counters or an instrumented debug build, keeping process/class initialization separate from first font lookup. ART array header, alignment, zero initialization, page faults, JIT/AOT and rendering copies are not inferred from bytecode.

This review used a standalone fixed two-method DEX binary oracle solely because the independent assembler is absent locally. That encoder is NOT proposed for the repository. The proposed acceptance path uses the maintained smali tool and direct checked compiler instead. ART and candidate emission are unrun.
