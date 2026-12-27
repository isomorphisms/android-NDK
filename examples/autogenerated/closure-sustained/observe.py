"""Replay archived ART observers and vary the observer, workload and heap independently."""
import csv
import hashlib
import os
import re
from pathlib import Path
import subprocess
import sys
import threading
import time
import zipfile

from monitor import Monitor

HERE = Path(__file__).resolve().parent
ARCHIVE = "9ed717f81353f59358a6b8c6befbe7615674b7275598cf4885e97f8853005ca7"
SCHEDULE = "02345689"
NAMES = ["known", "dynamic", "repeated", "specialized", "direct"]
CASES = [(lane, n) for n in (0, 136) for lane in ("dispatch", "indexed", "specialized")]


def verify(data, digest):
    if hashlib.sha256(data).hexdigest() != digest:
        raise ValueError("SHA-256 mismatch for " + digest)
    return data


def prepare(archive, root):
    root.mkdir()
    verify(archive.read_bytes(), ARCHIVE)
    with zipfile.ZipFile(archive) as src:
        jar = root / "smali.jar"
        jar.write_bytes(verify(src.read("oracles/smali.jar"),
                               "32fa0e88a6c397b3922201adf5f3e534fbaed5a663c71d0c558c3ddce0af844a"))
        manifest = HERE.parent / "closure-dispatch/generated.tsv"
        with manifest.open() as f:
            for r in csv.DictReader(f, delimiter="\t"):
                lane, n = r["lane"], r["extra"]
                data = verify(src.read(f"sources/{lane}/{n}/field.dex"), r["sha256"])
                if n in ("0", "136"):
                    (root / f"{lane}-{n}.dex").write_bytes(data)
        for n, name in [(0, "zero"), (136, "large")]:
            original = src.read(f"closure-art/{name}.smali").decode()
            marker = "    if-gtz v7, :record"
            if original.count(marker) != 1:
                raise ValueError("unexpected instrument")
            for mode, code in [("strict", original),
                               ("record", original.replace(marker, "    goto :record"))]:
                assemble(root, jar, f"{mode}-{n}", code)
            if (root / f"strict-{n}.dex").read_bytes() != src.read(f"closure-art/{name}.dex"):
                raise ValueError("historical observer did not reproduce")
        prefix = original.split("# Fixed 32 scalars.")[0]
        assemble(root, jar, "probe", prefix + (HERE / "Probe.smali").read_text())
    with (root / "dex.sha256").open("w") as f:
        for p in sorted(root.glob("*.dex")):
            print(hashlib.sha256(p.read_bytes()).hexdigest(), p.name, file=f)


def assemble(root, jar, name, code):
    path = root / (name + ".smali")
    path.write_text(code)
    dex = path.with_suffix(".dex")
    subprocess.run(["java", "-jar", jar, "assemble", path, "-o", dex], check=True)
    if not dex.read_bytes().startswith(b"dex\n"):
        raise ValueError("observer assembly failed")


def validate(lines, schedule, collect, strict):
    rows = [s.split("\t") for s in lines if s.startswith(("batch\t", "sample\t"))]
    order, bad = [], 0
    if schedule:
        expected = [(*divmod(int(d), 2), b) if d != "X" else (-1, 0, b)
                    for d in schedule * 4 for b in range(4)]
        for row in rows:
            if len(row) != 17 or row[0] != "batch" or row[6] != "stats":
                raise ValueError("batch schema")
            order.append(tuple(map(int, row[1:4])))
            bad += int(row[5]) <= int(row[4])
        events = [s.split("\t") for s in lines if s.startswith(("start\t", "requested\t"))]
        complete = (lines.count("done") == 1 and len(events) == (5 if collect else 2)
                    and all(len(e) == 11 for e in events) and events[0][0] == "start"
                    and all(e[0] == "requested" for e in events[1:]))
    else:
        expected = [(*divmod(int(d), 2), b) for d in SCHEDULE for b in (1, 2, 3)]
        for row in rows:
            if len(row) != 7 or row[0] != "sample" or int(row[5])-int(row[4]) != int(row[6]):
                raise ValueError("sample schema")
            order.append((NAMES.index(row[1]), int(row[2]), int(row[3])))
            bad += int(row[6]) <= 0
        complete = lines.count("PASS checked closure fields on ART") == 1
    if order != expected[:len(rows)] or (strict and bad):
        raise ValueError("wrong sequence or strict assertion bypassed")
    return len(rows), bad, complete and order == expected


def baseline():
    # Exact observer vs the single branch edit. Balance which goes first.
    for rep in range(4):
        modes = ["strict", "record"][::(-1 if rep % 2 else 1)]
        for lane, n in CASES[::(-1 if rep % 2 else 1)]:
            for mode in modes:
                yield f"{mode}{rep}", lane, n, "", False, ""
    # Separate observer-only control, 1024 checked calls per full probe process.
    yield "empty", "indexed", 136, "X"*8, False, ""
    for name, seq, collect, limit in [
            ("natural", SCHEDULE, False, ""), ("collect", SCHEDULE, True, ""),
            ("reverse", SCHEDULE[::-1], False, ""), ("small", SCHEDULE, False, "-Xmx64m"),
            ("known", "0"*8, False, ""), ("repeated", "4"*8, False, ""),
            ("direct", "8"*8, False, "")]:
        for lane, n in CASES:
            if n or name in ("natural", "collect"):
                yield name, lane, n, seq, collect, limit


