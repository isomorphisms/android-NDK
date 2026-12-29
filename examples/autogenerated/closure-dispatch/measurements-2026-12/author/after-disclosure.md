# After disclosure

I would keep the tail accumulator for the first comparison. The historical single-pass version resumed a Maybe continuation for each character. My loop has no such bind. The two versions therefore test different things, even though both stop at the field boundary.

One concrete remaining hazard is the do block in my own read_field. Every successfully parsed count still resumes a known continuation. The unmodified read_fields also binds once after the current field and once after the remaining fields. If those binds survive compilation and use generic apply, many short fields can still pay for a closure copy and a program-wide name search repeatedly. A small standalone export could make that cost easy to miss. The tail call inside read_field_body is also only a source property. Inspect the generated code for a loop or direct jump, an ordinary recursive invoke, or a generic trampoline. Inspect reverse and pack separately for per-character calls or allocations. A long field can exhaust the stack if tail calls survive as ordinary recursion. The accumulator and reversal can also increase peak heap use.

## First controlled variant

Hold the accumulator constant and replace the outer bind with a case.

```idris
read_field characters = case read_number characters 0 of
  Nothing ⇒ Nothing
  Just (count, rest) ⇒ read_field_body count rest []
```

Use that as a diagnostic until the generated code establishes whether the two forms already lower identically. Apply the same comparison to read_fields separately. If the backend is in scope, lower a statically known saturated continuation to a direct call with its captures. Retain a general path for unknown functions and preserve partial application, overapplication and shared closure semantics. Count actual copies and name comparisons before deciding how much optimization the fallback needs. Test known and genuinely dynamic continuations independently.

## Discriminating probes

1. Build the original suffix scan, the historical bind-per-character traversal, my accumulator, and the case variant using the same compiler and options. Give each both a minimal export and a build with the full managed application's reachable functions. Confirm that the extra targets survived elimination and record each measured target's position in the dispatch search. A longer list alone need not increase the search distance.
2. Use the same in-memory input prepared before timing. With a fixed field count, grow a single payload. With roughly fixed total payload, vary the number of fields. Separately hold a short field fixed and grow only its untouched suffix. Return a small check value that depends on the decoded result. Do not pack the suffix, take its length or include initial unpack in that last timed interval. Validate exact values and remainders separately. The original raw probe echoes the suffix and its repeated driver ignores decoded values, so neither is sufficient alone.
3. Instrument generic apply entries, target comparisons, closure copies or bytes, and maximum stack depth by call site. Compare counts per character and per field. A slope with payload length in the historical traversal that disappears in the accumulator implicates its inner bind. A slope with field count that falls only in the case variant implicates the outer bind. A residual slope on long fields requires tracing the recursive edge, reverse and pack. Compare a pre-unpacked direct helper run with a count-only loop, reversal alone and packing alone. Use uninstrumented builds for elapsed time, allocation and GC comparisons.
4. Exercise actual read_fields on a long setlist as well as one very long song. The tail-recursive probe driver hides pending work in read_fields. Repeat with truncated bodies, Unicode and the real library decoder. Confirm equal decoded values, exact suffixes, errors and absence of stack or memory failures at the measured sizes.

The original claim still covers only removal of repeated suffix scans. I would require emitted-code or counter evidence before claiming removal of generic dispatch, and repeatable end-to-end results on the intended low-end Android target before claiming faster opens. Where a compiler change is also tested, cross old and new compiler versions with unchanged and changed source to separate their effects. No measurements or builds are claimed here.
