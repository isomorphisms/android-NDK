"""Out-of-process measurements. Only use on a dedicated test emulator."""
import re
import subprocess
import threading
import time
from pathlib import Path


class Monitor:
    """One independent logcat reader and at most one outstanding /proc probe.

    pid() requests an immediate sample without blocking the observer. Short
    processes can escape sampling. Match pid AND /proc/<pid>/stat start time.
    A missing file or a read error is unknown, never a zero counter.
    """
    def __init__(self, adb, root):
        self.adb = adb
        self.path = root / "monitor"
        self.path.mkdir()
        self.active = 0
        self.wake = threading.Event()
        self.stopping = threading.Event()
        self.stream = None
        self.groups = []

    def _guest(self, *args):
        try:
            r = subprocess.run(self.adb + ["shell", "-T", *args], timeout=4,
                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
            return r.returncode, r.stdout.decode(errors="replace")
        except (OSError, subprocess.TimeoutExpired) as e:
            return "ERROR", str(e)

    @staticmethod
    def _host(out):
        files = ["/proc/meminfo", "/proc/self/cgroup", "/proc/pressure/memory"]
        for name in ["memory.events", "memory.max", "memory.current", "memory.peak"]:
            files.append("/sys/fs/cgroup/" + name)
        for file in files:
            try:
                value = Path(file).read_text()
            except OSError as e:
                value = str(e)
            print("HOST", file, value.rstrip(), file=out)

    def _sample(self, pid, host):
        files = ["/proc/uptime", "/proc/meminfo", "/proc/vmstat", "/proc/pressure/memory"]
        if pid:
            files += [f"/proc/{pid}/{item}" for item in
                      ("stat", "status", "limits", "oom_score", "oom_score_adj", "cgroup")]
        # Android 10 normally exposes v1 memory controls under /dev/memcg.
        # Read the PID's previously observed path on subsequent samples.
        for base in ["/dev/memcg"] + [p for number, p in self.groups if number == pid]:
            files += [f"{base}/memory.{item}" for item in
                      ("limit_in_bytes", "usage_in_bytes", "max_usage_in_bytes",
                       "failcnt", "oom_control")]
        begin = time.time_ns()
        rc, data = self._guest("grep", "-H", "^", *files)
        end = time.time_ns()
        self.groups = []
        for group in re.findall(rf"^/proc/{pid}/cgroup:\d+:memory:(/[a-zA-Z0-9_/-]+)$", data, re.M):
            self.groups.append((pid, "/dev/memcg" + group.rstrip("/")))
        # grep can return 2 for one denied file while still providing the rest.
        with (self.path / "samples.log").open("a") as out:
            print("SAMPLE", begin, end, pid, rc, file=out)
            print(data.rstrip(), file=out)
            if host:
                self._host(out)

    def _poll(self):
        host_at = 0
        while not self.stopping.is_set():
            self.wake.wait(0.35)
            self.wake.clear()
            if self.stopping.is_set():
                break
            host = time.monotonic() >= host_at
            if host:
                host_at = time.monotonic() + 1
            self._sample(self.active, host)

    def _event(self, action, detail):
        with (self.path / "events.tsv").open("a") as out:
            print(time.time_ns(), action, self.active, detail, sep="\t", file=out)

    def pid(self, number):
        self.active = int(number)
        self._event("pid", "-")
        self.wake.set()

    def finish(self, label):
        self._event("finished", label)
        self.active = 0

    def _kernel(self, phase):
        rc, data = self._guest("dmesg")
        (self.path / f"dmesg-{phase}.log").write_text(f"exit {rc}\n{data}")

    def __enter__(self):
        (self.path / "events.tsv").write_text("host_epoch_ns\taction\tpid\tdetail\n")
        with (self.path / "logcat.log").open("wb") as log:
            try:
                self.stream = subprocess.Popen(self.adb + ["logcat", "-b", "all", "-v", "epoch"],
                                               stdout=log, stderr=subprocess.STDOUT)
            except OSError as e:
                self._event("logcat-error", str(e))
        self._kernel("before")
        self._sample(0, True)
        self.thread = threading.Thread(target=self._poll, daemon=True)
        self.thread.start()
        return self

    def __exit__(self, *_):
        self.stopping.set()
        self.wake.set()
        self.thread.join()
        try:
            self._sample(0, True)
            self._kernel("after")
        finally:
            if self.stream is not None:
                rc = self.stream.poll()
                if rc is None:
                    self.stream.terminate()
                    try:
                        self.stream.wait(timeout=3)
                    except subprocess.TimeoutExpired:
                        self.stream.kill()
                        self.stream.wait()
                self._event("logcat", "stopped-by-monitor" if rc is None else f"early-exit {rc}")
