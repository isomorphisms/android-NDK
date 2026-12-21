# Independent Text cast oracle

`cases.tsv` contains fixed expectations for the checked exports in
`TextNumberCast.idric`. Inputs come from the observer at runtime; they are not
numeric constants embedded in the candidate. The expectations are not copied
from generated DEX, backend reports, or candidate output.

## Reference semantics

The independent reference is the inherited frontend at commit
[`740bbf2b1d9e811fd00c719c3473eede17ceea3b`](https://github.com/isomorphisms/Idric/commit/740bbf2b1d9e811fd00c719c3473eede17ceea3b):

- [`Compiler/Scheme/Common.idr`](https://github.com/isomorphisms/Idric/blob/740bbf2b1d9e811fd00c719c3473eede17ceea3b/Compiler/Scheme/Common.idr)
  routes the source string-to-integer primitive to `cast-string-int`,
  `cast-string-boundedInt`, or `cast-string-boundedUInt`. Signed widths pass
  the index of their sign bit; unsigned widths pass their bit count.
- [`_/support/chez/support.ss`](https://github.com/isomorphisms/Idric/blob/740bbf2b1d9e811fd00c719c3473eede17ceea3b/_/support/chez/support.ss),
  Git blob `d6879a1a0581af956dc6e87eb8e42534355a134f`, rejects a leading
  `#`, parses with `string->number`, maps a nonnumber to zero, truncates
  toward zero, and then applies the chosen width.

These functions define the reference calculation used here. Chez is a semantic
reference, never the producer of the candidate DEX.

The literal numeric expectations were calculated independently and checked by
loading that unchanged support file into Chez Scheme 10.4.1. The file's
SHA-256 is
`3582b47ed01e8cc2126d2ef78e269fea27df8aae9537e0edbc33726807a64d34`.
All 128 `value` rows agreed with the reference. This is host reference
execution; it does not establish candidate generation, DEX verification, ART
execution, or installed IB behavior.

For a signed width, retain the low width bits and interpret the top retained
bit as the sign. For an unsigned width, retain the low width bits as a
nonnegative integer. Thus `128` narrows to signed byte `-128`, `-129`
narrows to signed byte `127`, and `-1` narrows to unsigned byte `255`.
The wider rows cover the corresponding positive and negative boundaries at
16, 32, and 64 bits, including unsigned values above the signed 64-bit range.

Decimal integer strings and exact ratios retain arbitrary precision before
narrowing. Inexact decimal/exponent strings first acquire the reference's
binary64 value and then truncate. The distinctions are observable:

| Input | Integer result | Reason |
|---|---|---|
| `9007199254740993` | `9007199254740993` | Exact decimal integer |
| `9007199254740993.0` | `9007199254740992` | Rounded binary64 input |
| `9007199254740993/1` | `9007199254740993` | Exact ratio |
| `1e23` | `99999999999999991611392` | Exact integer value of the parsed binary64 number |
| `-7/2` | `-3` | Truncation toward zero |

No decimal rendering of a floating value is used as the oracle. In particular,
using a shortest printable decimal representation would lose the distinction
tested by `1e23`.

## Malformed text and unqualified forms

Malformed text has numeric result zero. The rows include empty and incomplete
forms, whitespace, Unicode digits, a Unicode minus, rejected prefixes,
Java-specific spelling, and misleading numeric prefixes such as
`83invalid`, `1@bogus`, and `1.0|junk`. Finding an `i`, `@`, or
`|` somewhere after a digit is insufficient to establish valid unsupported
numeric syntax.

The 13 `throws` rows are separate from successful numeric conversions:

- Ten rows require exactly `java.lang.UnsupportedOperationException` for
  explicitly unqualified complex, polar, precision, or nonfinite forms.
- Three rows record the unqualified inexact overflow boundary at
  `1e309` and `-1e309`, requiring exactly
  `java.lang.NumberFormatException`. This records the existing target
  overflow boundary; it does not qualify overflow as a supported conversion
  or redefine malformed-input zero.

Those exception class names are target refusal expectations, not Chez
exception names. Valid precision input `1.5|53` produces `1` in the
reference but is intentionally refused by this DEX slice. The checked
complex, polar, nonfinite, and overflowing inputs raise reference conversion
errors. A refusal pass therefore establishes the declared boundary, not
equivalence with the complete frontend numeric grammar.

The frontend also accepts additional Chez syntax, including trailing
unspecified digits (`12#`) and ratios with exponents (`1/2e3`). This
bounded oracle does not claim complete support for these extensions. Any
future qualification must give them independent expectations and preserve the
distinction between a numeric value, malformed-input zero, and explicit
refusal.

## Table contract

The first line is exactly:

`id<TAB>operation<TAB>input<TAB>kind<TAB>expected`

Each data row has exactly five UTF-8 tab-separated fields and a unique
identifier. The input field may be empty. Spaces and other Unicode characters
inside it are literal and must not be trimmed or normalized. Literal tabs and
line endings are excluded from fields; no backslash escape convention is
implied. The table currently has 141 data rows.

The table runs the integer, fractional, exponent, ratio, and width groups
first (104 rows), beginning with `integer-positive`, then the 24
`malformed-*` cases, and finally the 13 exception cases. This order makes
fixed-width casts execute before a
malformed-input discrepancy can stop the suite. The first differing case for
an `Int8`-to-`Bits8` mutation of `signed_byte` is `signed-byte-min`: input
`-128` must produce `-128`, whereas the mutation produces `128`. An
integer-conversion mutation is first observed at `integer-positive`.

`operation` is one of the nine exported method names. The byte methods return
`Int32`; the observer compares their decimal spelling. The other methods
return `Text` containing the canonical decimal integer spelling, so unsigned
64-bit and larger values never pass through an observer integer conversion.

`kind` is either `value` or `throws`. For `value`, `expected` is the
entire exact decimal result. For `throws`, it is one of the two exact
exception class names listed above. Missing rows, unknown operations or kinds,
unexpected exceptions, and mismatched values are failures.

## Evidence required from the candidate

Generation, independent decoding, ART execution on API29, ART execution on
API34, and installed IB acceptance are distinct results. The reference check
above qualifies none of those candidate boundaries.

The ART observer must actually invoke the fixed-width exports; a passing
integer-only invocation cannot establish that the earlier erased
`Object`-to-`BigInteger` boundary is repaired. In particular,
`VerifyError` must remain an unexpected failure and cannot satisfy a
`throws` row.

A compiled source mutation must be produced through the same checked backend
and run against the unchanged observer and expectations. Rejection must be
tied to an observed wrong result at a named case. A compile failure, missing
file, timeout, transport error, or arbitrary process failure does not establish
that the observer detected the semantic mutation.
