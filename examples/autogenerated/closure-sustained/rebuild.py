"""Reassemble pinned DEX inputs from a canonical build after Actions archive expiry."""
import hashlib
from pathlib import Path
import re
import sys

from observe import HERE, assemble, verify


def rebuild(build, original, output):
    hashes = {name: sha for sha, name in (line.split() for line in
              (HERE / "observers.sha256").read_text().splitlines())}
    jar = build / "oracles/smali.jar"
    verify(jar.read_bytes(), "32fa0e88a6c397b3922201adf5f3e534fbaed5a663c71d0c558c3ddce0af844a")
    source = verify(original.read_bytes(),
                    "6dfe87aea73eceae8dccb50fb161e2433a648e4a98ad5153ab81c7b4af909716").decode()
    output.mkdir()
    for name, sha in hashes.items():
        if name.startswith("closure-"):
            lane, n = name[:-4].rsplit("-", 1)
            data = build / "sources" / lane / n / "field.dex"
            (output / name).write_bytes(verify(data.read_bytes(), sha))
    for n in (0, 136):
        code = source if n else re.sub(r"(?ms)^ *# BEGIN EXTRA.*?# END EXTRA\n", "", source)
        assemble(output, jar, f"strict-{n}", code)
        assemble(output, jar, f"record-{n}", code.replace("if-gtz v7, :record", "goto :record"))
    assemble(output, jar, "probe", source.split("# Fixed 32 scalars.")[0] +
             (HERE / "Probe.smali").read_text())
    with (output / "dex.sha256").open("x") as manifest:
        for name, sha in sorted(hashes.items()):
            data = verify((output / name).read_bytes(), sha)
            print(hashlib.sha256(data).hexdigest(), name, file=manifest)


if __name__ == "__main__":
    rebuild(*map(Path, sys.argv[1:]))
