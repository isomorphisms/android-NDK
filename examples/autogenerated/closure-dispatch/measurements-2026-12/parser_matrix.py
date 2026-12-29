"""Additional real parser controls. Uses the checked-out observer and fixture generator."""
from concurrent.futures import ProcessPoolExecutor
from csv import writer
from hashlib import sha256
from pathlib import Path
import subprocess
import sys

from build_cases import other
from trace_dex import Dex, APPLY

SHAPES = {"november": "author-november", "accumulator": "author-adapted",
          "inner-case": "author-inner-case", "outer-case": "author-outer-case",
          "baseline": "author-baseline"}
SIZES = (0, 8, 32, 136)


def run(job):
    program, extra, lane, position, driver, dump, root = job
    mod = (Path(SHAPES[program]) / "Replay.idric").read_text()
    # Put every nuisance closure in a separate export in this same module.
    helper = """apply_once : (Int32 → Int32) → Int32 → Int32
apply_once operation state = operation state

"""
    text = mod.replace("main : IO ()", helper + "\n".join(other(i).replace("other_command", "z_command" if position == "before" else "a_command") for i in range(extra))
                       + "\nmain : IO ()")
    directory = root / program / lane / position / str(extra)
    if driver is not None:
        directory.mkdir(parents=True)
    source = directory / "Replay.idric"
    if driver is None:
        if source.read_text() != text:
            raise ValueError("replay source mismatch")
        return measure(program, extra, lane, position, directory / "candidate.dex")
    source.write_text(text)
    flags = [] if lane == "linear" else ["--directive", "experimental-indexed-closures"]
    with (directory / "compile.log").open("w") as log:
        subprocess.run([driver, "--cg", "dex", "--directive", "managed-exports", *flags,
                        "--source-dir", directory, "--build-dir", directory / "build",
                        "--output-dir", directory, source, "-o", "candidate"],
                       stdout=log, stderr=subprocess.STDOUT, check=True)
    candidate = directory / "candidate.dex"
    subprocess.run([dump, "-c", candidate], check=True, stdout=subprocess.DEVNULL,
                   stderr=subprocess.STDOUT)
    return measure(program, extra, lane, position, candidate)


def measure(program, extra, lane, position, candidate):
    dex = Dex(candidate)
    others = set()
    for i in range(extra):
        val, s = dex.run(f"other_{i}", 5, 7)
        if val != 5 + 7 * (i + 2) or sum(s.targets.values()) != 1:
            raise ValueError("nuisance command failed")
        others.update(s.targets)
    if len(others) != extra:
        raise ValueError("merged nuisance commands")
    if dex.run("probe", "!")[0] != "ok":
        raise ValueError("replay tests failed")
    rows = []
    for n in (1, 8, 32, 128):
        body = ("A𝄞BC" * n)[:n]
        for axis, value, expected in [
                ("long", f"*1:{n}:" + body, "1"),
                ("short", f"*{n}:" + "1:x" * n, "1"),
                ("truncated", f"*1:{n + 1}:" + body, "0"),
                ("echo", f"{n}:" + body + "1:X", f"1{n}:" + body + "1:X")]:
            got, s = dex.run("probe", value)
            if got != expected or not others.isdisjoint(s.targets):
                raise ValueError((program, axis, n, got, expected))
            if lane == "linear":
                for target in s.matched:
                    preceding = len(others.intersection(dex.order[:dex.order.index(target)]))
                    if axis != "echo" and preceding != (extra if position == "before" else 0):
                        raise ValueError(("unexpected rank", program, extra, position, target, preceding))
            elif s.tested:
                raise ValueError("indexed name tests")
            rows.append([program, extra, lane, position, axis, n, s.matches, s.misses,
                         s.copies, s.copied_slots, s.allocations, s.switches,
                         s.executed[APPLY], s.instructions, dex.generated,
                         sha256(candidate.read_bytes()).hexdigest()])
    return rows


if __name__ == "__main__":
    if sys.argv[1:] == ["--replay"]:
        driver, dump, root = None, None, Path("replay-ordered")
    else:
        driver, dump, root = map(lambda p: Path(p).resolve(), sys.argv[1:])
    output = writer(sys.stdout, delimiter="\t", lineterminator="\n")
    output.writerow("program extra lane position axis n hits misses copies slots new_instances switches "
                    "apply_instructions instructions generated dex_sha256".split())
    jobs = [(program, extra, lane, position, driver, dump, root) for extra in SIZES
            for program in SHAPES for lane in ("linear", "indexed")
            for position in (("before", "after") if extra and lane == "linear" else ("before",))]
    with ProcessPoolExecutor(max_workers=3) as pool:
        for rows in pool.map(run, jobs):
            output.writerows(rows)
            sys.stdout.flush()
