"""Replay the measurements on the archived bytecode with the pinned observer."""
from collections import defaultdict
from csv import DictReader
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
from statistics import median
import os
import shutil
import subprocess
import sys

ROOT = Path(__file__).resolve().parent
def require(condition, detail):
    if not condition:
        raise SystemExit(f"FAIL {detail}")


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


def rows(path):
    with Path(path).open() as stream:
        return list(DictReader(stream, delimiter="\t"))


def run(observer, program, args, receipt):
    result = subprocess.run([sys.executable, "-B", program, *args], cwd=ROOT,
                            env=dict(os.environ, PYTHONPATH=str(observer), PYTHONDONTWRITEBYTECODE="1"),
                            check=True, stdout=subprocess.PIPE)
    require(result.stdout == Path(receipt).read_bytes(), receipt)
    print(f"PASS {receipt}", flush=True)


def art():
    evidence = Path("hosted/closure-art")
    require(Path("hosted/integration-commit.txt").read_text().strip() ==
            "a15b70bf33ca4e706f9715271e612d1ba6667538", "tested commit")
    require(Path("hosted/sources/closure-frontend.txt").read_text().strip() ==
            "740bbf2b1d9e811fd00c719c3473eede17ceea3b", "frontend")
    require((evidence/"api.txt").read_text().strip()=="29", "ART SDK")
    require("closure_fields_ART\tPASS" in (evidence/"receipt.tsv").read_text(), "receipt")
    require("allocation_mode\tordinary_ART_per_pair" in (evidence/"receipt.tsv").read_text(), "allocation mode")
    identities = (evidence/"identities.sha256").read_text()
    groups = defaultdict(dict)
    expected = {(lane, extra, variant, mode) for lane in
                ("closure-dispatch", "closure-indexed", "closure-specialized")
                for extra in ("0","136")
                for variant in ("known","dynamic","repeated","specialized","direct")
                for mode in (("0",) if variant in ("known","specialized") else ("0","1"))}
    for filename in ("trace.tsv","generated.tsv","calls.tsv","decisions.tsv"):
        require((Path("hosted/sources/closure-cost")/filename).read_bytes() ==
                (Path("results/closure-cost")/filename).read_bytes(),filename)
    for entry in rows("hosted/sources/closure-cost/generated.tsv"):
        if entry["extra"] not in ("0","136"):
            continue
        name = f'{entry["lane"]}-{entry["extra"]}'
        require(digest(evidence/f"{name}-received.dex") == entry["sha256"] and
                entry["sha256"] in identities, name)
        require((evidence/f"{name}.smoke-exit").read_text().strip() == "0", name)
        smoke=(evidence/f"{name}.smoke").read_text()
        require("PASS checked closure fields on ART" in smoke and "sample\t" not in smoke, name)
        for item in ("0-known-0","1-dynamic-0","1-dynamic-1","2-repeated-0","2-repeated-1","3-specialized-0","4-direct-0","4-direct-1"):
            require((evidence/f"{name}-{item}.exit").read_text().strip()=="0", (name,item))
            samples=(evidence/f"{name}-{item}.samples").read_text().splitlines()
            _,v,m=item.split("-")
            observed=[t for t in samples if t.startswith("sample\t")]
            expected_lines=["sample\t"+"\t".join(t[k] for k in ("variant","mode","batch","process_bytes_before","process_bytes_after","process_bytes_delta"))
                            for t in rows(evidence/"allocations.tsv")
                            if (t["backend"],t["extra_targets"],t["variant"],t["mode"])==
                                (entry["lane"], entry["extra"], v, m)]
            require(observed==expected_lines and len(observed)==3,(name,item))

    for row in rows(evidence/"allocations.tsv"):
        key = tuple(row[k] for k in ("backend","extra_targets","variant","mode"))
        before, after, delta = [int(row["process_bytes_"+v]) for v in ("before","after","delta")]
        batch = int(row["batch"])
        require(row["calls"]=="2" and row["scalars_per_call"]=="32" and after-before==delta>0
                and batch not in groups[key], key)
        groups[key][batch]=delta
    require(set(groups)==expected, "ART coverage")
    for key, data in groups.items():
        require(set(data)=={1,2,3}, key)
        if key[2]=="known":
            print(*key[:3], "median bytes per batch", median(data.values()))
    print("PASS 144 ART counter records, six received files and receipts. ART was not rerun.")


def main():
    require(len(sys.argv) in (2,3), "supply observer directory and optional historical DEX")
    observer=Path(sys.argv[1]).resolve()
    old=Path(sys.argv[2]).resolve() if len(sys.argv)==3 else None
    os.chdir(ROOT)
    for manifest, base in (("SHA256SUMS", ROOT), ("observer.sha256", observer)):
        for line in Path(manifest).read_text().splitlines():
            sha, name = line.split("  ", 1)
            require(digest(base/name)==sha, name)
    print("PASS archive contents and observer digests", flush=True)
    sys.path.insert(0,str(observer))
    sys.dont_write_bytecode = True
    from build_cases import source, SIZES
    from verify_cost import verify, LANES
    with TemporaryDirectory() as scratch:
        temp=Path(scratch)
        for lane in LANES:
            for n in SIZES:
                loc=Path(lane)/str(n)
                (temp/loc).mkdir(parents=True)
                (temp/loc/"Field.idric").write_text(source(n))
                shutil.copyfile("results"/loc/"field.dex",temp/loc/"field.dex")
                if lane=="closure-dispatch":
                    require(digest(temp/loc/"field.dex")==digest(Path("final-base")/str(n)/"field.dex"),
                            "default changed")
        verify(temp)
        for table in ("generated.tsv","decisions.tsv","trace.tsv","calls.tsv"):
            require((temp/"closure-cost"/table).read_bytes() ==
                    (Path("results/closure-cost")/table).read_bytes(),table)
    run(observer, "boxing.py", [], "boxing.tsv")
    run(observer, "replay_checks.py", [], "replay-final.tsv")
    run(observer, "parser_matrix.py", ["--replay"], "parser-matrix.tsv")
    observations = {(x['program'],int(x['extra']),x['lane'],x['position'],x['axis'],int(x['n'])):x
                    for x in rows("parser-matrix.tsv")}
    pair_count=0
    for (program,extra,lane,position,axis,n), before in observations.items():
        if lane!="linear" or position!="before" or not extra or axis=="echo":
            continue
        after=observations[program,extra,lane,'after',axis,n]
        additional=extra*int(before['hits'])
        require(all(before[k]==after[k] for k in ('hits','copies','slots','new_instances'))
                and int(before['misses'])-int(after['misses'])==additional
                and int(before['instructions'])-int(after['instructions'])==6*additional,
                (program,extra,axis,n))
        pair_count+=1
    require(pair_count==180, "rank comparisons")
    print("PASS 180 paired rank observations")
    run(observer, "guard_checks.py", [], "guard-results.txt")
    body=rows("historical/560.tsv")
    require(len(body)==560 and sum(int(t["scalars"]) for t in body)==797040 and
            all(int(t["misses"])==137*int(t["scalars"]) and t["hits"]==t["scalars"]==t["copies"]
                for t in body), "historical totals")
    if old is not None:
        run(observer, observer/"historical.py", [old], "historical/560.tsv")
    else:
        print("PASS archived totals. Historical DEX execution skipped without optional input.")
    art()


if __name__ == "__main__":
    main()
