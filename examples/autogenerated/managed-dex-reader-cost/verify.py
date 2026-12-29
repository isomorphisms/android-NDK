"""Check the retained measurements and reproduce the static tables offline."""
from collections import defaultdict
from pathlib import Path
from statistics import median
from hashlib import sha256
import csv
import gzip
import audit
import clears
import origins
import sys

root = Path(__file__).resolve().parent
if not __debug__:
    sys.exit("Run this verifier without -O")

def records(name):
    with (root / name).open(encoding="utf-8") as src:
        return list(csv.DictReader(src, delimiter="\t"))

def digest(path):
    return sha256(path.read_bytes()).hexdigest()

def sample(values):
    return [median(values), min(values), max(values)]

for entry in (root / "SHA256SUMS").read_text().splitlines():
    expected, path = entry.split("  ", 1)
    name = (root / path).resolve()
    assert root in name.parents and digest(name) == expected, path

aggregates = defaultdict(list)
for series, file, count in (("reader", "reader.tsv", 375), ("plain-text", "plain.tsv", 208),
                            ("stages", "stages.tsv", 480)):
    dataset = records(file)
    assert len(dataset) == count
    for r in dataset:
        p = root / "inputs" / r["input"]
        assert root in p.resolve().parents
        assert digest(p) == r["input_sha256"]
        assert digest(p.with_suffix(".out")) == r["checked_reply_sha256"]
        subset = "first" if r["repeat_from_zero"] == "0" else "subsequent"
        key = (series, r["variant"], r["input"], subset)
        aggregates[key].append((int(r["elapsed_ns"]), int(r["art_allocated_delta_B"])))

for row in records("summary.tsv"):
    key = tuple(row[k] for k in ("series", "variant", "input", "repeats"))
    pairs = aggregates.pop(key)
    times, allocated = zip(*pairs)
    assert len(pairs) == int(row["n"])
    assert sample(times) == [float(row[x + "_ns"]) for x in ("median", "min", "max")]
    assert sample(allocated) == [float(row[x + "_allocated_B"]) for x in ("median", "min", "max")]
assert not aggregates
print("PASS 1,063 host observations and 222 summaries")

audit.controls()
clears.controls()
resumes, others = [], []
clear_rows = []
baseline_live = None
android = root / "android10"
device = (android / "device-sorted.sha256").read_text()
for rec in records("identity.tsv"):
    v = rec["variant"]
    assert digest(root / "controls" / "reader.checked.anf") == rec["checked_anf_sha256"]
    raw = gzip.decompress((root / "plans" / (v + ".plan.gz")).read_bytes())
    assert sha256(raw).hexdigest() == rec["plan_sha256"]
    sites, gets = audit.audit(raw)
    live = {(s[0], s[2]): frozenset(s[7].split(",")) if s[5] else frozenset() for s in sites}
    assert all(len(live[s[0], s[2]]) == s[5] for s in sites)
    if v == "pin":
        baseline_live = live
        assert sorted(map(len, live.values())) == [0] + [1]*24 + [2]*6 + [4]*3
    assert live == baseline_live, (v, "changed live register identities")
    if v in ("frames", "combined"):
        assert all(s[4] == s[5] for s in sites)
    cleared = clears.inspect_plan(raw, sites)
    assert origins.inspect_plan(raw) == set(cleared), (v, "null origin disagreement")
    clear_rows.extend([[v] + list(map(str, row)) for row in cleared])
    print(v, "clears before restore", sum(s[3] for s in cleared), "already null", sum(s[4] for s in cleared))
    resumes.extend([[v] + list(map(str, row)) for row in sites])
    others.extend([[v] + list(map(str, row)) for row in gets])
    if v in ("pin", "combined"):
        assert rec["DEX_sha256"] in device
        for suffix in ("", "-runner", "-fields"):
            assert (android / (v + suffix + ".status")).read_text().strip() == "0"
        lines = (android / (v + ".tsv")).read_text().splitlines()
        assert [s.split()[0] for s in lines] == ["small.in"]*2 + ["chart.in"]*2 + ["large.in"]*2
    print(v, "sites", len(sites), "slots", sum(s[4] for s in sites), "read", sum(s[5] for s in sites))

for inp in ["actual-1/restore-001", "actual-1/open-002", "actual-560/restore-001"]:
    for ext in (".in", ".out"):
        assert digest(root / "inputs" / (inp+ext)) in device
assert resumes == [list(x.values()) for x in records("resumes.tsv")]
assert clear_rows == [list(x.values()) for x in records("clears.tsv")]
assert others == [list(x.values()) for x in records("other-gets.tsv")]
print("PASS five plan audits and Android 10 identities, observations and return codes")
