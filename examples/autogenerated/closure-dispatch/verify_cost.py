"""Separate semantic, fixture-fidelity and work checks on both emitted programs."""
from csv import writer
from hashlib import sha256
from pathlib import Path
import sys

from build_cases import SIZES, STEPS, source
from trace_dex import APPLY, Dex, signed

LENGTHS = (0, 1, 8, 32, 128)
LANES = ("closure-dispatch", "closure-indexed", "closure-specialized")
FIXED = ("known", "specialized")


def require(condition, detail):
    if not condition:
        raise ValueError(detail)


def oracle(count, text, mode):
    if len(text) < count:
        return -1
    value = 1
    for scalar in text[:count]:
        value = signed(3 * value + (1 if mode == 0 else -1) * ord(scalar))
    return value


def single_target(stats, times):
    require(len(stats.targets) == 1 and sum(stats.targets.values()) == times,
            ("unexpected dispatched targets", stats.targets))
    return next(iter(stats.targets))


def field(dex, variant, n, text, mode):
    answer, stats = dex.run("field_" + variant, n, text, mode)
    expected = oracle(n, text, 0 if variant in FIXED else mode)
    require(answer == expected, (variant, n, text, mode, answer, expected))
    return answer, stats


def probe(dex, indexed, specialized, count):
    answer, stats = dex.run("bare", 41)
    require(answer == 42 and stats.calls[APPLY] == 1, "uncaptured unary argument")
    require(stats.copies == (0 if indexed else 1), "uncaptured copy count")
    unrelated = set()
    for index in range(count):
        answer, stats = dex.run(f"other_{index}", 5, 7)
        require(answer == 5 + 7 * (index + 2), ("extra target", index))
        unrelated.add(single_target(stats, 1))
    require(len(unrelated) == count, ("coalesced or dead targets", count))
    for captured, left, right in [(2, 3, 4), (5, 9, 0), (-8, 1, 7)]:
        answer, stats = dex.run("reuse", captured, left, right)
        first, second = 100 * captured + 10 * left, 100 * captured + 10 * right
        expected = first + 1 + 10 * (second + 2) + 100 * (first + 3)
        require(answer == expected, ("lost or mutated captures", answer, expected))
        require((stats.copies, stats.copied_slots) == ((2, 4) if indexed else (5, 13)),
                ("extensions vs final arguments", stats.copies, stats.copied_slots))
    for variant in STEPS:
        for mode in (0, 1):
            for n, text in [(0, "tail"), (1, ""), (2, "A𝄞!"), (2, "A𝄞?"),
                            (3, "A𝄞"), (3, "A𝄞B1:C"), (3, "B𝄞A1:C")]:
                field(dex, variant, n, text, mode)
    dynamic = [single_target(field(dex, "dynamic", 1, "x", mode)[1], 1)
               for mode in (0, 1)]
    require(dynamic[0] != dynamic[1], "choice moved inside one closure")
    known = field(dex, "known", 1, "x", 0)[1]
    hot = None if specialized else single_target(known, 1)
    require(unrelated.isdisjoint([hot, *dynamic]), "extra command aliases hot path")
    if not indexed:
        require(len(set(dex.order)) == len(dex.order), "ambiguous test order")
        for target in [hot, *dynamic]:
            require(unrelated <= set(dex.order[:dex.order.index(target)]),
                    ("extra target does not precede measured target", target))
    # A deliberately hardwired callback is a semantic mutant, even though
    # returning the known path's answer would save work on the other mode.
    require(dex.run("field_known", 1, "x", 1)[0] != oracle(1, "x", 1),
            "selector probe fails to distinguish a fixed callback")
    return hot, dynamic


def check_control(dex, stats, target, times):
    rank = dex.order.index(target) + 1
    require(stats.tested == dex.order[:rank] * times, "wrong search path")
    require((stats.matches, stats.misses, stats.copies, stats.copied_slots)
            == (times, times * (rank - 1), times, 2 * times), "control drift")
    return rank