def limits():
    # A requested Xmx was ineffective in the baseline. Verify the ART growth limit.
    for megabytes in (64, 256):
        limit = f"-XX:HeapGrowthLimit={megabytes}m"
        for rep in range(2):
            for lane, n in CASES[::(-1 if rep else 1)]:
                for mode in ["strict", "record"][::(-1 if rep else 1)]:
                    yield f"{mode}{megabytes}_{rep}", lane, n, "", False, limit
        for lane, n in CASES:
            for mode, seq, collect in [("natural", SCHEDULE, False),
                                       ("collect", SCHEDULE, True),
                                       ("repeated", "4"*8, False)]:
                if n or mode == "natural":
                    yield f"{mode}{megabytes}", lane, n, seq, collect, limit


def self_kill(log, pid):
    # Require the managed stack and the self-directed SIGKILL from the same PID.
    match = re.compile(rf"^\s*\d+\.\d+\s+{pid}\s+{pid}\s+")
    lines = [line for line in log if match.match(line)]
    evidence = ["Calling main entry acceptance.FieldObserver", "FATAL EXCEPTION: main",
                "java.lang.AssertionError: Non-increasing ART allocation counter",
                "at acceptance.FieldObserver.samples(", f"Sending signal. PID: {pid} SIG: 9"]
    found = []
    for line in lines:
        if evidence[len(found)] in line:
            found.append(line.strip())
            if len(found) == len(evidence):
                return found
    return []


def run(adb, root, plans):
    def command(*args):
        return subprocess.check_output(adb + list(args), timeout=25)
    props = {}
    for key in ["ro.kernel.qemu", "ro.product.cpu.abi", "ro.build.version.sdk", "ro.build.fingerprint",
                "dalvik.vm.heapsize", "dalvik.vm.heapgrowthlimit", "dalvik.vm.usejit"]:
        props[key] = command("shell", "getprop", key).decode().strip()
    if list(props.values())[:3] != ["1", "x86_64", "29"]:
        raise RuntimeError("dedicated Android 10 x86_64 emulator required")
    (root / "device.tsv").write_text("".join(f"{k}\t{v}\n" for k, v in props.items()))
    remote = "/data/local/tmp/sustained-" + str(time.time_ns())
    command("shell", "mkdir", remote)
    for path in sorted(root.glob("*.dex")):
        target = remote + "/" + path.name
        command("push", str(path), target)
        if command("exec-out", "cat", target) != path.read_bytes():
            raise ValueError("remote DEX mismatch")
    raw = root / "raw"
    raw.mkdir()
    failures, interrupted = [], {}
    with Monitor(adb, root) as mon, (root / "runs.tsv").open("x", buffering=1) as out:
        print("case\tpid\tstart_ns\tend_ns\texit\trows\tnonpositive\tstate", file=out)
        for mode, lane, n, seq, collect, limit in plans():
            label = f"{mode}-{lane}-{n}"
            observer = "probe" if seq else ("strict" if mode.startswith("strict") else "record") + f"-{n}"
            args = f" {seq} {int(collect)}" if seq else ""
            # exec keeps the printed shell PID. No timeout wrapping inside the guest.
            launch = (f"echo PID $$; CLASSPATH={remote}/closure-{lane}-{n}.dex:{remote}/{observer}.dex "
                      f"exec app_process {limit} /system/bin acceptance.FieldObserver{args}")
            start = time.time_ns()
            child = subprocess.Popen(adb + ["shell", "-T", launch], stdout=subprocess.PIPE,
                                     stderr=subprocess.STDOUT)
            timer = threading.Timer(90, child.kill)
            timer.start()
            pid = 0
            try:
                with (raw / (label + ".txt")).open("xb", buffering=0) as f:
                    for line in child.stdout:
                        f.write(line)
                        if line.startswith(b"PID "):
                            pid = int(line.split()[1])
                            mon.pid(pid)
                status = child.wait()
            finally:
                timer.cancel()
                mon.finish(label)
            lines = (raw / (label + ".txt")).read_text(errors="replace").splitlines()
            try:
                rows, bad, full = validate(lines, seq, collect, mode.startswith("strict"))
                state = "complete" if full and status == 0 and pid else "interrupted"
            except ValueError as e:
                rows, bad, state = "-", "-", "invalid"
                print(label, e)
            record = [label, pid, start, time.time_ns(), status, rows, bad, state]
            print(*record, sep="\t", file=out)
            print(*record, sep="\t", flush=True)
            if state == "complete" and seq and plans is limits:
                maximum = {int(s.split("\t")[-2]) for s in lines
                           if s.startswith(("batch\t", "start\t", "requested\t"))}
                if maximum != {int(limit.split("=")[1][:-1]) * 1024**2}:
                    print("Ineffective limit", limit, maximum, label, flush=True)
                    failures.append(label)
            if state != "complete":
                # A 137 from the old observer is an outcome, never a successful field run.
                if mode.startswith("strict") and status == 137 and state == "interrupted" and pid:
                    interrupted[label] = pid
                else:
                    failures.append(label)
                if status < 0:
                    raise RuntimeError("host adb killed, stop to avoid overlapping targets")
        time.sleep(1)
    log = (root / "monitor/logcat.log").read_text(errors="replace").splitlines()
    for label, pid in interrupted.items():
        if not self_kill(log, pid):
            failures.append(label)
    if failures:
        raise RuntimeError("incomplete controls or probes: " + ", ".join(failures))


if __name__ == "__main__":
    root = Path(sys.argv[2]).resolve()
    if sys.argv[1] == "prepare":
        prepare(Path(sys.argv[3]), root)
    elif sys.argv[1] in ("run", "limits"):
        run([os.environ["ANDROID_HOME"] + "/platform-tools/adb", "-s", "emulator-5554"], root,
            limits if sys.argv[1] == "limits" else baseline)
    else:
        raise SystemExit("prepare EVIDENCE ARCHIVE | run EVIDENCE | limits EVIDENCE")
