# First claim

I would accept the source-level change as eliminating repeated scans of unrelated tails. For an already parsed count k on a finite list, read_field_body either consumes exactly k characters and returns the untouched suffix, or fails when it runs out. The accumulator invariant in initial-design.md supports equivalence to the historical take/drop pair. The parser still accepts a bare colon as zero.

I have not compiled or run this candidate. I would withhold claims about executable correctness, Android performance, stack safety, allocation savings and whole-library scaling.

## Proposed checks

- Compile both variants with identical settings. The baseline replaces the helper and read_field in Replay.idric with the original read_field. Run probe("!") on both and require "ok". Compare the returned value and suffix separately for valid, malformed and randomly truncated inputs, including leading zeros, empty counts, embedded separators and Unicode. Raw probe success is "1" plus the re-framed value and suffix. Failure is "0". The two dispatch forms "!" and "*..." are reserved for tests.
- Verify the real application's saved-library round trips and exact errors with truncated song and setlist fields. Check ManagedCore's application request framing with an extra trailing field.
- For an isolated timing test pass "*N:" followed by N copies of "1:x" with N rendered in decimal, confirming "1". Require "0" on a short final field or extra trailing text. Compare the same sequence of increasing N on both variants and independently exercise long single fields and near-complete truncated inputs. consume_fields exercises read_field with a tail-recursive driver. It excludes the real read_fields list construction and other record work.
- On the same low-end Android target compare warm and cold opens of identical large songbooks. Keep compiler, device, settings and storage conditions fixed. Check the complete decoded content, errors, stack failures and memory use. Report repeated timings and variation before attributing any user-visible speedup to this change.
