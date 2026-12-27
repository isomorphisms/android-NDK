"""Count DEX library calls. Neither returned objects nor allocations inside the VM."""
from collections import Counter
import csv
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "closure-dispatch"))
from trace_dex import BIG, INT, NODE, Dex


class Calls(Dex):
    def _external(self, owner, method, words, stats):
        self.external[owner, method] += 1
        return super()._external(owner, method, words, stats)


def count(root):
    table = csv.writer(sys.stdout, delimiter="\t", lineterminator="\n")
    names = ["<init>", "valueOf", "longValue", "shiftLeft", "shiftRight"]
    table.writerow(["lane", "source", "instructions", "new_instance", "array_lists",
                    *("BigInteger." + name for name in names), "Integer.valueOf"])
    for lane in ["dispatch", "indexed", "specialized"]:
        dex = Calls(root / f"closure-{lane}-136.dex")
        for name in ["known", "dynamic", "repeated", "specialized", "direct"]:
            dex.external = Counter()
            result, s = dex.run("field_" + name, 32, "A𝄞BC" * 8, 0)
            if result != 1491436433:
                raise ValueError((lane, name, result))
            table.writerow([lane, name, s.instructions, s.allocations, s.allocations_by_type[NODE],
                            *(dex.external[BIG, n] for n in names), dex.external[INT, "valueOf"]])


if __name__ == "__main__":
    count(Path(sys.argv[1]))
