# Checked Text numeric casts

IB's complete admitted HTML/Prepaint consumer reaches the checked primitive
`Cast String Integer` when reading independently supplied source byte counts.
Merged backend 6ab4818219efa7ea5eda137ca6b76976eb2a4d42 refuses that operation.
Do not replace IB's semantics or manufacture its observations to avoid it.

The source boundary remains `Text` to the chosen source integer width. The
managed representation is an implementation detail. Integer conversion must
retain invalid-input behavior and narrowing must retain signed/unsigned width;
a platform parser exception or arbitrary-precision storage must not silently
replace those semantics. Decimal, fractional and malformed dynamic inputs need
independent runtime expectations and a compiled mutation control.

The inherited frontend's Chez support is a semantic reference only, never the
candidate DEX producer. Candidate bytecode must come from checked source through
the maintained DEX backend. Host reference execution, independent DEX decoding,
ART execution and application acceptance remain separate observations.

The repaired slice accepts ASCII signed decimal integers, finite decimal or
exponent notation (including the frontend's exponent-letter aliases), and exact
decimal ratios. It retains zero for malformed text and division by zero in a
ratio, and applies the source width after parsing. Complex/polar values,
precision suffixes and explicit nonfinite notation remain unqualified and raise
an explicit `UnsupportedOperationException`; this is not full Scheme numeric
syntax support. Inexact decimal conversion retains the binary Double value
before truncation. The Android platform's
[BigDecimal constructor and integer conversion](https://developer.android.com/reference/java/math/BigDecimal)
provide that target operation; they do not define the source integer type.

Initial host observations: the old backend refuses checked source with
`Managed DEX unsupported numeric cast from String`. With the repair, the same
maintained 20-module IB document consumer typechecks, emits a 277580-byte DEX
and independently decodes. A separate cast fixture emits and decodes. These
are generation/decode observations; ART and compiled-mutant qualification are
still pending. The frontend is 740bbf2b1d9e811fd00c719c3473eede17ceea3b and its
local native support was built with qualified ICK c61e448251744a2f40ad743ebef1a027bdcd2f9d;
the hosted lane uses its declared independent compiler pin.

API 29 execution at backend b2720c422f957bd53f3e5e0895e38b4289735ad8
exposed an erased-ABI defect: fixed-width Text casts called `BigInteger.mod`
and `longValue` on a register whose verified type was only `Object`. ART
rejected the entire generated class before the first `"83"` expectation.
The process exited 137 after Android's uncaught `VerifyError` handler sent
SIGKILL; this was not evidence of memory exhaustion. The source-bound log is
in [IB workflow 41241482726](https://github.com/isomorphisms/ib/actions/runs/41241482726),
artifact 13058346182 (SHA-256
`758451a411163d006ebab28428c150187893030b58d3f977a50c203922eeccf6`).

The Text numeric lowering now checks the helper's erased result as
`BigInteger` before applying the shared width rules, matching other managed
numeric boundaries. Generation and decode are rechecked locally; fresh ART
execution is required before claiming runtime qualification of this repair.

## Direct numeric acceptance extension

The existing three exports remain the candidate boundary. Additional
`Text → Text` exports show the result of direct Text casts to signed and unsigned
16-, 32- and 64-bit integers. Text renders the source value without introducing
an unsigned JNI/Java ABI. The byte exports still return `Int32`, so acceptance
must execute the fixed-width helper calls that previously failed verification.

`cases.tsv` owns the independent literal expectations. `oracle.md` records
their source-semantic basis. `value` rows require exact text equality;
`throws` rows identify deliberately unsupported forms or inexact overflow,
not successful numeric conversion. Malformed text must still produce zero.
Parsing, truncation toward zero, and source-width wrapping are separate
invariants. No expected value is calculated by the DEX producer.

`prepare.grease` builds this checked fixture, an identical repeat, and two
changed-source controls: a constant-zero integer result and unsigned wrapping
in the signed-byte export. It separately builds the pinned frontend's host
reference and compares the ordinary value rows. Unsupported-form exceptions
belong to the bounded DEX contract and are not assertions that Chez must throw
the same Java exception. Baksmali decodes every candidate independently;
Smali assembles only the separate observer.

`observe.grease` requires the declared API29 or API34 x86_64 emulator and checks
transported bytes before execution. The same observer and manifest run against
the positive candidate and both compiled controls in separate ART processes.
Only each control's intended assertion failure qualifies its rejection.
Verifier errors, linkage errors, missing observations and timeouts fail the
lane. Receipts distinguish source generation, decoding, host reference, ART,
and installed IB acceptance. No full application or physical-device claim is
made by this fixture.

The scripts refuse stale output directories and record source revisions,
uncommitted diffs, input hashes, compiler hashes and device identity. Successful
host preparation always records ART as `NOT_RUN`; only completed runtime
observation can produce the separate ART receipt.

`self-test.grease` exercises the captured-log checker on synthetic host files,
including the old failure shape (exit 137 plus `VerifyError`), missing cases,
false final markers, wrong mutant values and unrelated diagnostics. Its receipt
always says `ART NOT_RUN` and `compiled_mutant_execution NOT_RUN`. It cannot
qualify a candidate.

The broader independent cases expose a remaining source-level discrepancy in
the existing helper: its unsupported-notation regular expression also matches
malformed `83invalid`, `1@bogus` and `1.0|junk`, whereas the pinned
frontend reference returns zero. The table retains those zero expectations,
including malformed input through signed-byte and unsigned-64 conversions.
This test extension does not change the compiler parser to make the table
green. Target behavior for those cases must be observed and any repair
qualified separately. Complete integer, fraction, exponent, ratio and width
groups precede malformed cases, so a malformed-input failure does not prevent
the earlier fixed-width regression paths from being exercised.
