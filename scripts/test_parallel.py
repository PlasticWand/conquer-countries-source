"""The full Lune suite, one process per spec file (the slow ones in parts),
several at a time, slowest first.

    python scripts/test_parallel.py [workers] [name part ...]

Same cases as `lune run tests/run`; only the wall time differs. Specs are
independent (each run builds its own harness). A new one starts only while
enough memory is free, so a busy laptop runs fewer at once.
"""
import ctypes
import re
import subprocess
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LUNE = Path.home() / ".luau-tools" / "lune.exe"
MIN_FREE_MB = 900
# Slow specs whose cases don't depend on each other: how many parts each runs in.
PARTS = {"OfNations": 12, "OfAttackScenarios": 4, "OfStructures": 3, "OfBoosts": 3, "OfRunner": 2}
SLOW = ["OfNations", "OfHumanProtection", "OfNationsSmoke", "OfAttackScenarios", "OfReplicationWire", "OfStructures", "OfBoosts", "OfRunner"]


class Mem(ctypes.Structure):
    _fields_ = [("length", ctypes.c_ulong), ("load", ctypes.c_ulong)] + [
        (n, ctypes.c_ulonglong) for n in ("total", "avail", "tpage", "apage", "tvirt", "avirt", "ext")]


def free_mb() -> float:
    m = Mem()
    m.length = ctypes.sizeof(Mem)
    ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(m))
    return m.avail / 2**20


def main():
    args = sys.argv[1:]
    workers = int(args.pop(0)) if args and args[0].isdigit() else 6
    specs = sorted(p.name[: -len(".spec.luau")] for p in (ROOT / "tests").glob("*.spec.luau"))
    if args:
        specs = [s for s in specs if any(a.lower() in s.lower() for a in args)]
    specs.sort(key=lambda s: (SLOW.index(s) if s in SLOW else len(SLOW), s))
    specs = [p for s in specs for p in ([f"{s}:{i + 1}/{PARTS[s]}" for i in reversed(range(PARTS[s]))] if s in PARTS else [s])]
    results = {}
    running = {}
    lock = threading.Lock()

    def run(spec: str):
        t0 = time.time()
        r = subprocess.run([str(LUNE), "run", "tests/run", f"@{spec}"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace", creationflags=subprocess.BELOW_NORMAL_PRIORITY_CLASS)
        with lock:
            results[spec] = (r.returncode, r.stdout + r.stderr, time.time() - t0)
            del running[spec]
            print(f"{'ok  ' if r.returncode == 0 else 'FAIL'} {spec} {time.time() - t0:.0f}s ({len(results)}/{len(specs)})", flush=True)

    threads = []
    start = time.time()
    for spec in specs:
        while True:
            with lock:
                n = len(running)
            if n == 0 or (n < workers and free_mb() > MIN_FREE_MB):
                break
            time.sleep(0.5)
        with lock:
            running[spec] = True
        t = threading.Thread(target=run, args=(spec,))
        t.start()
        threads.append(t)
        time.sleep(0.7)  # let its memory show before the next check
    for t in threads:
        t.join()

    passed = failed = 0
    broken = []
    for spec in specs:
        code, out, _ = results[spec]
        m = re.search(r"(\d+) passed, (\d+) failed", out)
        if m:
            passed += int(m.group(1))
            failed += int(m.group(2))
        if code != 0:
            print(f"--- {spec} (exit {code})\n{out.strip()[-3000:]}")
            if not m:
                broken.append(spec)
    slow = sorted(specs, key=lambda s: -results[s][2])[:8]
    print("slowest: " + ", ".join(f"{s} {results[s][2]:.0f}s" for s in slow))
    print(f"{passed} passed, {failed} failed, {len(broken)} specs crashed, {len(specs)} runs, {time.time() - start:.0f}s")
    sys.exit(1 if failed or broken else 0)


if __name__ == "__main__":
    main()
