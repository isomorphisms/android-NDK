"""Summarize unzipped evidence from a pair of 2048 and 4096 MiB emulator jobs."""
from collections import Counter, defaultdict
import csv
import hashlib
from pathlib import Path
import re
import sys

from observe import baseline, limits, self_kill, validate


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def proc_data(path):
    data = defaultdict(lambda: defaultdict(list))
    samples = path.read_text().split("SAMPLE ")[1:]
    for block in samples:
        begin, end, pid, rc = block.splitlines()[0].split()
        proc = data[pid]
        for field, pattern in [
                ("available", r"^/proc/meminfo:MemAvailable:\s+(\d+)"),
                ("total", r"^/proc/meminfo:MemTotal:\s+(\d+)"),
                ("failcnt", r"^/dev/memcg/memory.failcnt:(\d+)"),
                ("oom", r"^/dev/memcg/memory.oom_control:oom_kill (\d+)")]:
            proc[field].extend(map(int, re.findall(pattern, block, re.M)))
        prefix = f"/proc/{pid}/"
        stat = re.search(rf"^{prefix}stat:{pid} \(.*?\) (.*)$", block, re.M)
        if stat:
            # Field 22. Process comm may contain whitespace.
            proc["ticks"].append(stat[1].split()[19])
            for field, pattern in [
                    ("hwm", r"status:VmHWM:\s+(\d+)"), ("adj", r"oom_score_adj:(-?\d+)"),
                    ("rss", r"status:VmRSS:\s+(\d+)")]:
                proc[field].extend(map(int, re.findall("^" + prefix + pattern, block, re.M)))
            for limit in ("address space", "resident set", "data size", "cpu time"):
                proc["limits"].extend(re.findall(
                    rf"^{prefix}limits:Max {limit}\s+(\S+\s+\S+)", block, re.M))
    return data


def probe(lines, row, checkpoints, drops, windows):
    # Snapshots are sequential counter reads. No atomicity assumed.
    stats = [line.split("\t") for line in lines
             if line.startswith(("batch\t", "requested\t", "start\t"))]
    start, *rest = stats
    require(start[0] == "start" and stats[-1][0] == "requested", "incomplete snapshots")
    previous = list(map(int, start[1:]))
    batches = 0
    used, native = [], []
    for i, s in enumerate(rest, start=1):
        t, gc, ms, alloc, freed, blocking, total, free, cap, heap = map(int, s[-10:])
        require(t >= previous[0] and int(start[-2]) == cap, "clock or heap limit changed")
        if s[0] == "batch":
            batches += 1
            used.append(total - free)
            native.append(heap)
            following = stats[i+1]
            dip = int(s[5]) <= int(s[4])
            if s[1] != "-1":
                windows[row[0], int(dip), int(int(following[-9]) > previous[1]),
                        int(int(following[-6]) > previous[4]), following[0]] += 1
            if dip and s[1] != "-1":
                drops.append([*row, batches, *s[1:3], s[4], s[5], previous[1], gc,
                              following[-9], previous[4], freed, following[-6]])
        else:
            checkpoints.append([*row, batches, previous[1], gc, previous[6]-previous[7],
                                total-free, previous[-1], heap, alloc, freed])
        previous = [t, gc, ms, alloc, freed, blocking, total, free, cap, heap]
    require(batches == 128, "short probe")
    return [cap, alloc-int(start[4]), freed-int(start[5]), gc-int(start[2]),
            max(used), total-free, max(native), heap]


