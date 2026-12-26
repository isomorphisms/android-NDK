# What does another closure cost a field reader?

## Type and effect sketch

A field supplies a nonnegative Int32 length in Unicode scalars, Text and an
Int32 selector. The result is an order-sensitive Int32 fold over the declared
prefix, or −1 for truncation. The suffix does not enter the fold. The dynamic and direct branches
must distinguish selectors 0 and 1. The known branch always adds. Input is supplied at invocation, never
baked into the compiled module. The input range of the experiment avoids
ambiguous refusals. Arithmetic wraps at 32 bits.

* `step : Int32 → Int32 → Int32` captures a scalar then consumes the state.
* `apply_once : (Int32 → Int32) → Int32 → Int32` shares one application site.
* `reuse` saves a three-argument function with one captured argument.
  Extending this value twice must preserve both the original and its children.
* Another export calls each extra closure. The reader never calls these
  exports. Input length and the number of unrelated targets are independent.
* The exports are pure. Source generation, compilation, DEX decoding,
  measurement and assertions belong to the external test harness.

## Idriç attempt

Compile Field.idric and its generated siblings with the canonical
`idric-dex --cg dex --directive managed-exports` driver. The backend requires
checked ANF, scalar arithmetic, Text unpacking, lists, reusable closures
and tail transfer. No JNI or application adapter is involved.

## Reproduction

The canonical checked DEX workflow runs [verify.grease](verify.grease) with
the checkout, frontend, dexdump and a fresh evidence path after building
the driver. It uses Idriç 740bbf2b1d9e811fd00c719c3473eede17ceea3b.
The optional directives apply only to the managed export experiment.

| Directory | Dispatch |
| --- | --- |
| closure-dispatch | Default name search as a negative control |
| closure-indexed | `--directive experimental-indexed-closures` |
| closure-specialized | Same switch plus `--directive experimental-specialize-final` |

The template stays fixed. [build_cases.py](build_cases.py) inserts only
the other commands. Each calls the common helper on a different closure.
The host observer needs a DEX decoder and a counter at every instruction
boundary, outside the checked program's API. [trace_dex.py](trace_dex.py)
interprets the emitted bytecode subset on the host and rejects unsupported
executed instructions. The independent ART observer is assembled separately
and only calls the checked exports. Neither observer produces candidate DEX.

[verify_cost.py](verify_cost.py) runs all extra commands, verifies their
distinct targets and requires them to precede the tested closures in the
name-search control. The matrix crosses four program sizes with five scalar
counts (0, 1, 8, 32, 128), two selectors and five loop bodies on three builds.
It checks the returned value before considering cost. Further probes cover
truncation, supplementary characters, order, suffix, both directions of
runtime selection, an uncaptured unary function and sharing a partially
applied function. The latter has two extensions and three completions.
The indexed path copies only on the two extensions.

* `closure-cost/generated.tsv` gives file digests, bytes, decoded instruction
  counts and dispatcher code units including switch data. Instruction counts
  exclude payload data and include explicit nops.
* `trace.tsv` counts executed instructions including each external invoke
  once. New instances count explicit DEX allocations. They exclude platform
  internals, including backing arrays and possible Integer.valueOf boxes.
  Slots copied include the tag. String tests also include constructor tags.
* `calls.tsv` records traversed edges at 32 scalars, including all helpers.
* `decisions.tsv` separates correctness from cost. For this fixture the
  cost test expects unchanged instruction, string-test and new-instance
  counts at fixed input across table sizes, no copies at final application,
  and at most one extra explicit allocation per scalar over direct calls.
  These are fixture budgets. Keep the historical control separately
  reproducible if the compiler default changes. A faster default should
  retire its role as the negative control.

The ART step uses [observe-art.grease](observe-art.grease) and
[FieldObserver.smali](FieldObserver.smali) at both extreme sizes. The
process-wide bytes-allocated delta spans two checked calls after warmup.
It includes counter and runtime activity. It cannot identify retained or
peak memory or time on a physical phone.

Earlier repeated calls under ordinary ART ended intermittently in exit 137
with only a Killed line. Spacing launches did not resolve it. The log did
not establish why. A separate -Xint attempt exited 1 before a sample.
Use ordinary ART for all cases. Check all exports together once per program.
Then isolate each variant and selector in a new process. Make two warmup
calls and collect three two-call batches. This bounds work per process
and makes the process-level measurement specific to one case. Expect
coarse deltas from short intervals. Fail on any error or missing sample.
This does not qualify the earlier sustained workload.

## Why the three paths differ

The indexed compiler assigns dense tags from exactly the same checked
list used for the packed switch. It compares the original slot count
(tag plus captures) with arity. A smaller count makes a new partial value,
an equal count passes the old captures and new argument directly, and
oversaturation or an invalid index reaches match failure. User text and
constructor tags stay unchanged. Integer boxing may allocate for large tags.

The second option rewrites one private, entire ANF body. A fresh partial
missing one argument goes straight to a helper whose entire definition
applies its first parameter to the second. The compiler verifies argument
order, arity and non-escape before replacing the call with a named call to
the checked target. It leaves the helper intact for other callers. It
does not specialize a general Maybe bind, inspect branch joins, or turn
arbitrary function values into direct calls. The hand-written
`specialized` and two-way `direct` loops measure source alternatives.

The tail-recursive `known` control delegates the search to a helper. A
direct-call grep in the loop misses it. The `repeated` variant also runs
two canceling applications. It still incurs redundant work with indexed
dispatch. The gate must reject both controls for the appropriate reason.

## Local observations and failed attempts

The first source used a minus glyph unavailable in the pinned prelude.
The first selector also compiled into one target with a branch inside.
Branching before the shared application gives two distinct targets, now
verified dynamically. Testing an additional parser exposed a descending
range [1..0] for zero captures. The unary probe guards the corrected case.

On x86_64 Linux, a recovered Idriç 2bce7677f513d711875e978bd6f5ad28b9e54d58
frontend built the direct DEX backend. All 600 matrix rows passed their
result oracles. The four default DEX files matched the unmodified backend
9f94e42855f712fcb75b12a4706fc3e949c7afbf byte for byte. At 32 scalars the
known path went from 64 to 4,416 name tests and 12,178 to 38,290 interpreted
instructions as the extra targets increased from 0 to 136. Indexed lookup
took 11,602 instructions and the automatic specialization took 9,842 at
either size. See the [local generated counts](generated.tsv) and
[32-scalar sample](sample.tsv). These are host results.

See [the review reconstruction](review.md) for the missing test and the related batching mistake.

## Historical cross-check

[historical.py](historical.py) accepts the path to the SHA-256 pinned
`assets/chordreader-pitch.dex` from the old Import APK and writes TSV to
stdout. It enters the private split method with prepared number/list values,
checks the exact prefix and remainder, and reconstructs each body from
[the fixture](https://github.com/dilapidated-shed/tablature/blob/a6d8acd81c0bc3f29e3138768d1abd538c6d57d4/perf/import.lua#L20-L27).
The 560 independent invocations yielded 109,194,480 failed name comparisons,
797,040 matches and 797,040 copies. The total agrees with the static
calculation in [ai-ci issue 434](https://github.com/isomorphisms/ai-ci/issues/434).
It excludes framing, unpacking, application startup and ART optimization.
