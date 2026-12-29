# Idriç on Android — the cost of reading one file

**Start with the text loop.** The checked reader allocates about 1.6 MB to decide that 1,024 lowercase `x` characters contain no chords. There is no chart output, drawing, file access or songbook lookup in that operation. Three compiler experiments together left almost all of that cost in place.

**For a large collection, shrink the saved state of recursive calls first.** That change alone took the 560-song index check from 643 ms to 155 ms in the host trials. It can proceed independently of the text work.

The [reader under test](https://github.com/dilapidated-shed/tablature/commit/671664d500de721d452448728c8dad124257d8cc) already includes the application improvements. All comparisons below leave that reader unchanged. The experimental backends are local research builds. None is installed on a C67 or included in the reader merge.

## Where the small-file cost appears

The production entry point received a recognition request containing just one line of repeated characters. An independent checked Idriç probe then exercised simpler operations through the same managed DEX export path. Values are median cumulative bytes allocated per call on Linux x86-64 ART 10.

| Operation on 1,024 characters | x | é | 😀 |
| --- | ---: | ---: | ---: |
| Read the first character after the command | 229,376 | 229,376 | 237,568 |
| Reverse and read the first character | 311,296 | 311,296 | 311,296 |
| Reverse twice and read the first character | 393,216 | 393,216 | 393,216 |
| Count scalars with a tail-recursive loop | 376,832 | 376,832 | 376,832 |
| Advance scalar, UTF-8 and UTF-16 offsets | 901,120 | 1,196,032 | 1,490,944 |
| Recognize the line through the production reader | 1,605,632 | 1,884,160 | 2,179,072 |

These rows are independent programs or paths. Adding or subtracting them would give a misleading breakdown. The generated [managed unpack code](https://github.com/isomorphisms/android-NDK/blob/a2c30add7bb9fda06e00958b5fca960849e903ac/dex/idric/src/Backend/DEX/Heap.idr#L1023-L1038) walks backward over the whole string, boxes each scalar and constructs list nodes. Even the first-character probe pays for the whole tail. The position loop also constructs values for three running counts. Check both sources of allocation separately.

## What the compiler experiments changed

The same 1,080-byte chart recognition request returned the same 1,347-byte reply, including all offsets, for every build. The index request was 5,729 bytes and described 560 songs. MB is decimal. Times cover a single managed call on the host.

| Backend | DEX bytes | Chart ms | Chart MB | Index ms | Index MB |
| --- | ---: | ---: | ---: | ---: | ---: |
| Reader pin | 503,772 | 28.8 | 2.35 | 643 | 23.84 |
| Emit small literals as integers | 499,724 | 27.2 | 2.23 | 624 | 23.50 |
| Skip unused constructor fields | 464,008 | 28.5 | 2.34 | 620 | 23.84 |
| Save only needed locals across calls | 450,128 | 27.2 | 2.34 | 155 | 15.76 |
| All three | 406,320 | 21.2 | 2.22 | 128 | 15.43 |

Five fresh processes per variant ran in rotated order. The table gives medians of the second and third calls per operation, ten measurements per cell. Chart timing varied substantially. The baseline range was 20.6–64.7 ms and the combined range was 11.8–65.7 ms. The frame-only index range of 136–224 ms was entirely below the baseline range of 582–1,175 ms. The host was shared. Neither timing is a phone startup measurement.

On one Android 10 x86-64 emulator boot, the baseline and combined builds each ran twice per operation in separate processes. Mean process allocations fell from 23.96 to 15.52 MB for the index and from 2.343 to 2.212 MB for chart recognition. The small restore averaged 147,456 bytes for both. All 12 replies matched. These counters are quantized and include background allocation. Peak and retained heap still need measurement.

## First compiler changes

### 1. Consume text without making a character list

Work in the [managed Unicode traversal issue](https://github.com/isomorphisms/android-NDK/issues/51) with [Idriç text and list fusion](https://github.com/isomorphisms/Idric/issues/163). Use the real `--directive managed-exports` path. The existing specialized unpack path allocates a code-point array and has different eligibility and Android API requirements.

- Begin with an immutable source string and a UTF-16 position for a checked, forward-only traversal. Advance by the decoded scalar width. Return the same values on empty input, CRLF, combining marks, supplementary characters and malformed input according to the existing boundary contract.
- Show that reading only the first character stops allocating in proportion to the unused suffix. The generated plan must show that the eligible path avoids both the eager list and a whole-input array. Exercise 0, 128, 512, 1,024, 2,048 and 8,192 scalars.
- For actual recognition, retain line boundaries as source offsets. A failed chord-only interpretation may revisit that line for bracketed tokens. Test that fallback explicitly. If the tail is shared, escapes, becomes a constructed list or crosses an unknown closure, preserve ordinary list behavior or materialize at the boundary.
- Next carry the three offsets as primitive loop locals where [checked bounds](https://github.com/isomorphisms/Idric/issues/162) justify it. UTF-8 byte counts can exceed UTF-16 lengths. Prove the limit independently or retain wider arithmetic. Reconstruct source records where they become observable. Preserve exact integers and checked JNI conversions.

**First acceptance test.** Compile the identical checked program with and without the transform. Check complete replies, input consumption and generated instructions. Include an escaping-tail case that must stay on the ordinary path. Demonstrate the change in the unchanged chart request before claiming an application benefit. Track [representation work](https://github.com/isomorphisms/android-NDK/issues/52) separately from the cursor.

### 2. Keep only live values in recursive frames

Use [android-NDK issue 53](https://github.com/isomorphisms/android-NDK/issues/53). The [current save](https://github.com/isomorphisms/android-NDK/blob/a2c30add7bb9fda06e00958b5fca960849e903ac/dex/idric/src/Backend/DEX/Heap.idr#L506-L525) collects every distinct mapped local. At 34 static resume sites the reader restores 1,398 references. Two independent control-flow analyses agreed that only 48 are read before overwrite or return. The experiment saved 48. Slot zero is the resume selector and is excluded. These are static sites, not execution counts.

- Compute the union of uses across successors, remove definitions and carry outer continuation needs into nested bindings. Compute it once per body for production. The prototype revisits subtrees and may compile slowly.
- Keep save and restore order identical. Preserve argument staging, return registers, closure captures, mutable aliases, reentry and supported exception paths. For any unsupported control flow, keep the conservative frame.
- Challenge the transform with a value used on one branch only, nested and mutual calls, shared mutable cells and a large dead prefix. Deliberately omit a required value and require a semantic failure. Verify that dropping a frame slot actually releases the large object when no other alias survives.

**Test which values survive.** One continuation needs no old values, 24 need one, six need two and three need four. All five plans agree on the register identities. Make two programs differ only in whether the caller uses `x` or `y` after return. In a third, let the returned value decide and run both outcomes. Check that the right values survive each case. Then add 140 bindings used only on another branch, keeping the executed path and recursion depth fixed. The saved payload on that path should stay constant. Measure generated instructions, register clearing and peak memory separately. Vary depth in a second trial.

**Count the remaining work on return.** The [restore code](https://github.com/isomorphisms/android-NDK/blob/a2c30add7bb9fda06e00958b5fca960849e903ac/dex/idric/src/Backend/DEX/Heap.idr#L827-L838) still emits 1,698 clears across the same 34 sites in every variant. For example, one sorted-map insertion site restores two references instead of 117 and still clears 127 registers. A conservative analysis of ordinary control flow identifies 130 destinations already null in the baseline, 435 with smaller frames and 606 with all three changes. The evidence includes the individual registers. These are static counts. Test eliminating proven redundant clears separately, with Android verification and retained-heap checks. Keep clears needed for type consistency or to release references.

The experiments passed the 12,000-deep recursion and list cases, sibling calls, mutual recursion, a reused closure and literal boundaries on host ART. These controls leave reentry, mutable aliases, mutation controls for live captures, compiler overhead and retained heap open.

### 3. Keep smaller changes separate

- [Numeric literals](https://github.com/isomorphisms/android-NDK/blob/a2c30add7bb9fda06e00958b5fca960849e903ac/dex/idric/src/Backend/DEX/Heap.idr#L118-L149) — preserve shared zero, one and ten. Use an integer constant and boxing for proven signed 32-bit values. Keep wide and dynamic parsing. This removed 330 of 333 decimal constructor sites. Include both endpoints, neighbors outside the interval, negative values and large unsigned inputs.
- [Field extraction](https://github.com/isomorphisms/android-NDK/blob/a2c30add7bb9fda06e00958b5fca960849e903ac/dex/idric/src/Backend/DEX/Heap.idr#L615-L646) — retain tag and arity validation. Skip unused payload reads without renumbering slots. The main measured benefit was 39,764 fewer DEX bytes.
- Defer changes to the generic closure dispatcher and [concatenation](https://github.com/isomorphisms/android-NDK/issues/50) until dynamic counts and copy volume identify a bottleneck. A long generated method alone does not establish a hot path.

## Qualification and rollout

Keep the existing [measurement issue](https://github.com/isomorphisms/android-NDK/issues/49) as the record. Keep the frontend, application, fixtures, ABI and observer fixed while changing one backend feature. Record compiler time, DEX size, allocation, peak and retained memory, and first versus repeated calls. Require deterministic output, equal replies and refusals, checks on Android 10 and 14 and a second consumer before changing the compiler default. Keep Tablature pinned until the new revision qualifies.

The [C67 report](https://github.com/dilapidated-shed/tablature/issues/9) remains open. On the identified handset and build, time the first usable menu, first chart, repeated semitone taps, settings and return to the chart. Record p50, p95, maximum and stalls. Separate input dispatch, reader work, saving, layout and presentation. The current app still scans the stored library and writes full snapshots on position changes.