def analyze(root, kind, output):
    plan = {"baseline": baseline, "limits": limits}[kind]
    attempts, probes, checkpoints, drops, exceptions, controls = [], [], [], [], [], []
    windows = Counter()
    for ram in (2048, 4096):
        folder = root / str(ram)
        manifest = (folder / "dex.sha256").read_bytes()
        require(manifest == Path(__file__).with_name("observers.sha256").read_bytes(), "DEX set changed")
        for line in manifest.decode().splitlines():
            digest, name = line.split()
            require(hashlib.sha256((folder/name).read_bytes()).hexdigest() == digest, name)
        processes = proc_data(folder / "monitor/samples.log")
        log = (folder / "monitor/logcat.log").read_text(errors="replace").splitlines()
        seen = set()
        with (folder / "runs.tsv").open() as f:
            for spec, r in zip(plan(), csv.DictReader(f, delimiter="\t"), strict=True):
                mode, lane, n, seq, collect, option = spec
                case, pid, status = r["case"], r["pid"], int(r["exit"])
                require(case == f"{mode}-{lane}-{n}" and pid not in seen, case)
                seen.add(pid)
                proc = processes[pid]
                require(len(set(proc["ticks"])) <= 1, "PID reuse")
                row = [ram, case, pid]
                lines = (folder / "raw" / (case + ".txt")).read_text().splitlines()
                require(lines[0] == "PID " + pid, case)
                count, bad, full = validate(lines, seq, collect, mode.startswith("strict"))
                require((count, bad) == (int(r["rows"]), int(r["nonpositive"])), case)
                cause = "-"
                if status:
                    stack = self_kill(log, pid)
                    require(status == 137 and mode.startswith("strict") and not full and stack
                            and r["state"] == "interrupted", "unexplained exit " + case)
                    exceptions.extend([[*row, s] for s in stack])
                    cause = "assertion_self_SIGKILL"
                else:
                    require(full and r["state"] == "complete", "unqualified run " + case)
                if mode.startswith("record"):
                    for s in lines:
                        if s.startswith("sample\t") and int(s.split("\t")[-1]) <= 0:
                            controls.append([*row, *s.split("\t")[1:]])
                cap_free = (all(x.split() == ["unlimited"]*2 for x in proc["limits"])
                            and len(proc["limits"]) >= 4)
                hwm = max(proc["hwm"], default="-")
                attempts.append([*row, status, count, bad, cause, hwm,
                                 min(proc["available"], default="-"), max(proc["oom"], default="-"),
                                 max(proc["failcnt"], default="-"), min(proc["adj"], default="-"),
                                 "yes" if cap_free else "unknown_or_limited"])
                if seq:
                    values = probe(lines, row, checkpoints, drops, windows)
                    if plan is limits:
                        require(values[0] == int(option.split("=")[1][:-1]) * 1024**2, case)
                    probes.append([*row, 0 if mode == "empty" else count*8, bad, *values, hwm])
        print(ram, len(seen), "PIDs. Guest total KiB", set(processes["0"]["total"]))
    output.mkdir()
    with (output / "gc_windows.tsv").open("x") as f:
        table = csv.writer(f, delimiter="\t", lineterminator="\n")
        table.writerow("ram_mib nonpositive gc_increased freed_increased next_snapshot intervals".split())
        for key, value in sorted(windows.items()):
            table.writerow([*key, value])
    def save(name, header, records):
        with (output / (name + ".tsv")).open("x") as f:
            w = csv.writer(f, delimiter="\t", lineterminator="\n")
            w.writerow(("ram_mib case pid " + header).split())
            w.writerows(records)
    save("launches", "exit rows nonpositive cause sampled_VmHWM_kib min_guest_available_kib "
         "max_memcg_oom_kill max_memcg_failcnt min_oom_score_adj checked_rlimits_unlimited", attempts)
    save("probes", "checked_calls nonpositive cap_bytes allocated_delta freed_delta gc_delta "
         "max_sampled_managed_used final_managed_used max_sampled_native final_native sampled_VmHWM_kib", probes)
    save("checkpoints", "batches gc_before gc_after used_before used_after native_before "
         "native_after allocated_after freed_after", checkpoints)
    save("dips", "batch_number variant selector before after gc_previous gc_now gc_next "
         "freed_previous freed_now freed_next", drops)
    save("assertions", "logcat", exceptions)
    save("counterexamples", "export selector batch before after delta", controls)


if __name__ == "__main__":
    analyze(Path(sys.argv[1]), sys.argv[2], Path(sys.argv[3]))
