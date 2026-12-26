"""Produce checked direct-DEX cases with identical field code at every size."""
from hashlib import sha256
from pathlib import Path
import subprocess
import sys

HERE = Path(__file__).resolve().parent
SIZES = (0, 8, 32, 136)
STEPS = {
    "known": "known_step scalar state",
    "dynamic": "dynamic_step mode scalar state",
    "repeated": "repeat_step mode scalar state",
    "specialized": "apply_known scalar state",
    "direct": "direct_step mode scalar state",
}


def other(index):
    # Distinct formulas, targets and exported entry points. Never called by walk.
    return f"""z_extra{index} : Int32 → Int32 → Int32
z_extra{index} captured value = captured + value × {index + 2}

%export "dex:other_{index}"
other_command{index} : Int32 → Int32 → Int32
other_command{index} captured value = apply_once (z_extra{index} captured) value
"""


def source(count):
    template = (HERE / "Field.idric").read_text()
    return (template
            .replace("-- OTHER_COMMANDS", "\n".join(other(i) for i in range(count))))


def build(driver, dexdump, output, extra=()):
    output.mkdir()
    for count in SIZES:
        step = output / str(count)
        step.mkdir()
        module = step / "Field.idric"
        module.write_text(source(count))
        command = [driver, "--cg", "dex", "--directive", "managed-exports", *extra,
                   "--source-dir", step, "--build-dir", step / "build",
                   "--output-dir", step, "--dumpanf", step / "source.anf",
                   module, "-o", "field"]
        with (step / "compiler.txt").open("w") as log:
            status = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT)
        if status.returncode:
            print((step / "compiler.txt").read_text(), flush=True)
            status.check_returncode()
        dex = step / "field.dex"
        subprocess.run([dexdump, "-c", dex], check=True)
        with (step / "disassembly.txt").open("w") as out:
            subprocess.run([dexdump, "-d", dex], stdout=out, check=True)
        print(count, sha256(dex.read_bytes()).hexdigest(), flush=True)


if __name__ == "__main__":
    build(*map(Path, sys.argv[1:4]), sys.argv[4:])