def gate(series, direct):
    """Judge measured work, without prescribing a dispatcher or library call."""
    failures = set()
    for n in LENGTHS[1:]:
        reference = series[0, n]
        for extra in SIZES:
            row = series[extra, n]
            if (row.instructions, row.comparisons, row.allocations) != (
                    reference.instructions, reference.comparisons, reference.allocations):
                failures.add("depends-on-unrelated-targets")
            if row.allocations > direct[extra, n].allocations + n:
                failures.add("more-than-one-extra-new-per-scalar")
            if row.copies:
                failures.add("copies-on-saturation")
    return sorted(failures)


def verify(root):
    output = root / "closure-cost"
    output.mkdir()
    handles = []
    def table(name, header):
        handle = (output / (name + ".tsv")).open("x", newline="")
        handles.append(handle)
        report = writer(handle, delimiter="\t", lineterminator="\n")
        report.writerow(header.split())
        return report.writerow

    static = table("generated", "lane extra sha256 dex_bytes generated_instructions "
                   "apply_instructions apply_code_units")
    trace = table("trace", "lane extra variant mode scalars answer target rank hits misses "
                  "all_string_tests switches copies slots new_instances nodes branches "
                  "executed_instructions apply_instructions")
    edges = table("calls", "lane extra variant mode caller callee calls_at_32")
    decisions = table("decisions", "lane variant mode semantics cost reasons")
    for lane in LANES:
        indexed = lane != "closure-dispatch"
        specialized = lane == "closure-specialized"
        series = {(v, mode): {} for v in STEPS for mode in (0, 1)}
        for extra in SIZES:
            directory = root / lane / str(extra)
            require((directory / "Field.idric").read_text() == source(extra), "fixture drift")
            path = directory / "field.dex"
            dex = Dex(path)
            static([lane, extra, sha256(path.read_bytes()).hexdigest(), path.stat().st_size,
                    dex.generated, dex.by_method[APPLY], len(dex.code[APPLY][2])])
            hot, dynamic = probe(dex, indexed, specialized, extra)
            for (variant, mode), observations in series.items():
                for n in LENGTHS:
                    text = ("A𝄞BC" * (n // 4 + 1))[:n]
                    answer, stats = field(dex, variant, n, text, mode)
                    observations[extra, n] = stats
                    rank, target = "-", "-"
                    if specialized and variant == "known":
                        require(not stats.calls[APPLY] and not stats.switches,
                                "whole-body specialization missed the caller")
                    elif variant in ("known", "dynamic", "repeated") and n:
                        times = n * (3 if variant == "repeated" else 1)
                        target = single_target(stats, times)
                        require(target == (hot if variant == "known" else dynamic[mode]),
                                "unexpected target change")
                        if indexed:
                            require(not stats.tested and stats.switches == times,
                                    "indexed experiment did not take the indexed path")
                        else:
                            rank = check_control(dex, stats, target, times)
                    if n == 32:
                        for (caller, callee), calls in stats.edges.items():
                            edges([lane, extra, variant, mode, caller, callee, calls])
                    trace([lane, extra, variant, mode, n, answer, target, rank, stats.matches,
                           stats.misses, stats.comparisons, stats.switches, stats.copies,
                           stats.copied_slots, stats.allocations, stats.nodes, stats.branches,
                           stats.instructions, stats.executed[APPLY]])
        for (variant, mode), rows in series.items():
            reasons = gate(rows, series["direct", 0 if variant in FIXED else mode])
            decisions([lane, variant, mode, "PASS", "REJECT" if reasons else "PASS",
                       ",".join(reasons) or "-"])
            if not indexed and variant in ("known", "dynamic", "repeated"):
                require("depends-on-unrelated-targets" in reasons,
                        ("missed hidden search", variant, mode))
            elif variant == "repeated":
                require("more-than-one-extra-new-per-scalar" in reasons,
                        "missed redundant applications")
            else:
                require(not reasons, (lane, variant, mode, reasons))
    for handle in handles:
        handle.close()
    print("PASS semantic probes, target reachability, negative controls and cost gates")


if __name__ == "__main__":
    verify(Path(sys.argv[1]))
