"""Count straight-line clears at the audited resume sites in these five plans."""
from collections import deque
from pathlib import Path
import csv
import gzip
from hashlib import sha256
import sys

from audit import REGISTER, check, flow, audit


def known_nulls(lines):
    """Prove null on every incoming path. At entry nothing is known.

    Follow the plan's ordinary control-flow edges. Do not infer null from
    arithmetic, casts, method results or branch outcomes. A successful
    move-object copies its source fact, including for a self-move.
    """
    edges, _, writes = flow(lines)
    before = [None] * len(lines)
    before[0] = set()
    work = deque([0])
    while work:
        i = work.popleft()
        out = before[i] - writes[i]
        if lines[i].startswith("const-null "):
            out.update(writes[i])
        elif lines[i].startswith("move-object "):
            dest, src = REGISTER.findall(lines[i])
            if src in before[i]:
                out.add(dest)
        for j in edges[i]:
            updated = out if before[j] is None else before[j] & out
            if before[j] != updated:
                before[j] = updated
                work.append(j)
    return before


def controls():
    end = ["const-null v4", "return-object v4"]
    branch = ["if-ne v2, v3, :label_1", "const-null v4", ":label_1"]
    loop = [":label_1", "if-ne v2, v3, :label_2", "move-object v4, v5",
            "goto :label_1", ":label_2"]
    for expected, path in [
        (False, []), (False, branch), (True, ["const-null v4"] + branch),
        (False, ["const-null v4"] + loop),
        (True, ["const-null v4", "const-null v5"] + loop),
        (True, ["const-null v5", "move-object v4, v5"]),
        (False, ["const-null v4", "invoke-static {}, LTest;->f()Ljava/lang/Object; => v4"]),
        (False, ["const-null v4", "const v4, 2"]),
        (False, ["const-null v4", "int-to-long v3, v0"]),
    ]:
        got = known_nulls(path + end)[-2]
        check(got is not None and ("v4" in got) == expected, str(path))


def inspect_plan(raw, sites):
    """Only count consecutive null stores on selector match, before restore."""
    plan = raw.decode("utf-8").splitlines()
    starts = [i for i, line in enumerate(plan) if line.startswith("method ")]
    found = {}
    for first, stop in zip(starts, starts[1:] + [len(plan)]):
        method = plan[first].removeprefix("method ")
        if not method.startswith("__idricRecursiveGroup"):
            continue
        numbers = [i+1 for i in range(first, stop) if plan[i].startswith("  ")]
        lines = [plan[i-1].strip() for i in numbers]
        before = known_nulls(lines)
        for i, line in enumerate(lines):
            if not line.startswith("if-ne v14, v2, "):
                continue
            key = method, int(lines[i-1].removeprefix("const v2, "))
            check(key not in found and before[i] is not None, str(key))
            cleared = []
            j = i + 1
            while lines[j].startswith("const-null "):
                cleared.append(lines[j].split()[1])
                j += 1
            check(len(cleared) == len(set(cleared)) and lines[j].startswith("move-object "), str(key))
            redundant = [r for r in cleared if r in before[i]]
            found[key] = (numbers[i+1], len(cleared), len(redundant), ",".join(redundant) or "-")
    check(set(found) == {(s[0], s[2]) for s in sites}, "Unmatched resume site")
    return [(s[0], s[2], *found[s[0], s[2]]) for s in sites]


if __name__ == "__main__":
    controls()
    writer = csv.writer(sys.stdout, delimiter="\t", lineterminator="\n")
    writer.writerow(["variant", "method", "selector", "first_clear_line", "cleared",
                     "known_null", "known_null_registers"])
    root = Path(__file__).resolve().parent
    with (root / "identity.tsv").open() as table:
        for rec in csv.DictReader(table, delimiter="\t"):
            v = rec["variant"]
            raw = gzip.decompress((root / "plans" / (v + ".plan.gz")).read_bytes())
            check(sha256(raw).hexdigest() == rec["plan_sha256"], "Unexpected plan for " + v)
            sites, _ = audit(raw)
            for row in inspect_plan(raw, sites):
                writer.writerow((v, *row))
