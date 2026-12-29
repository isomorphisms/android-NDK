"""Read-only liveness audit for the pinned ChordReader managed DEX plan."""

from argparse import ArgumentParser
from collections import Counter
import csv
import gzip
import hashlib
from pathlib import Path
import re


HERE = Path(__file__).resolve().parent
GET = "Ljava/util/ArrayList;->get(I)Ljava/lang/Object;"
ADD = "Ljava/util/ArrayList;->add(Ljava/lang/Object;)Z"
SELECTOR = "Ljava/lang/Integer;->valueOf(I)Ljava/lang/Integer;"
REGISTER = re.compile(r"\bv\d+\b")


def check(condition, message):
    if not condition:
        raise ValueError(message)


def next_slot(register):
    return "v" + str(int(register[1:]) + 1)


def flow(lines):
    """Build ordinary branch edges. Model reads before writes at every instruction."""
    edges, reads, writes = [], [], []
    labels = {s: i for i, s in enumerate(lines) if s.startswith(":label_")}
    for i, line in enumerate(lines):
        op = line.split()[0]
        regs = REGISTER.findall(line.split('"')[0])
        read, write = set(), set()
        targets = [i + 1] if i + 1 < len(lines) else []
        if op.startswith(":label_"):
            pass
        elif op in {"goto", "goto/16"}:
            targets = [labels[line.split()[-1]]]
        elif op in {"if-le", "if-ne", "if-eq", "if-lt", "if-ge", "if-gt"}:
            read.update(regs)
            targets.append(labels[line.split()[-1]])
        elif op in {"return", "return-wide", "return-object", "throw"}:
            read.update(regs)
            if op == "return-wide":
                read.add(next_slot(regs[0]))
            targets = []
        elif op in {"invoke-virtual", "invoke-static", "invoke-direct"}:
            if " => " in line:
                result = regs.pop()
                write.add(result)
                if ")J =>" in line:
                    write.add(next_slot(result))
            read.update(regs)
            if "(J)" in line:
                read.add(next_slot(regs[-1]))
        elif op == "check-cast":
            read.update(regs)
        elif op in {"move-object", "move", "sub-int", "add-int", "int-to-long",
                    "text-equal", "const", "const-string", "const-null",
                    "new-instance", "sget-object"}:
            write.add(regs[0])
            if op == "int-to-long":
                write.add(next_slot(regs[0]))
            read.update(regs[1:])
        else:
            raise ValueError("Unknown instruction " + line)
        edges.append(targets)
        reads.append(read)
        writes.append(write)
    return edges, reads, writes


def liveness(lines):
    edges, reads, writes = flow(lines)
    before = [set() for _ in lines]
    after = [set() for _ in lines]
    changed = True
    while changed:
        changed = False
        for i in reversed(range(len(lines))):
            after[i] = set().union(*(before[j] for j in edges[i]))
            live = reads[i] | (after[i] - writes[i])
            if live != before[i]:
                before[i] = live
                changed = True

    def read_before_overwrite(i, register):
        todo, seen = list(edges[i]), set()
        while todo:
            j = todo.pop()
            if j in seen:
                continue
            seen.add(j)
            if register in reads[j]:
                return True
            if register not in writes[j]:
                todo.extend(edges[j])
        return False

    def used(i, register):
        live = register in after[i]
        check(live == read_before_overwrite(i, register), "Disagreement at " + lines[i])
        return live

    return used


def controls():
    # Both algorithms share the decoder, so exercise its branch and use semantics.
    for expected, body in [
        (False, ["const-null v23", "return-object v23"]),
        (True, ["if-eq v0, v1, :label_1", "const-null v23", ":label_1", "return-object v23"]),
        (True, ["move-object v24, v23", "const-null v23", "return-object v24"]),
        (True, ["invoke-static {v23}, LTest;->map(Ljava/lang/Object;)Ljava/lang/Object; => v23",
                "return-object v0"]),
        (True, ["check-cast v23, Ljava/lang/String;", "return-object v0"]),
        (False, [":label_1", "if-ne v0, v1, :label_1", "return-object v0"]),
        (True, [":label_1", "if-ne v0, v1, :label_1", "return-object v23"]),
        (False, ["goto :label_1", "return-object v23", ":label_1", "return-object v0"]),
    ]:
        check(liveness(["move-object v23, v3"] + body)(0, "v23") == expected, str(body))
    try:
        flow(["unknown-op v23"])
    except ValueError:
        return
    raise ValueError("Unrecognized instruction was accepted")


