# The observer killed its own process

**27 of 96 replays of the archived observer exited 137.** In every one,
the process logged an uncaught assertion about the allocation counter and
then sent itself SIGKILL. The comparison observer changed one branch to
print the counter pair and keep going. All 96 comparison processes finished,
including 29 that returned at least one negative delta. Every field answer
was still checked.

This is a demonstrated failure mechanism on the same guest fingerprint and
byte-identical candidate and observer files. It is the best explanation
for the [five historical exits](attempt.md#reconstructing-the-failures).
Those logs lack the evidence to assign a cause to any one of the five.
They do not establish an out-of-memory event. There is no physical C67
measurement here.

## Controlled replay

Each table entry counts interrupted processes over planned launches.
The strict and recording observers each ran 32 times per build across both
target counts. These are scheduled contrasts on four guest boots. The
counts do not estimate independent device failure rates.

| Guest RAM | ART maximum in matching probes | Original | Record all |
| --- | ---: | ---: | ---: |
| 2 GiB | 512 MiB default | 7/24 | 0/24 |
| 4 GiB | 576 MiB default | 2/24 | 0/24 |
| 2 GiB | 64 MiB | 5/12 | 0/12 |
| 4 GiB | 64 MiB | 2/12 | 0/12 |
| 2 GiB | 256 MiB | 5/12 | 0/12 |
| 4 GiB | 256 MiB | 6/12 | 0/12 |

The [baseline](https://github.com/isomorphisms/android-NDK/actions/runs/52040337895)
and [matched limits](https://github.com/isomorphisms/android-NDK/actions/runs/52040760250)
used Android 10 API 29 x86_64, QSR1.210820.001/7663313, emulator 37.3.10.0.
The default, indexed and compiler-specialized builds accounted for 6, 12
and 9 strict exits. The failure occurred across all three implementations.
See [baseline PID traces](baseline/assertions.tsv), [limit PID traces](limits/assertions.tsv)
and the corresponding raw negative samples ([baseline](baseline/counterexamples.tsv),
[limits](limits/counterexamples.tsv)).

### How a successful call can trigger SIGKILL

The recovered observer checks the field answer, reads the second process
counter, then throws before printing if that reading is less than or equal
to the first. In the [first 2 GiB replay](baseline/assertions.tsv), PID 3801
logged the fatal assertion in FieldObserver.samples at 1798336260.655 and
reported sending signal 9 to itself one millisecond later. The same sequence
identifies each interrupted replay. No field mismatch appears in those stacks.
The missing historical log tag explains why the older shell receipts could
have shown just `Killed`. The original five individual causes remain unknown.

An especially close [control](baseline/counterexamples.tsv) was PID 4104
on the 4 GiB guest. Specialized build, zero extra targets. It printed the
same first three pairs as both historical specialized-0 interruptions.
Its fourth endpoint was 16,384 bytes higher. Then it recorded
5,542,080 → 3,951,456 at dynamic mode zero, batch two. The original check
would have thrown here. The recording observer finished this run and checked
all 256 full-field answers. The prefix does not recover the omitted fifth
reading of either historical run.

### Where the missing bytes went

The most revealing [trace](accounting.tsv) comes from PID 3919, 2 GiB guest,
64 MiB growth limit, default dispatch, 136 extra targets, collect schedule.
These are eight-call batches on the source-direct path, which bypasses
closure application. No GC request intervened between these rows.

| Batch | Change in allocation counter, bytes | GC count | Cumulative bytes freed |
| ---: | ---: | ---: | ---: |
| 89 | 868,352 | 29 | 104,695,688 |
| 90 | −5,549,448 | 29 | 104,695,688 |
| 91 | 868,352 | 29 | 104,695,688 |
| 92 | 884,736 | 29 | 104,695,688 |
| 93 | 7,286,152 | 30 | 111,113,488 |
| 94 | 868,352 | 30 | 111,113,488 |

At 90, managed used dropped from 12,077,368 to 6,527,920 bytes. At 93 the
freed counter increased by 6,417,800. Add this credit to the earlier dip
and subtract it from the later jump. Both yield exactly 868,352. That is
the accounting pattern [described in ART's fix for bug 142328050](https://android.googlesource.com/platform/art/+/4c6d765dae35f7a3e7cafdbe346821622e65d6d4%5E!/).
The arithmetic is a consistency check on this trace. No corrections have
been applied to any samples. Short positive intervals can be distorted too.

## Sustained workload

All **102 processes of 1,024 calls** finished with correct answers, for
104,448 full-field checks. This excludes the paired 256-call replays,
partial runs, edge probes and two empty observer controls. The 13,056
eight-call batches contained 162 negative readings. From the preceding
snapshot through the next one, GC count and bytes freed increased for 161.
The remaining one is batch 90 above. Excluding windows that end at a
requested collection, 159 of 160 dips coincided with both increases.
By comparison, 3,723 of 12,722 positive windows without a request showed
both increases. The windows overlap. They establish timing association,
not an atomic reconstruction of every allocation.
See [baseline windows](baseline/gc_windows.tsv), [limit windows](limits/gc_windows.tsv)
and the corresponding [baseline](baseline/dips.tsv) and [limit](limits/dips.tsv)
counter pairs.

### What changed with dispatch

The following ranges cover **six processes per row**, all natural-order,
136 extra targets, 1,024 calls cycling through the same eight source and
selector pairs. Two guest sizes crossed with default, 64 and 256 MiB
managed limits. No explicit collection until the terminal checkpoint.
The table excludes the ineffective Xmx arm. MiB means 1,048,576 bytes.

| Build | Cumulative allocated MiB | GC count | Largest sampled managed use MiB | Managed bytes after GC | Largest sampled native use MiB | Observed RSS high-water MiB |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Default | 155.67–155.81 | 27–31 | 12.92–16.53 | 119,016 | 5.39–6.28 | 106.16–113.69 |
| Indexed | 153.29–153.42 | 12–19 | 27.40–63.43 | 113,416 | 9.39–19.51 | 122.10–181.90 |
| Compiler-specialized | 152.89–153.00 | 13–18 | 29.47–52.69 | 113,440 | 9.60–16.75 | 133.00–168.01 |

Indexing modestly reduced cumulative process allocation in these runs.
The indexed processes collected less often and reached **higher** sampled
managed use and resident high-water marks. GC scheduling, native cleanup,
JIT activity, input structures and observer work can affect these readings.
The relative instruction counts alone cannot predict peak memory.
Sampling can miss the true maximum. The [per-process baseline](baseline/probes.tsv)
and [limit table](limits/probes.tsv) also contain the zero-extra controls.
The empty observer allocated 442,368 bytes in each baseline guest.

To isolate just the known function at 136 extras, the two default-heap
runs per build accumulated 111.42–111.52 MiB for default, 109.25–109.47
for indexed and 106.34 for compiler-specialized. In contrast, the repeated
control on indexed DEX reached 286.68–286.91 MiB across six conditions.
On the 2 GiB guest with the 64 MiB managed cap it accumulated 300,604,968
bytes while finishing at 113,416 managed bytes. Cumulative allocation
can exceed the cap several times while the process stays alive.

### Retention and pressure checks

* **Retained memory.** In 24 processes the probe requested collection
  after 256, 512, 768 and 1,024 calls. Every checkpoint saw GC count rise
  by two or three. On the 2 GiB guest with the 64 MiB limit, indexed,
  136 extras, managed used was 113,416 → 113,448 → 113,448 → 113,448
  bytes, and native allocated went from 2,525,512 to 2,517,064 bytes.
  Across all 24 trajectories, 21 rose 32 bytes from first to last, three
  rose 16,416. This gives no evidence of large sustained managed retention
  here. Four post-request readings cannot exclude a small or slower leak.
  [Baseline checkpoints](baseline/checkpoints.tsv) and [limit checkpoints](limits/checkpoints.tsv)
  give the unrounded observations.
* **Process limits.** Every observed target had unlimited address space,
  data, resident-set and CPU-time rlimits. The initial `-Xmx64m` probe
  still reported 512 or 576 MiB. Treat the six `small` probes as extra
  default-cap observations. In the second phase every probe reported
  the requested `-XX:HeapGrowthLimit` of 67,108,864 or 268,435,456
  bytes. The original observer was left byte-identical and has no
  maxMemory read of its own.
* **Pressure.** Guest MemTotal was 2,040,544 or 4,035,892 KiB. Across
  interrupted-process samples the lowest available memory was 749,460 or
  2,467,816 KiB respectively. The root memory cgroup's fail and OOM kill
  counters stayed zero in target samples. Observed oom_score_adj was −1000.
  [Baseline launches](baseline/launches.tsv) and [limit launches](limits/launches.tsv)
  keep each exit and partial count. Guest dmesg, vmstat and memory PSI were
  unavailable to this shell. Host cgroup events were unavailable at the
  sampled path. Sampling alone cannot rule out short pressure bursts.
  The PID-specific exception and self-signal identify the immediate cause.

## What to preserve

Keep the answer checks, the reusable partial tests and the independent
host instruction counts. The 600 host observations and all four tables
reproduced byte for byte. The 144 short ART samples match the raw outputs
and retain their original limited interpretation. The final short observer
still has the same positivity assumption. This investigation leaves it
and the compiler unchanged.

For future measurement, record both readings even when they go backwards.
Treat the affected interval and any rebound as unreliable for per-batch
cost. Keep correctness failures fatal. Preserve all log buffers and the
process PID before classifying or retrying a kill. Use long, matched,
settled endpoints for allocation volume and separate high-water and
post-collection measurements for memory questions.

[Historical sources and object lifetimes](attempt.md) ·
[Replay protocol and definitions](protocol.md) ·
[Run, commit, artifact and archive digests](runs.tsv)
