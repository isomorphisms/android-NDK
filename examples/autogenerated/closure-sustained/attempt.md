# What stops a long field run?

## Values, actions and evidence

Use the existing [Field.idric](../closure-dispatch/Field.idric) unchanged.
Each of five pure exports has type Int32 → Text → Int32 → Int32.
Call on 32 Unicode scalars with initial state 1. The expected result is
1491436433 for addition, 1800862065 for subtraction, wrapping at 32 bits.
Exercise both modes for dynamic, repeated and direct, zero for known and
specialized. Keep the default, indexed and compiler-specialized builds
distinct from the selected source function. A wrong answer invalidates
that run. A process that dies contributes a censored prefix only.

The checked program cannot observe its own death, monitor its guest and
host, or independently confirm the collector ran. Keep monitoring outside
the Idriç backend, using the existing Python host and independent Smali
observer approach. No change to the compiler, DEX, reference results or
short test. The original runtime artifact is the input. Compare its
candidate hashes to the checked-in manifest before execution.
