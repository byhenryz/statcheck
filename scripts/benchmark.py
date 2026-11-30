#!/usr/bin/env python3
"""Benchmark the statcheck Native CLI on deterministic APA and CSV workloads."""

import argparse
import json
import os
from pathlib import Path
import platform
import random
from statistics import median
import subprocess
import sys
from tempfile import TemporaryDirectory
from time import perf_counter

SEED = 20261130
SIZES = (1000, 5000)
TESTS = (
    ("t", "28", "", "t(28)", "d", -2.6, 2.6),
    ("F", "2", "45", "F(2, 45)", "η²", 0.5, 3.5),
    ("chi2", "4", "", "χ²(4, N = 80)", "φ", 2.0, 12.0),
    ("z", "", "", "z", "SE", -3.0, 3.0),
    ("r", "28", "", "r(28)", "SE", -0.45, 0.45),
)
REPORTS = (("=", "=", ".04"), ("<", "<", ".01"), (">=", "≥", ".0001"))
MODULE_PATH = Path(__file__).resolve().parent.parent


def make_rows(count: int) -> tuple[list[str], list[str]]:
    rng = random.Random(SEED)
    apa, table = [], []
    for i in range(count):
        kind, df1, df2, design, effect, low, high = TESTS[i % len(TESTS)]
        stat = f"{rng.uniform(low, high):.3f}"
        effect_value = f"{rng.uniform(0.1, 0.8):.2f}"
        csv_op, apa_op, p = REPORTS[i % len(REPORTS)]
        apa_stat = stat.replace("-", "−", 1)
        apa.append(f"结果为 {design} = {apa_stat}, {effect} = {effect_value}, p {apa_op} {p}.")
        table.append(f"{kind},{df1},{df2},{stat},{csv_op},{p}")
    return apa, table


def find_binary(explicit: Path | None) -> Path:
    candidates = [explicit] if explicit is not None else [
        MODULE_PATH / base / "native" / profile / "build/cmd/main/main.exe"
        for profile in ("release", "debug")
        for base in ("_build", "target")
    ]
    for path in candidates:
        if path.is_file() and os.access(path, os.X_OK):
            return path.resolve()
    missing = f"Not an executable file: {explicit}" if explicit else (
        "Native CLI not found. Run moon build --release --target native --deny-warn "
        "or pass --bin PATH."
    )
    raise ValueError(missing)


def verify_report(run: subprocess.CompletedProcess[bytes], count: int, as_json: bool) -> None:
    if run.returncode not in (0, 1) or run.stderr:
        reason = run.stderr.decode("utf-8", errors="replace").strip()
        raise ValueError(f"CLI exited with {run.returncode}: {reason}")
    if as_json:
        report = json.loads(run.stdout)
        summary = report["summary"]
        if len(report["results"]) != count:
            raise ValueError(f"Expected {count} JSON results, got {len(report['results'])}")
    else:
        lines = run.stdout.decode("utf-8").splitlines()
        if not lines or not lines[-1].startswith("summary: "):
            raise ValueError("Text report has no summary")
        summary = dict(field.split("=", 1) for field in lines[-1].split()[1:])
    if int(summary["total"]) != count or int(summary["incomplete"]) != 0:
        raise ValueError(f"Expected {count} complete entries, got {summary}")
    expected_exit = int(int(summary["inconsistent"]) + int(summary["decision_error"]) > 0)
    if run.returncode != expected_exit:
        raise ValueError(f"Report implies exit {expected_exit}, got {run.returncode}")


def measure(binary: Path, mode: str, path: Path, count: int, as_json: bool, repeats: int) -> float:
    command = [str(binary), mode, str(path)]
    if as_json:
        command.append("--json")
    samples = []
    for attempt in range(repeats + 1):
        start = perf_counter()
        run = subprocess.run(command, capture_output=True, timeout=60)
        elapsed = perf_counter() - start
        verify_report(run, count, as_json)
        if attempt > 0:
            samples.append(elapsed)
    return median(samples)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--bin", type=Path, help="path to the compiled Native CLI")
    parser.add_argument("--repeats", type=int, default=5, help="measured runs per case (default: 5)")
    args = parser.parse_args()
    if args.repeats < 1:
        parser.error("--repeats must be at least 1")
    try:
        binary = find_binary(args.bin)
        apa, table = make_rows(max(SIZES))
        print(f"Seed: {SEED} | Repeats: {args.repeats} (+1 warm-up per case)")
        print(f"Platform: {platform.system()} {platform.release()} ({platform.machine()}) | "
              f"Python {platform.python_version()}")
        print(f"Native binary: {binary}\n")
        print("| Input | Output | Entries | Median (ms) | Entries/s |")
        print("| --- | --- | ---: | ---: | ---: |")
        with TemporaryDirectory(prefix="statcheck-benchmark-") as temp:
            for count in SIZES:
                apa_path = Path(temp) / f"apa-{count}.txt"
                csv_path = Path(temp) / f"table-{count}.csv"
                apa_path.write_text("\n\n".join(apa[:count]) + "\n", encoding="utf-8")
                csv_path.write_text(
                    "test,df1,df2,stat,op,p\n" + "\n".join(table[:count]) + "\n", encoding="utf-8"
                )
                for name, mode, path in (("APA", "check", apa_path), ("CSV", "table", csv_path)):
                    for as_json in (False, True):
                        elapsed = measure(binary, mode, path, count, as_json, args.repeats)
                        output = "JSON" if as_json else "Text"
                        print(f"| {name} | {output} | {count} | {1000 * elapsed:.2f} | "
                              f"{count / elapsed:.0f} |")
    except (OSError, ValueError, KeyError, TypeError, subprocess.TimeoutExpired) as exc:
        print(f"Benchmark failed: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
