# What does another closure cost a field reader?

## Type and effect sketch

A field supplies a nonnegative Int32 length in Unicode scalars, Text and an
Int32 selector. The result is an order-sensitive Int32 fold over the declared
prefix, or −1 for truncation. The suffix does not enter the fold. Selectors
0 and 1 must behave differently. Input is supplied at invocation, never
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

## Evidence and language work

The local host has no installed Idriç driver or matching compiler API.
Use the pinned frontend and direct backend in the canonical DEX workflow.
The independent observer needs binary DEX decoding and instruction counters
outside the source language. It must refuse unsupported executed operations.
The first capability under test is selecting the final target and reading
its captures without changing the meaning of partial application.
A useful change must keep the semantic probes green while removing dependence
of the hot path on unrelated reachable targets. Record compiler, host
instruction tracing, ART and physical execution separately.
