"""Independent reverse search for a non-null or unknown origin before a clear."""
from collections import defaultdict


def register(token):
    return int(token.rstrip(",").removeprefix("v"))


def definitions(text):
    op, *args = text.split()
    if op == "const-null":
        return {register(args[0]): "null"}
    if op == "move-object":
        return {register(args[0]): register(args[1])}
    if op == "int-to-long":
        return {register(args[0]): "unknown", register(args[0]) + 1: "unknown"}
    if op in {"const", "move", "const-string", "sget-object", "sub-int", "new-instance",
              "add-int", "text-equal"}:
        return {register(args[0]): "unknown"}
    if op in {"invoke-direct", "invoke-static", "invoke-virtual"}:
        if "=>" not in args:
            return {}
        dest = register(args[-1])
        if args[-3].endswith((")J", ")D")):
            return {dest: "unknown", dest + 1: "unknown"}
        return {dest: "unknown"}
    if op.startswith((":", "if-", "goto", "return")) or op in {"check-cast", "throw"}:
        return {}
    raise ValueError(text)


def scan(code, numbers):
    writes = [definitions(s) for s in code]
    labels = {s: i for i, s in enumerate(code) if s.startswith(":")}
    prior = defaultdict(list)
    reachable, work = set(), [0]
    while work:
        i = work.pop()
        if i in reachable:
            continue
        reachable.add(i)
        op = code[i].split()[0]
        if not op.startswith(("return", "throw", "goto")):
            prior[i+1].append(i)
            work.append(i+1)
        if op.startswith(("if-", "goto")):
            j = labels[code[i].split()[-1]]
            prior[j].append(i)
            work.append(j)

    def already_null(at, reg):
        pending = [(at, reg)]
        seen = set()
        found_null = False
        while pending:
            p, r = pending.pop()
            if (p, r) in seen:
                continue
            seen.add((p, r))
            if p == 0:
                return False
            assert prior[p]
            for j in prior[p]:
                origin = writes[j].get(r)
                if origin == "null":
                    found_null = True
                elif origin == "unknown":
                    return False
                else:
                    pending.append((j, r if origin is None else origin))
        return found_null

    for i, line in enumerate(code):
        if not line.startswith("if-ne "):
            continue
        assert line.startswith("if-ne v14, v2, ") and i in reachable
        label = int(code[i-1].split()[-1])
        j = i + 1
        known = []
        while code[j].startswith("const-null "):
            r = register(code[j].split()[-1])
            if already_null(j, r):
                known.append("v" + str(r))
            j += 1
        yield label, numbers[i+1], j-i-1, len(known), ",".join(known) or "-"


def inspect_plan(raw):
    method = None
    rows = set()
    for n, line in enumerate(raw.decode().split("\n") + ["method DONE"], 1):
        if line.startswith("method "):
            if method and method.startswith("__idricRecursiveGroup"):
                for row in scan(code, numbers):
                    rows.add((method, *row))
            method = line.split()[1]
            code, numbers = [], []
        elif line.startswith("  "):
            code.append(line.strip())
            numbers.append(n)
    return rows
