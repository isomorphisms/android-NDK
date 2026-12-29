"""Count integer boxing requests separately from DEX new-instance instructions."""
from collections import Counter
from csv import DictReader, writer
from pathlib import Path
import sys
from trace_dex import Dex, INT


class Observer(Dex):
    def _external(self, owner, method, words, stats):
        if owner == INT and method == "valueOf":
            self.boxes[words[0]] += 1
        return super()._external(owner, method, words, stats)


def main():
    report = writer(sys.stdout, delimiter="\t", lineterminator="\n")
    report.writerow("lane extra variant mode scalars boxing_invokes outside_minus128_to_127 values_with_counts".split())
    programs = {}
    with Path("results/closure-cost/trace.tsv").open() as stream:
        for row in DictReader(stream, delimiter="\t"):
            n,mode = int(row["scalars"]), int(row["mode"])
            variant = row["variant"]
            key = (row["lane"], row["extra"])
            if key not in programs:
                programs[key] = Observer(Path("results", *key, "field.dex"))
            dex=programs[key]
            dex.boxes=Counter()
            value,s=dex.run("field_"+variant, n, ("A𝄞BC"*(n//4+1))[:n], mode)
            if value != int(row["answer"]) or s.instructions != int(row["executed_instructions"]):
                raise ValueError(row)
            report.writerow([*key, variant, mode,n,sum(dex.boxes.values()),
                             sum(v for k,v in dex.boxes.items() if k < -128 or k > 127),
                             ",".join(f"{k}={v}" for k,v in sorted(dex.boxes.items())) or "-"])


if __name__ == "__main__":
    main()
