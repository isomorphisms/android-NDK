"""Parser and attribution controls. No Android device required."""
from pathlib import Path
import unittest

from observe import SCHEDULE, NAMES, self_kill, validate


class EvidenceTest(unittest.TestCase):
    def test_same_pid_and_reason(self):
        log = (Path(__file__).parent / "baseline/assertions.tsv").read_text().splitlines()
        first = [line.split("\t", 3)[3].strip('"') for line in log[1:6]]
        self.assertEqual(len(self_kill(first, 3801)), 5)
        self.assertFalse(self_kill(first[:-1], 3801))
        for edit in [("3801 SIG", "3901 SIG"), ("SIG: 9", "SIG: 6"),
                     ("Non-increasing ART allocation counter", "wrong value"),
                     ("3801  3801 I", "3901  3901 I")]:
            self.assertFalse(self_kill([s.replace(*edit) for s in first], 3801))

    def test_prefix_is_not_completion(self):
        lines = []
        for code in SCHEDULE:
            name, mode = divmod(int(code), 2)
            for batch in (1, 2, 3):
                lines.append(f"sample\t{NAMES[name]}\t{mode}\t{batch}\t234\t236\t2")
        lines.append("PASS checked closure fields on ART")
        self.assertEqual(validate(lines, "", False, True), (24, 0, True))
        self.assertEqual(validate(lines[:4], "", False, True), (4, 0, False))
        with self.assertRaises(ValueError):
            validate([lines[0], *lines], "", False, True)
        for after, change in [(232, -2), (234, 0)]:
            lines[0] = f"sample\tknown\t0\t1\t234\t{after}\t{change}"
            self.assertEqual(validate(lines, "", False, False), (24, 1, True))
            with self.assertRaises(ValueError):
                validate(lines, "", False, True)


if __name__ == "__main__":
    unittest.main()