def saved_locals(lines):
    """Recover selector and original registers through DEX invoke-range staging."""
    saved = {}
    for i, line in enumerate(lines):
        if SELECTOR not in line:
            continue
        label = int(lines[i-1].removeprefix("const v2, "))
        check(label not in saved, "Duplicate save label")
        check(lines[i+1] == "invoke-virtual {v13, v10}, " + ADD, "Missing selector")
        end = lines.index("const-null v13", i + 2)
        check(lines[end-1] == "invoke-virtual {v12, v13}, " + ADD, "Missing stack push")
        fields = []
        for j in range(i+2, end-1):
            if ADD in lines[j]:
                frame, value = REGISTER.findall(lines[j])
                check(lines[j-2] == "move-object " + frame + ", v13", "Bad frame reference")
                check(lines[j-1].startswith("move-object " + value + ", "), "Bad staging")
                fields.append(REGISTER.findall(lines[j-1])[-1])
        saved[label] = fields
    return saved


def audit_method(method, source, lines, numbers):
    recursive = method.startswith("__idricRecursiveGroup")
    saved = saved_locals(lines) if recursive else {}
    restored = {}
    counters = Counter()
    used = liveness(lines)
    for i, line in enumerate(lines):
        if recursive and line.startswith("if-ne v14, v2, "):
            label = int(lines[i-1].removeprefix("const v2, "))
            check(label not in restored, "Duplicate restore label")
            restored[label] = []
        if GET not in line:
            continue
        array, slot, destination = REGISTER.findall(line)
        check(lines[i-2] == "check-cast " + array + ", Ljava/util/ArrayList;", "Bad array cast")
        check(lines[i-3].startswith("move-object " + array + ", "), "Unrecognized get")
        index = int(lines[i-1].removeprefix("const " + slot + ", "))
        live = used(i, destination)
        if index == 0:
            counters["zero"] += 1
        elif recursive and lines[i-3] == "move-object v7, v13":
            items = restored[label]
            check(index == 1 + len(items), "Nonconsecutive frame slots")
            items.append((destination, live, numbers[i]))
        else:
            counters["other"] += 1
            counters["unused_other"] += int(not live)

    check(saved.keys() == restored.keys(), "Mismatched save/restore labels")
    rows = []
    for label, items in restored.items():
        registers = [r for r, live, line in items]
        check(registers == saved[label], "Saved registers differ from restored registers")
        retained = [r for r, live, line in items if live]
        rows.append((method, source, label, items[0][2] if items else 0, len(items), len(retained),
                     len(items)-len(retained), ",".join(retained) or "-"))
    return rows, counters


def audit(raw):
    with (HERE / "identity.tsv").open() as f:
        pins = {r["plan_sha256"] for r in csv.DictReader(f, delimiter="\t")}
    check(hashlib.sha256(raw).hexdigest() in pins, "Different plan, audit refused")
    text = raw.decode("utf-8").split("\n")
    starts = [i for i, s in enumerate(text) if s.startswith("method ")]
    sites, others = [], []
    total = Counter()
    for first, stop in zip(starts, starts[1:] + [len(text)]):
        name = text[first].removeprefix("method ")
        source = text[first+1].removeprefix("source: ")
        numbers = [i+1 for i in range(first, stop) if text[i].startswith("  ")]
        lines = [text[i-1].strip() for i in numbers]
        rows, counts = audit_method(name, source, lines, numbers)
        sites.extend(rows)
        total.update(counts)
        if counts["other"]:
            others.append((name, source, counts["other"], counts["unused_other"]))
    summary = (len(starts), len(sites), sum(row[4] for row in sites), sum(row[6] for row in sites),
               total["zero"], total["other"], total["unused_other"])
    check(summary[0:2] == (575, 34), str(summary))
    return sites, others


def main():
    parser = ArgumentParser(description=__doc__)
    parser.add_argument("plan", nargs="?", type=Path, default=HERE / "plans/pin.plan.gz")
    parser.add_argument("--other", action="store_true", help="Report non-frame positive-slot gets")
    args = parser.parse_args()
    raw = args.plan.read_bytes()
    controls()
    sites, others = audit(gzip.decompress(raw) if raw.startswith(b"\x1f\x8b") else raw)
    if args.other:
        print("method\tsource\tpositive_slot_gets\tunread")
    else:
        print("method\tsource\tresume_label\tfirst_get_plan_line\trestored\tread\tunread\tread_registers")
    for row in (others if args.other else sites):
        print(*row, sep="\t")


if __name__ == "__main__":
    main()
