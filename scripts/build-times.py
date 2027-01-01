#!/usr/bin/env python3
"""Build times of the Kiln OS Yocto trial: BUILD-TIMES.md from the Tower's logs.

    scripts/build-times.py [--runs FILE] [--bench FILE] [-o BUILD-TIMES.md]

Reads /mnt/scratch/kiln-yocto/runs.log (tower-build.sh's START/END lines)
and bench.log (scripts/bench-log.sh) over `ssh unraid`, or local copies
given with --runs / --bench. Writes:
  (a) every build job: date, machine, overlays, rc, wall, tasks run/total
  (b) the benchmark scenarios per machine: latest value and history
      (runs labelled BENCH=... in tower-build.sh, and bench.log lines);
      a measurement made while other work ran on the Tower (busy= not
      "none") is marked not comparable and not used as "latest"
  (c) the Buildroot reference (kiln-builder run 20261214-145921)
and prints one line: fastest and slowest change against the time before,
for the report after each build round.
"""
import argparse
import os
import re
import subprocess
import sys

TOWER = "/mnt/scratch/kiln-yocto"
SCENARIOS = [
    ("cold-offline", "cold build, offline, empty sstate, TMPDIR and DL_DIR"),
    ("empty-tmpdir", "empty TMPDIR, sstate kept"),
    ("no-change", "no-change rebuild"),
    ("one-script", "one Kiln script changed"),
    ("one-python", "one Python package changed"),
    ("release-files", "full release files"),
    ("ad5x-tests", "full AD5X tests (kiln-testbuild, scripts/ad5x-test.sh)"),
    ("n4m-image-test", "full Neptune qemu-image-test"),
]
MACHINES = ["ad5x", "neptune4max"]
# kas files without a machine of their own: what they were used with
KAS_MACHINE = {"cold": "neptune4max", "offline": "neptune4max",
               "trial-onechange": "neptune4max", "trial-pychange": "neptune4max",
               "trial-onechange-ad5x": "ad5x"}
# Buildroot reference: kiln-builder run 20261214-145921 (master cd1fcffe),
# minutes from its start (14:59:21) to the last write of each log, checked
# against /mnt/cache/appdata/kiln-builder/logs/20261214-145921 (2026-12-16)
BUILDROOT_REF = [
    ("AD5X recovery ready (build-master-recovery.log, 15:18:24)", 19.1),
    ("AD5X system (build-master-main.log, 15:43:35)", 44.2),
    ("Neptune 4 Max recovery, system, U-Boot, image (build-master-neptune4max*.log, 17:08:18)", 129.0),
    ("whole run with tests (summary.txt, 17:21:05)", 141.7),
]


