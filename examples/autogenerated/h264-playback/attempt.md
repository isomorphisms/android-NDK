# H.264 playback timing for a native Android window

## Intended behavior and types

The same reference timeline drives two silent motion clips. One frame index
denotes a position in a 30-frame-per-second stream. Each presentation time
denotes an offset from the first picture in microseconds. A frame's deadline
is its successor's position, including the end of the final frame.

- `presentation_time : FrameNumber → Microseconds` rounds each rational
  offset independently. No cumulative error may shift a later frame.
- `timeline : List FrameNumber` includes frames 0 through 179 and the exclusive
  end. It must start at zero and end at exactly six seconds.
- `main` writes the timing file. It has no Android effects.

The host Idriç compiler can express this schedule. The Android adapter needs
the native asset manager, extractor, codec, a monotonic clock and a surface.
No direct Idriç binding to this NDK set is currently available in this tree.
The adapter must reject an unexpected frame count, a timestamp outside the
clock tolerance or an incomplete drain. It must stop when its window goes away.

## Verification and language work

`make -f native/video/Makefile clock IDRIC_ROOT=/absolute/path/to/Idric`
uses the bootstrapped compiler's Chez backend in a separate build directory.
Verified with `isomorphisms/Idric` at
`e9262d6d39fe7ffe3171781d8c34afd52e9a7817`. The first draft used
`div` without the arithmetic import and an undefined composition operator.
The current total formulation decomposes the rational to keep the numerator
of the recursive division small. The 181 generated offsets are retained in
`timeline.us` for packaging without a bootstrap dependency. The clip target
compares each encoded presentation time with the first 180 offsets.

The next language boundary is a typed, cancellable binding for extraction
and surface output. Its acceptance would require a checked Idriç caller to
open the asset, release timed frames, interrupt a running decode on window
destruction and close all media handles. Here the Android calls belong to C.
