"""Execute the three blinded replay builds in the host DEX interpreter."""
from trace_dex import Dex, APPLY
from csv import writer
from random import Random
import sys


def probes():
    yield "!", "ok"
    for n in (1, 4, 16, 64):
        yield f"*{n}:" + "1:x" * n, "1"
        yield f"*{n}:" + "1:x" * n + "z", "0"
        yield f"*{n}:" + "1:x" * (n - 1) + "2:x", "0"
    random = Random(434)
    for _ in range(80):
        text = "".join(random.choices("aé𝄞b:\r\n🎵", k=random.randint(0, 24)))
        n = random.randint(0, len(text) + 4)
        yield f"00{n}:{text}", ("0" if n > len(text) else f"1{n}:{text}")


def main():
    out = writer(sys.stdout, delimiter="\t", lineterminator="\n")
    out.writerow("program varied count instructions apply_instructions matches misses copies new_instances".split())
    for build in ("baseline", "november", "one", "inner-case", "outer-case", "indexed", "specialized"):
        dex = Dex("replay-" + build + "/candidate.dex")
        for case, expected in probes():
            got, stats = dex.run("probe", case)
            if got != expected:
                raise ValueError((build, case, expected, got))
        for n in (1, 4, 16, 32, 64, 128):
            for axis, text in [("fields", f"*{n}:" + "1:x" * n), ("scalars", f"*1:{n}:" + "x" * n)]:
                value, s = dex.run("probe", text)
                if value != "1":
                    raise ValueError((build, text, value))
                out.writerow([build, axis, n, s.instructions, s.executed[APPLY],
                              s.matches, s.misses, s.copies, s.allocations])


if __name__ == "__main__":
    main()