def read(path, remote):
    if path:
        with open(path, errors="replace") as f:
            return f.read()
    r = subprocess.run(["ssh", "unraid", "cat", remote], capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else ""


def machine_of(args):
    m = re.search(r"\bkas/([\w.:/-]+?)(?:\s|$)", args)
    if not m:
        return "-", ""
    files = [os.path.basename(x)[:-4] for x in m.group(1).split(":") if x.endswith(".yml")]
    if not files:
        return "-", ""
    first = files[0]
    mach = first if first in ("ad5x", "neptune4max", "creator5", "ad5m", "qemuarm64", "x2600-smoke") else KAS_MACHINE.get(first, first)
    return mach, ":".join(files[1:] if first == mach else files)


def parse_runs(text):
    runs, start = [], None
    for line in text.splitlines():
        m = re.match(r"(\S+) START (.*)", line)
        if m:
            start = m.group(2)
            continue
        m = re.match(r"(\S+) END rc=(\d+) wall=(\d+)s(.*)", line)
        if not m:
            continue
        date, rc, wall, rest = m.group(1), int(m.group(2)), int(m.group(3)), m.group(4)
        rest = re.split(r" \| (?:apparent|disk):", rest)[0]
        kv = dict(re.findall(r"\b(tasks|bb|busy|bench)=(\S+)", rest))
        args = re.sub(r"\b(tasks|bb|busy|bench)=\S+\s*", "", rest).strip()
        kind = args.split(" ", 1)[0] if args else "-"
        mach, over = machine_of(args)
        t = kv.get("tasks", "-")
        tr = None
        if t != "-":
            # ATTEMPTED/RUN/SSTATE, and since 2026-12-16 /FAILED
            a, r_, s = (int(x) for x in t.split("/")[:3])
            tr = (a, r_, s)
        runs.append(dict(date=date, rc=rc, wall=wall, kind=kind, args=args, machine=mach,
                         overlays=over, tasks=tr, busy=kv.get("busy", "unknown"),
                         bench=kv.get("bench"), start=start))
        start = None
    return runs


def is_build(r):
    """a job that built something: kas build, or a shell job that ran
    bitbake (tasks counted, or bitbake/a build script in its command) for
    30 s or more"""
    if r["kind"] == "build":
        return True
    if r["tasks"] and r["tasks"][0] > 0:
        return True
    return r["wall"] >= 30 and re.search(r"bitbake|/scratch/work/\S+\.sh", r["args"]) is not None


def parse_bench(text):
    out = []
    for line in text.splitlines():
        f = line.split("\t")
        if len(f) < 6 or not f[3].isdigit():
            continue
        out.append(dict(date=f[0], bench=f[1], machine=f[2], wall=int(f[3]), rc=f[4],
                        busy=f[5], note=f[6] if len(f) > 6 else "", src="bench.log"))
    return out


def fmt_s(s):
    return "%d s (%d:%02d)" % (s, s // 60, s % 60) if s >= 60 else "%d s" % s


def comparable(m):
    """idle Tower (or a value from before the check, "unchecked") and rc 0"""
    return m["busy"] in ("none", "unchecked") and str(m["rc"]) == "0"


def mark(m):
    if not comparable(m):
        return " n/c (busy=%s, rc=%s)" % (m["busy"], m["rc"])
    return " (idle not checked)" if m["busy"] == "unchecked" else ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--runs")
    ap.add_argument("--bench")
    ap.add_argument("-o", default=os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "BUILD-TIMES.md"))
    a = ap.parse_args()
    runs = parse_runs(read(a.runs, TOWER + "/runs.log"))
    bench = parse_bench(read(a.bench, TOWER + "/bench.log"))
    if not runs:
        sys.exit("build-times: no runs.log lines (ssh unraid, or --runs FILE)")

    meas = list(bench)
    for r in runs:
        if r["bench"]:
            meas.append(dict(date=r["date"], bench=r["bench"], machine=r["machine"], wall=r["wall"],
                             rc=r["rc"], busy=r["busy"], note=r["args"][:60], src="runs.log"))
    meas.sort(key=lambda m: m["date"])

    L = ["# Build times (Kiln OS Yocto trial)", "",
         "Generated by scripts/build-times.py from the Tower's runs.log (tower-build.sh) and "
         "bench.log (scripts/bench-log.sh). Tower, 12 threads, nice 19 / ionice idle. "
         "Benchmarks are re-measured at milestones only. **n/c**: not comparable "
         "(other work ran on the Tower, or rc not 0). 'idle not checked': measured before the "
         "Tower activity was recorded (taken as comparable).", ""]

    L += ["## Benchmark scenarios", ""]
    for mach in MACHINES:
        L += ["### %s" % mach, "", "| Scenario | Latest (comparable) | History (oldest first) |", "|---|---|---|"]
        for key, desc in SCENARIOS:
            ms = [m for m in meas if m["bench"] == key and m["machine"] == mach]
            good = [m for m in ms if comparable(m)]
            latest = "%s, %s%s" % (fmt_s(good[-1]["wall"]), good[-1]["date"][:10], mark(good[-1])) if good else "-"
            hist = "; ".join("%s %s%s%s" % (m["date"][:10], fmt_s(m["wall"]), mark(m),
                                            " (%s)" % m["note"] if m["note"] and m["src"] == "bench.log" else "")
                             for m in ms) or "not measured"
            L.append("| %s | %s | %s |" % (desc, latest, hist))
        L.append("")

    L += ["## Buildroot reference", "",
          "kiln-builder run 20261214-145921 (master cd1fcffe), minutes from its start at 14:59:21 "
          "to the last write of each log; checked against its logs 2026-12-16. The run ended FAILED "
          "on three Neptune steps (vendor-free, boot script, image test), so its total includes them.", "",
          "| Step | Minutes |", "|---|---|"]
    L += ["| %s | %.1f |" % (s, v) for s, v in BUILDROOT_REF]
    L.append("")

    builds = [r for r in runs if is_build(r)]
    L += ["## Every build job (%d)" % len(builds), "",
          "Tasks: run / attempted (from sstate), summed over the job's bitbake runs; "
          "recorded since %s." % (next((r["date"][:10] for r in runs if r["tasks"]), "the next run")), "",
          "| Date (end) | Machine | Overlays | Kind | rc | Wall | Tasks run/total (sstate) | Busy | Bench |",
          "|---|---|---|---|---|---|---|---|---|"]
    for r in builds:
        t = "%d/%d (%d)" % (r["tasks"][1], r["tasks"][0], r["tasks"][2]) if r["tasks"] else "-"
        L.append("| %s | %s | %s | %s | %d | %s | %s | %s | %s |" % (
            r["date"][:16].replace("T", " "), r["machine"], r["overlays"] or "-", r["kind"], r["rc"],
            fmt_s(r["wall"]), t, r["busy"], r["bench"] or "-"))
    L.append("")
    with open(a.o, "w") as f:
        f.write("\n".join(L))

    # one line for the round's report: each scenario's latest comparable
    # value against the one before it
    ch = []
    for mach in MACHINES:
        for key, _ in SCENARIOS:
            g = [m for m in meas if m["bench"] == key and m["machine"] == mach and comparable(m)]
            if len(g) >= 2:
                ch.append((g[-1]["wall"] - g[-2]["wall"], "%s %s %s->%s" % (mach, key, fmt_s(g[-2]["wall"]), fmt_s(g[-1]["wall"]))))
    last = builds[-1] if builds else None
    lb = ("last build %s %s %s" % (last["machine"], fmt_s(last["wall"]),
                                  "tasks %d/%d" % (last["tasks"][1], last["tasks"][0]) if last["tasks"] else "")) if last else ""
    if ch:
        ch.sort()
        print("build times vs last time: fastest %s (%+d s), slowest %s (%+d s); %s; %s" % (
            ch[0][1], ch[0][0], ch[-1][1], ch[-1][0], lb, a.o))
    else:
        print("build times vs last time: no scenario measured twice yet; %s; %s" % (lb, a.o))


if __name__ == "__main__":
    main()
