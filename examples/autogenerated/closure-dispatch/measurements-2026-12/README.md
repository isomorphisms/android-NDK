# What did the field parser dispatch?

The [report](Closure-dispatch-434.html) compares the November reader, a fixed test loop and five versions of the parser. The [historical input counts](historical/560.tsv), [600 controlled observations](results/closure-cost/trace.tsv), [parser matrix](parser-matrix.tsv) and [Android emulator allocations](hosted/closure-art/allocations.tsv) measure different paths. No physical C67 measurements are included.

This branch preserves the study's source, tests and measurements. The 91 compiled DEX files remain outside this repository. [The original instructions](Reproduction.md) describe the complete evidence archive. The [original manifest](archive.sha256) identifies those files as well as the retained sources. To run the original recheck, use a fresh copy with the missing DEX files, restore Reproduction.md to README.md and restore archive.sha256 to SHA256SUMS.

For a check of only the retained original files here, use the [source and measurement manifest](retained.sha256). It preserves the archived digests, changing only the path to Reproduction.md.
