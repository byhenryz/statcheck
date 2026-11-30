#!/usr/bin/env python3
"""Independent SciPy oracle and Native CLI end-to-end verification for statcheck (PRD R6).

Covers:
  1. 300 fixed-seed numerical cases (60 per family: t, F, chi2, z, r) against scipy.stats
     including one/two-tailed modes, df = 10000, extreme tails in [1e-12, 1e-11], low df,
     and exact analytic endpoints.
  2. 30 independent consistency cases (15 APA + 15 CSV, covering all 5 verdicts) using an
     independent Python Decimal interval + SciPy reference comparator.
  3. Native CLI end-to-end verification for both `check` and `table` across exit codes
     0/1/2, text & JSON output, default & --strict, empty inputs, invalid UTF-8, bad args,
     and CSV structural errors.
"""

from __future__ import annotations

import argparse
from dataclasses import dataclass
from decimal import Decimal, InvalidOperation
import json
import math
import os
from pathlib import Path
import random
import subprocess
import sys
import tempfile
from typing import Optional

import scipy
import scipy.stats as stats

SEED = 20261130
TOL = 1e-10
REL_FLOOR = 1e-12


# ---------------------------------------------------------------------------
# Independent SciPy reference distribution evaluators (per PRD §4)
# ---------------------------------------------------------------------------

def ref_pvalue(
    kind: str,
    stat: float,
    df1: Optional[float],
    df2: Optional[float],
    one_tailed: bool,
) -> float:
    if kind == "t":
        assert df1 is not None and df1 > 0.0
        if stat == 0.0:
            return 0.5 if one_tailed else 1.0
        tail = float(stats.t.sf(abs(stat), df1))
        return tail if one_tailed else min(1.0, 2.0 * tail)
    if kind == "F":
        assert df1 is not None and df2 is not None and df1 > 0.0 and df2 > 0.0
        if stat == 0.0:
            return 1.0
        return float(stats.f.sf(stat, df1, df2))
    if kind == "chi2":
        assert df1 is not None and df1 > 0.0
        if stat == 0.0:
            return 1.0
        return float(stats.chi2.sf(stat, df1))
    if kind == "z":
        if stat == 0.0:
            return 0.5 if one_tailed else 1.0
        tail = float(stats.norm.sf(abs(stat)))
        return tail if one_tailed else min(1.0, 2.0 * tail)
    if kind == "r":
        assert df1 is not None and df1 >= 1.0 and float(df1).is_integer()
        ar = abs(stat)
        if ar == 0.0:
            return 0.5 if one_tailed else 1.0
        if ar == 1.0:
            return 0.0
        # PRD §4: r uses beta.sf(|r|, df1/2, df1/2, loc=-1, scale=2) for smaller tail
        tail = float(stats.beta.sf(ar, df1 / 2.0, df1 / 2.0, loc=-1.0, scale=2.0))
        return tail if one_tailed else min(1.0, 2.0 * tail)
    raise ValueError(f"unknown test kind: {kind}")


# ---------------------------------------------------------------------------
# Independent Python Decimal + Open/Closed Interval Reference (PRD §2)
# ---------------------------------------------------------------------------

@dataclass(frozen=True)
class Interval:
    lo: float
    lo_closed: bool
    hi: float
    hi_closed: bool

    def is_empty(self) -> bool:
        return self.lo > self.hi or (
            self.lo == self.hi and not (self.lo_closed and self.hi_closed)
        )

    def contains(self, x: float) -> bool:
        if self.is_empty():
            return False
        lo_ok = x > self.lo or (x == self.lo and self.lo_closed)
        hi_ok = x < self.hi or (x == self.hi and self.hi_closed)
        return lo_ok and hi_ok

    def intersects(self, other: "Interval") -> bool:
        if self.is_empty() or other.is_empty():
            return False
        lo_ok = self.lo < other.hi or (
            self.lo == other.hi and self.lo_closed and other.hi_closed
        )
        hi_ok = other.lo < self.hi or (
            other.lo == self.hi and other.lo_closed and self.hi_closed
        )
        return lo_ok and hi_ok

    def is_strictly_sig(self, alpha: float) -> bool:
        return (not self.is_empty()) and (
            self.hi < alpha or (self.hi == alpha and not self.hi_closed)
        )

    def is_non_sig(self, alpha: float) -> bool:
        return (not self.is_empty()) and self.lo >= alpha


def parse_fixed_decimal(raw: str) -> tuple[Decimal, int]:
    s = raw.strip().replace("\u2212", "-").replace("\u2013", "-")
    if not s or any(c in s for c in "eE,% "):
        raise ValueError(f"not fixed decimal: {raw}")
    if s.endswith(".") or s in ("+", "-", "."):
        raise ValueError(f"invalid decimal syntax: {raw}")
    try:
        d = Decimal(s)
    except InvalidOperation as exc:
        raise ValueError(f"invalid decimal: {raw}") from exc
    if not d.is_finite():
        raise ValueError(f"non-finite decimal: {raw}")
    decimals = len(s.split(".", 1)[1]) if "." in s else 0
    return d, decimals


def ref_check_entry(
    kind: str,
    df1_raw: Optional[str],
    df2_raw: Optional[str],
    stat_raw: Optional[str],
    op: Optional[str],
    p_raw: Optional[str],
    one_tailed: bool,
    alpha: float = 0.05,
) -> tuple[str, Optional[float], Optional[float], Optional[float], bool]:
    eff_one_tailed = False if kind in ("F", "chi2") else one_tailed
    try:
        df1_val: Optional[float] = None
        df2_val: Optional[float] = None
        if kind == "z":
            if df1_raw is not None or df2_raw is not None:
                return ("Incomplete", None, None, None, eff_one_tailed)
        elif kind in ("t", "chi2", "r"):
            if df1_raw is None or df2_raw is not None:
                return ("Incomplete", None, None, None, eff_one_tailed)
            d1, _ = parse_fixed_decimal(df1_raw)
            if d1 <= 0:
                return ("Incomplete", None, None, None, eff_one_tailed)
            if kind == "r" and (d1 != d1.to_integral_value() or d1 < 1):
                return ("Incomplete", None, None, None, eff_one_tailed)
            df1_val = float(d1)
        elif kind == "F":
            if df1_raw is None or df2_raw is None:
                return ("Incomplete", None, None, None, eff_one_tailed)
            d1, _ = parse_fixed_decimal(df1_raw)
            d2, _ = parse_fixed_decimal(df2_raw)
            if d1 <= 0 or d2 <= 0:
                return ("Incomplete", None, None, None, eff_one_tailed)
            df1_val, df2_val = float(d1), float(d2)
        else:
            return ("Incomplete", None, None, None, eff_one_tailed)

        if stat_raw is None or op is None:
            return ("Incomplete", None, None, None, eff_one_tailed)
        s_dec, s_d = parse_fixed_decimal(stat_raw)
        if kind in ("F", "chi2") and s_dec < 0:
            return ("Incomplete", None, None, None, eff_one_tailed)
        if kind == "r" and (s_dec < -1 or s_dec > 1):
            return ("Incomplete", None, None, None, eff_one_tailed)

        # Build reported set
        if op == "ns":
            if p_raw is not None:
                return ("Incomplete", None, None, None, eff_one_tailed)
            rep_iv = Interval(alpha, True, 1.0, True)
        else:
            if p_raw is None:
                return ("Incomplete", None, None, None, eff_one_tailed)
            q_dec, q_d = parse_fixed_decimal(p_raw)
            if q_dec < 0 or q_dec > 1:
                return ("Incomplete", None, None, None, eff_one_tailed)
            q_f = float(q_dec)
            if op == "=":
                hq = Decimal("0.5") * (Decimal(10) ** (-q_d))
                rlo = max(Decimal(0), q_dec - hq)
                rhi = min(Decimal(1), q_dec + hq)
                rep_iv = Interval(float(rlo), True, float(rhi), True)
            elif op == "<":
                rep_iv = Interval(0.0, True, q_f, False)
            elif op in ("<=", "\u2264"):
                rep_iv = Interval(0.0, True, q_f, True)
            elif op == ">":
                rep_iv = Interval(q_f, False, 1.0, True)
            elif op in (">=", "\u2265"):
                rep_iv = Interval(q_f, True, 1.0, True)
            else:
                return ("Incomplete", None, None, None, eff_one_tailed)

        # Build statistic rounding interval intersected with domain
        hs = Decimal("0.5") * (Decimal(10) ** (-s_d))
        lo_d = s_dec - hs
        hi_d = s_dec + hs
        if kind in ("F", "chi2"):
            lo_d = max(Decimal(0), lo_d)
            mag_min, mag_max = lo_d, hi_d
        elif kind == "r":
            lo_d = max(Decimal(-1), lo_d)
            hi_d = min(Decimal(1), hi_d)
            mag_max = max(abs(lo_d), abs(hi_d))
            mag_min = Decimal(0) if (lo_d <= 0 <= hi_d) else min(abs(lo_d), abs(hi_d))
        else:
            mag_max = max(abs(lo_d), abs(hi_d))
            mag_min = Decimal(0) if (lo_d <= 0 <= hi_d) else min(abs(lo_d), abs(hi_d))

        p_point = ref_pvalue(kind, float(s_dec), df1_val, df2_val, eff_one_tailed)
        p_lo = ref_pvalue(kind, float(mag_max), df1_val, df2_val, eff_one_tailed)
        p_hi = ref_pvalue(kind, float(mag_min), df1_val, df2_val, eff_one_tailed)
        feasible = Interval(p_lo, True, p_hi, True)

        if rep_iv.contains(p_point):
            verdict = "Consistent"
        elif feasible.intersects(rep_iv):
            verdict = "ConsistentByRounding"
        elif (feasible.is_strictly_sig(alpha) and rep_iv.is_non_sig(alpha)) or (
            feasible.is_non_sig(alpha) and rep_iv.is_strictly_sig(alpha)
        ):
            verdict = "DecisionError"
        else:
            verdict = "Inconsistent"
        return (verdict, p_point, p_lo, p_hi, eff_one_tailed)
    except Exception:
        return ("Incomplete", None, None, None, eff_one_tailed)


# ---------------------------------------------------------------------------
# Helpers for invoking the compiled Native binary
# ---------------------------------------------------------------------------

def resolve_binary(repo_root: Path, explicit: Optional[str]) -> Path:
    if explicit:
        p = Path(explicit)
        if not p.is_file():
            raise FileNotFoundError(f"statcheck binary not found: {p}")
        return p
    env_bin = os.environ.get("STATCHECK_BIN")
    if env_bin:
        p = Path(env_bin)
        if not p.is_file():
            raise FileNotFoundError(f"STATCHECK_BIN not found: {p}")
        return p
    candidates = [
        repo_root / "_build/native/debug/build/cmd/main/main.exe",
        repo_root / "_build/native/release/build/cmd/main/main.exe",
        repo_root / "target/native/release/build/cmd/main/main.exe",
        repo_root / "target/native/debug/build/cmd/main/main.exe",
    ]
    existing = [p for p in candidates if p.is_file()]
    if existing:
        existing.sort(key=lambda p: p.stat().st_mtime, reverse=True)
        return existing[0]
    raise FileNotFoundError(
        "Native binary not found. Run `moon build --target native --deny-warn` first."
    )


def run_cli(binary: Path, args: list[str]) -> subprocess.CompletedProcess[bytes]:
    return subprocess.run(
        [str(binary), *args],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        check=False,
    )


def fmt_dec(x: float, decimals: int) -> str:
    if decimals == 0:
        return str(int(round(x)))
    return f"{x:.{decimals}f}"


# ---------------------------------------------------------------------------
# Part 1: 300 Fixed-Seed Numerical Cases (60 per family)
# ---------------------------------------------------------------------------

@dataclass
class NumCase:
    kind: str
    df1: Optional[str]
    df2: Optional[str]
    stat: str
    one_tailed: bool
    exact_endpoint: bool = False


def build_300_numerical_cases() -> list[NumCase]:
    rng = random.Random(SEED)
    cases: list[NumCase] = []

    # --- 1. t-test (60 cases) ---
    t_curated = [
        # Exact endpoints
        NumCase("t", "28", None, "0", False, exact_endpoint=True),
        NumCase("t", "28", None, "0", True, exact_endpoint=True),
        # Cauchy & analytic points
        NumCase("t", "1", None, "1", False),
        NumCase("t", "1", None, "100000000000", False),  # 1e11 -> 6.366e-12
        NumCase("t", "1", None, "-100000000000", True),  # one-tailed ~3.183e-12
        NumCase("t", "28", None, "0.0000000001", False),  # complement near 1
        # Extreme tails in [1e-12, 1e-11] & df=10000
        NumCase("t", "10000", None, "7.10", False),       # ~1.332e-12
        NumCase("t", "10000", None, "-7.00", True),       # ~1.36e-12
        NumCase("t", "10000", None, "1.9602", False),
        NumCase("t", "28.4", None, "10.85", False),       # fractional df extreme tail
        NumCase("t", "0.5", None, "100000", False),       # low df < 1
        NumCase("t", "10", None, "21.8", False),          # ~9.3e-10
    ]
    t_dfs = ["0.5", "1", "2", "5.5", "12", "28", "28.4", "100", "1000", "10000"]
    while len(t_curated) < 60:
        idx = len(t_curated)
        df_s = t_dfs[idx % len(t_dfs)]
        df_v = float(df_s)
        one = (idx % 2 == 1)
        # Choose quantile uniformly over log-p in [-11.8, -0.05] so tails span full range
        target_p = 10.0 ** rng.uniform(-11.8, -0.05)
        q = target_p if one else target_p / 2.0
        mag = float(stats.t.isf(q, df_v))
        if not math.isfinite(mag) or mag > 1e12:
            continue
        sign = -1.0 if rng.random() < 0.5 else 1.0
        dec = 4 if mag < 1000.0 else 2
        stat_s = fmt_dec(sign * mag, dec)
        # Verify rounding bounds keep valid interior p
        if abs(float(stat_s)) == 0.0:
            continue
        t_curated.append(NumCase("t", df_s, None, stat_s, one))
    cases.extend(t_curated)

    # --- 2. F-test (60 cases) ---
    f_curated = [
        # Exact endpoint
        NumCase("F", "2", "45", "0", False, exact_endpoint=True),
        # Analytic F(2,2) = 3 -> 0.25
        NumCase("F", "2", "2", "3", False),
        # Low df & extreme tails in [1e-12, 1e-11]
        NumCase("F", "1", "2", "500000000000", False),             # 5e11 -> ~4.000e-12 (distinct ±0.5)
        NumCase("F", "1", "1", "100000000000000", False),          # 1e14 -> ~6.366e-8 (low df=1,1)
        NumCase("F", "1", "10000", "50.5", False),                 # 1.273e-12
        NumCase("F", "5000", "5000", "1.22", False),               # 1.076e-12
        NumCase("F", "10000", "10000", "1.15", False),             # df=10000 both
        NumCase("F", "1", "28", "0.00000000000000000001", False),  # 1e-20 complement near 1
        NumCase("F", "0.00000000001", "1", "1", False),            # tiny df1=1e-11
        NumCase("F", "0.00000000001", "100", "1", False),          # tiny df1=1e-11, big df2
        NumCase("F", "2.5", "45.5", "3.45", False),                # fractional dfs
    ]
    f_df_pairs = [
        ("1", "1"), ("1", "28"), ("2", "45"), ("5.5", "12.5"), ("10", "100"),
        ("20", "20"), ("50", "500"), ("1", "10000"), ("100", "10000"), ("5000", "5000"),
    ]
    while len(f_curated) < 60:
        idx = len(f_curated)
        d1_s, d2_s = f_df_pairs[idx % len(f_df_pairs)]
        d1_v, d2_v = float(d1_s), float(d2_s)
        target_p = 10.0 ** rng.uniform(-11.8, -0.02)
        val = float(stats.f.isf(target_p, d1_v, d2_v))
        if not math.isfinite(val) or val <= 1e-6 or val > 1e12:
            continue
        dec = 4 if val < 1000.0 else 2
        f_curated.append(NumCase("F", d1_s, d2_s, fmt_dec(val, dec), False))
    cases.extend(f_curated)

    # --- 3. chi2-test (60 cases) ---
    c_curated = [
        # Exact endpoint
        NumCase("chi2", "3", None, "0", False, exact_endpoint=True),
        # Analytic chi2(2) = 4 -> exp(-2)
        NumCase("chi2", "2", None, "4", False),
        # Small-shape & low-df extreme tails in [1e-12, 1e-11]
        NumCase("chi2", "0.00000000001", None, "0.5", False),  # 5.221e-12
        NumCase("chi2", "0.00000000001", None, "2.0", False),  # 1.097e-12
        NumCase("chi2", "0.00000000001", None, "5.0", False),  # 1.246e-13
        NumCase("chi2", "1", None, "49.5", False),             # 1.98e-12
        NumCase("chi2", "10000", None, "11015", False),        # ~1.40e-12 in [1e-12,1e-11]
        NumCase("chi2", "10000", None, "10000", False),        # df=10000 midpoint
        NumCase("chi2", "1", None, "2.99", False),             # boundary a=0.5, x<a+1
        NumCase("chi2", "1", None, "3.01", False),             # boundary a=0.5, x>a+1
    ]
    c_dfs = ["0.5", "1", "2", "3", "5.5", "12", "28", "100", "1000", "10000"]
    while len(c_curated) < 60:
        idx = len(c_curated)
        df_s = c_dfs[idx % len(c_dfs)]
        df_v = float(df_s)
        target_p = 10.0 ** rng.uniform(-11.8, -0.02)
        val = float(stats.chi2.isf(target_p, df_v))
        if not math.isfinite(val) or val <= 1e-6:
            continue
        dec = 4 if val < 1000.0 else 2
        c_curated.append(NumCase("chi2", df_s, None, fmt_dec(val, dec), False))
    cases.extend(c_curated)

    # --- 4. z-test (60 cases) ---
    z_curated = [
        # Exact endpoints
        NumCase("z", None, None, "0", False, exact_endpoint=True),
        NumCase("z", None, None, "0", True, exact_endpoint=True),
        # Extreme tails in [1e-12, 1e-11] (both two-tailed and one-tailed)
        NumCase("z", None, None, "7.0", False),     # 2.560e-12
        NumCase("z", None, None, "-7.0", True),     # 1.280e-12
        NumCase("z", None, None, "6.9", False),     # 5.200e-12
        NumCase("z", None, None, "1.96", False),
        NumCase("z", None, None, "-3.29", False),
        NumCase("z", None, None, "0.0000000001", False),
    ]
    while len(z_curated) < 60:
        idx = len(z_curated)
        one = (idx % 2 == 1)
        target_p = 10.0 ** rng.uniform(-11.8, -0.02)
        q = target_p if one else target_p / 2.0
        mag = float(stats.norm.isf(q))
        sign = -1.0 if rng.random() < 0.5 else 1.0
        z_curated.append(NumCase("z", None, None, fmt_dec(sign * mag, 4), one))
    cases.extend(z_curated)

    # --- 5. r-test (60 cases) ---
    r_curated = [
        # Exact endpoints
        NumCase("r", "20", None, "0", False, exact_endpoint=True),
        NumCase("r", "20", None, "0", True, exact_endpoint=True),
        NumCase("r", "20", None, "1", False, exact_endpoint=True),
        NumCase("r", "20", None, "-1", True, exact_endpoint=True),
        # Extreme tails in [1e-12, 1e-11] & df=10000
        NumCase("r", "10000", None, "0.071", False),      # 1.171e-12
        NumCase("r", "10000", None, "-0.070", True),      # 1.24e-12
        NumCase("r", "10000", None, "0.0200", False),
        NumCase("r", "28", None, "0.0000000001", False),  # near 0
        NumCase("r", "1", None, "0.999999", False),       # near 1
        NumCase("r", "50", None, "0.7850", False),        # ~1.3e-11
    ]
    r_dfs = ["1", "2", "5", "15", "28", "50", "200", "1000", "10000"]
    while len(r_curated) < 60:
        idx = len(r_curated)
        df_s = r_dfs[idx % len(r_dfs)]
        df_v = float(df_s)
        one = (idx % 2 == 1)
        target_p = 10.0 ** rng.uniform(-11.8, -0.02)
        q = target_p if one else target_p / 2.0
        t_val = float(stats.t.isf(q, df_v))
        r_mag = t_val / math.sqrt(t_val * t_val + df_v)
        if not (1e-5 < r_mag < 0.999999):
            continue
        sign = -1.0 if rng.random() < 0.5 else 1.0
        stat_s = fmt_dec(sign * r_mag, 6)
        if abs(float(stat_s)) >= 1.0:
            continue
        r_curated.append(NumCase("r", df_s, None, stat_s, one))
    cases.extend(r_curated)

    assert len(cases) == 300
    return cases


def verify_300_numerical(binary: Path) -> None:
    cases = build_300_numerical_cases()
    lines = ["test,df1,df2,stat,op,p,one_tailed"]
    for c in cases:
        lines.append(
            f"{c.kind},{c.df1 or ''},{c.df2 or ''},{c.stat},=,0.5,{'true' if c.one_tailed else 'false'}"
        )
    csv_text = "\n".join(lines) + "\n"

    with tempfile.TemporaryDirectory() as td:
        csv_path = Path(td) / "num300.csv"
        csv_path.write_text(csv_text, encoding="utf-8")
        proc = run_cli(binary, ["table", str(csv_path), "--json"])
        if proc.returncode not in (0, 1):
            raise AssertionError(
                f"300-case CLI failed with exit {proc.returncode}: {proc.stderr.decode('utf-8', 'replace')}"
            )
        payload = json.loads(proc.stdout.decode("utf-8"))

    results = payload["results"]
    assert len(results) == 300, f"expected 300 results, got {len(results)}"

    stats_by_kind: dict[str, dict[str, float | int]] = {
        k: {
            "count": 0,
            "extreme_count": 0,
            "exact_count": 0,
            "max_abs": 0.0,
            "max_rel": 0.0,
        }
        for k in ("t", "F", "chi2", "z", "r")
    }
    failures: list[str] = []

    for idx, (case, res) in enumerate(zip(cases, results), start=1):
        got = res["p_point"]
        if got is None:
            failures.append(
                f"#{idx} {case}: got p_point=None (verdict={res['verdict']}, reason={res['reason']})"
            )
            continue
        df1_f = float(case.df1) if case.df1 is not None else None
        df2_f = float(case.df2) if case.df2 is not None else None
        eff_one = False if case.kind in ("F", "chi2") else case.one_tailed
        ref = ref_pvalue(case.kind, float(case.stat), df1_f, df2_f, eff_one)
        abs_err = abs(got - ref)
        rel_err = abs_err / ref if ref >= REL_FLOOR else 0.0

        s = stats_by_kind[case.kind]
        s["count"] = int(s["count"]) + 1
        s["max_abs"] = max(float(s["max_abs"]), abs_err)
        if ref >= REL_FLOOR:
            s["max_rel"] = max(float(s["max_rel"]), rel_err)
        if 1e-12 <= ref <= 1e-11:
            s["extreme_count"] = int(s["extreme_count"]) + 1
            if not (got > 0.0):
                failures.append(
                    f"#{idx} {case}: extreme tail ref={ref:.16e} produced non-positive got={got}"
                )
        if case.exact_endpoint:
            s["exact_count"] = int(s["exact_count"]) + 1
            if got != ref:
                failures.append(
                    f"#{idx} {case}: exact endpoint mismatch got={got!r} != ref={ref!r}"
                )
        if abs_err >= TOL:
            failures.append(
                f"#{idx} {case}: abs_err={abs_err:.3e} >= {TOL} (got={got:.16e}, ref={ref:.16e})"
            )
        if ref >= REL_FLOOR and rel_err >= TOL:
            failures.append(
                f"#{idx} {case}: rel_err={rel_err:.3e} >= {TOL} (got={got:.16e}, ref={ref:.16e})"
            )

    print("=== Part 1: 300-Case SciPy Numerical Oracle ===")
    print(f"Seed: {SEED} | Python: {sys.version.split()[0]} | SciPy: {scipy.__version__}")
    for kind in ("t", "F", "chi2", "z", "r"):
        s = stats_by_kind[kind]
        print(
            f"  {kind:<4} count={s['count']:>2}  extreme[1e-12,1e-11]={s['extreme_count']:>2}  "
            f"exact={s['exact_count']}  max_abs={s['max_abs']:.3e}  max_rel(p>=1e-12)={s['max_rel']:.3e}"
        )

    if failures:
        print("NUMERICAL FAILURES:")
        for f in failures[:20]:
            print(" ", f)
        raise AssertionError(f"{len(failures)} numerical oracle failure(s)")

    for kind in ("t", "F", "chi2", "z", "r"):
        s = stats_by_kind[kind]
        assert int(s["count"]) == 60
        assert int(s["extreme_count"]) >= 1, f"{kind} missing extreme tail in [1e-12, 1e-11]"
    print("Part 1 PASSED: 300/300 numerical cases within < 1e-10 tolerance.\n")


# ---------------------------------------------------------------------------
# Part 2: 30 Independent Consistency Oracle Cases (15 APA + 15 CSV)
# ---------------------------------------------------------------------------

def verify_30_consistency(binary: Path) -> None:
    # 15 APA cases covering all 5 verdicts, all 5 families, Unicode, rounding, one-tailed, alpha
    apa_specs = [
        # (apa_line, alpha, global_one_tailed, (kind, df1, df2, stat, op, p, eff_one_hint))
        ("t(28) = 2.15, p = .04.", 0.05, False, ("t", "28", None, "2.15", "=", ".04", False)),
        ("t(28) = 2.10, p = .05.", 0.05, False, ("t", "28", None, "2.10", "=", ".05", False)),
        ("F(2, 45) = 3.45, p = .01.", 0.05, False, ("F", "2", "45", "3.45", "=", ".01", False)),
        ("t(28) = 2.20, p = .40.", 0.05, False, ("t", "28", None, "2.20", "=", ".40", False)),
        ("r(20) = 1.25, p = .01.", 0.05, False, ("r", "20", None, "1.25", "=", ".01", False)),
        ("z = 3.29, p < .001.", 0.05, False, ("z", None, None, "3.29", "<", ".001", False)),
        ("z = 0.50, p = ns.", 0.05, False, ("z", None, None, "0.50", "ns", None, False)),
        ("χ²(3, N = 80) = 7.82, p = .05.", 0.05, False, ("chi2", "3", None, "7.82", "=", ".05", False)),
        ("t(24) = −2.10, p = .046.", 0.05, False, ("t", "24", None, "-2.10", "=", ".046", False)),
        ("t(19.6) = 2.09, p = .05.", 0.05, False, ("t", "19.6", None, "2.09", "=", ".05", False)),
        ("t(28) = 2.20, d = 0.42, p = .018(one-tailed).", 0.05, False, ("t", "28", None, "2.20", "=", ".018", True)),
        ("t(28) = 2.20, p = .05.", 0.05, False, ("t", "28", None, "2.20", "=", ".05", False)),  # crosses alpha -> Inconsistent
        ("r(28) = .22, p = .03.", 0.05, False, ("r", "28", None, ".22", "=", ".03", False)),    # reverse DecisionError
        ("t(28) = 2.80, p = .03.", 0.01, False, ("t", "28", None, "2.80", "=", ".03", False)),  # custom alpha=0.01 -> DecisionError
        ("z = 0, p = 1,000.", 0.05, False, ("z", None, None, "0", "=", "1,000", False)),        # Incomplete
    ]

    # 15 CSV cases covering all 5 verdicts, row one_tailed precedence, F/chi2 invariance, p=0/1, custom alpha
    csv_specs = [
        # (csv_row, alpha, global_one_tailed, (kind, df1, df2, stat, op, p, eff_one))
        ("t,28,,2.15,=,.04,", 0.05, False, ("t", "28", None, "2.15", "=", ".04", False)),
        ("t,28,,2.10,=,.05,", 0.05, False, ("t", "28", None, "2.10", "=", ".05", False)),
        ("F,2,45,3.45,=,.01,true", 0.05, True, ("F", "2", "45", "3.45", "=", ".01", False)),
        ("chi2,28,,2.20,=,.03,true", 0.05, True, ("chi2", "28", None, "2.20", "=", ".03", False)),
        ("t,28,,2.20,=,.036,false", 0.05, True, ("t", "28", None, "2.20", "=", ".036", False)),  # row false overrides global true
        ("t,28,,2.20,=,.018,true", 0.05, False, ("t", "28", None, "2.20", "=", ".018", True)),   # row true overrides global false
        ("t,28,,2.20,=,.018,", 0.05, True, ("t", "28", None, "2.20", "=", ".018", True)),        # blank inherits global true
        ("r,20,,1,<=,0,", 0.05, False, ("r", "20", None, "1", "<=", "0", False)),                # p<=0 singleton Consistent
        ("r,20,,1,<,0,", 0.05, False, ("r", "20", None, "1", "<", "0", False)),                  # p<0 empty set Inconsistent
        ("z,,,0,>,1,", 0.05, False, ("z", None, None, "0", ">", "1", False)),                    # p>1 empty set Inconsistent
        ("z,,,0,>=,1,", 0.05, False, ("z", None, None, "0", ">=", "1", False)),                  # p>=1 singleton Consistent
        ("t,28,,0,=,.5,true", 0.05, False, ("t", "28", None, "0", "=", ".5", True)),             # one-tailed zero -> 0.5 Consistent
        ("chi2,3,80,7.82,=,.05,", 0.05, False, ("chi2", "3", "80", "7.82", "=", ".05", False)),  # chi2 with df2 -> Incomplete
        ("r,20.5,,0.45,=,.04,", 0.05, False, ("r", "20.5", None, "0.45", "=", ".04", False)),    # non-int r df -> Incomplete
        ("t,28,,2.20,ns,,", 0.05, False, ("t", "28", None, "2.20", "ns", None, False)),          # ns DecisionError
    ]

    verdict_counts: dict[str, int] = {
        "Consistent": 0,
        "ConsistentByRounding": 0,
        "Inconsistent": 0,
        "DecisionError": 0,
        "Incomplete": 0,
    }
    apa_verdicts: set[str] = set()
    csv_verdicts: set[str] = set()

    with tempfile.TemporaryDirectory() as td:
        tmp = Path(td)
        for i, (text, alpha, glob_one, spec) in enumerate(apa_specs, start=1):
            p = tmp / f"apa_{i}.txt"
            p.write_text(text + "\n", encoding="utf-8")
            args = ["check", str(p), "--alpha", str(alpha), "--json"]
            if glob_one:
                args.append("--one-tailed")
            proc = run_cli(binary, args)
            assert proc.returncode in (0, 1), f"APA #{i} bad rc={proc.returncode}: {proc.stderr}"
            data = json.loads(proc.stdout.decode("utf-8"))
            assert len(data["results"]) == 1, f"APA #{i} expected 1 result, got {len(data['results'])}"
            got = data["results"][0]

            kind, df1, df2, stat_s, op, p_s, eff_one = spec
            exp_v, exp_pp, exp_lo, exp_hi, exp_one = ref_check_entry(
                kind, df1, df2, stat_s, op, p_s, eff_one, alpha
            )
            assert got["verdict"] == exp_v, f"APA #{i} ({text}): got {got['verdict']} != {exp_v}"
            assert got["one_tailed"] == exp_one, f"APA #{i}: one_tailed mismatch"
            if exp_v == "Incomplete":
                assert got["p_point"] is None and got["p_lo"] is None and got["p_hi"] is None
                assert isinstance(got["reason"], str) and len(got["reason"]) > 0
            else:
                assert abs(got["p_point"] - exp_pp) < TOL
                assert abs(got["p_lo"] - exp_lo) < TOL
                assert abs(got["p_hi"] - exp_hi) < TOL
                assert got["reason"] is None
            verdict_counts[exp_v] += 1
            apa_verdicts.add(exp_v)

        for i, (row, alpha, glob_one, spec) in enumerate(csv_specs, start=1):
            p = tmp / f"csv_{i}.csv"
            p.write_text(f"test,df1,df2,stat,op,p,one_tailed\n{row}\n", encoding="utf-8")
            args = ["table", str(p), "--alpha", str(alpha), "--json"]
            if glob_one:
                args.append("--one-tailed")
            proc = run_cli(binary, args)
            assert proc.returncode in (0, 1), f"CSV #{i} bad rc={proc.returncode}: {proc.stderr}"
            data = json.loads(proc.stdout.decode("utf-8"))
            assert len(data["results"]) == 1, f"CSV #{i} expected 1 result, got {len(data['results'])}"
            got = data["results"][0]

            kind, df1, df2, stat_s, op, p_s, eff_one = spec
            exp_v, exp_pp, exp_lo, exp_hi, exp_one = ref_check_entry(
                kind, df1, df2, stat_s, op, p_s, eff_one, alpha
            )
            assert got["verdict"] == exp_v, f"CSV #{i} ({row}): got {got['verdict']} != {exp_v}"
            assert got["one_tailed"] == exp_one, f"CSV #{i}: one_tailed mismatch"
            if exp_v == "Incomplete":
                assert got["p_point"] is None and got["p_lo"] is None and got["p_hi"] is None
                assert isinstance(got["reason"], str) and len(got["reason"]) > 0
            else:
                assert abs(got["p_point"] - exp_pp) < TOL
                assert abs(got["p_lo"] - exp_lo) < TOL
                assert abs(got["p_hi"] - exp_hi) < TOL
                assert got["reason"] is None
            verdict_counts[exp_v] += 1
            csv_verdicts.add(exp_v)

    assert len(apa_verdicts) == 5, f"APA missing tiers: {apa_verdicts}"
    assert len(csv_verdicts) == 5, f"CSV missing tiers: {csv_verdicts}"
    print("=== Part 2: 30-Case Independent Consistency Oracle (15 APA + 15 CSV) ===")
    print(f"  Verdict distribution: {verdict_counts}")
    print("Part 2 PASSED: 30/30 consistency verdicts and intervals match independent Python oracle.\n")


# ---------------------------------------------------------------------------
# Part 3: Native CLI End-to-End Verification (`check` and `table`)
# ---------------------------------------------------------------------------

def verify_cli_e2e(binary: Path, repo_root: Path) -> None:
    checks = 0

    # 1. Repository examples (check + table, text + json, exit 0 & 1)
    ex_clean_apa = repo_root / "examples/apa_clean.txt"
    ex_mixed_apa = repo_root / "examples/apa_mixed.txt"
    ex_clean_csv = repo_root / "examples/table_clean.csv"
    ex_batch_csv = repo_root / "examples/table_batch.csv"

    p = run_cli(binary, ["check", str(ex_clean_apa)])
    assert p.returncode == 0 and p.stderr == b""
    out = p.stdout.decode("utf-8")
    assert "summary:" in out and "inconsistent=0 decision_error=0 incomplete=0" in out
    checks += 1

    p = run_cli(binary, ["check", str(ex_mixed_apa), "--json"])
    assert p.returncode == 1 and p.stderr == b""
    j = json.loads(p.stdout.decode("utf-8"))
    assert j["summary"] == {
        "total": 5,
        "consistent": 1,
        "consistent_by_rounding": 1,
        "inconsistent": 1,
        "decision_error": 1,
        "incomplete": 1,
    }
    checks += 1

    p = run_cli(binary, ["table", str(ex_clean_csv)])
    assert p.returncode == 0 and p.stderr == b""
    assert "total=7" in p.stdout.decode("utf-8")
    checks += 1

    p = run_cli(binary, ["table", str(ex_batch_csv), "--one-tailed", "--json"])
    assert p.returncode == 1 and p.stderr == b""
    j = json.loads(p.stdout.decode("utf-8"))
    assert j["summary"]["total"] == 7
    assert j["results"][0]["one_tailed"] is True
    assert j["results"][1]["one_tailed"] is False  # explicit false overrides global --one-tailed
    assert j["results"][2]["one_tailed"] is False  # F ignores one_tailed
    assert j["results"][3]["one_tailed"] is False  # chi2 ignores one_tailed
    checks += 1

    with tempfile.TemporaryDirectory() as td:
        tmp = Path(td)

        # 2. Empty APA (zero matches) -> total 0, exit 0 (default & strict, text & json)
        empty_apa = tmp / "empty.txt"
        empty_apa.write_text("Plain prose without any statistics.\n", encoding="utf-8")
        for extra in ([], ["--strict"], ["--json", "--strict"]):
            p = run_cli(binary, ["check", str(empty_apa), *extra])
            assert p.returncode == 0 and p.stderr == b""
            if "--json" in extra:
                assert json.loads(p.stdout.decode("utf-8"))["summary"]["total"] == 0
            else:
                assert "total=0" in p.stdout.decode("utf-8")
            checks += 1

        # 3. Header-only CSV -> total 0, exit 0 (default & strict, text & json)
        hdr_csv = tmp / "header_only.csv"
        hdr_csv.write_text("test,df1,df2,stat,op,p\n", encoding="utf-8")
        for extra in ([], ["--strict"], ["--json", "--strict"]):
            p = run_cli(binary, ["table", str(hdr_csv), *extra])
            assert p.returncode == 0 and p.stderr == b""
            if "--json" in extra:
                assert json.loads(p.stdout.decode("utf-8"))["summary"]["total"] == 0
            else:
                assert "total=0" in p.stdout.decode("utf-8")
            checks += 1

        # 4. Incomplete-only APA & CSV: exit 0 default, exit 1 under --strict
        inc_apa = tmp / "inc.txt"
        inc_apa.write_text("r(20) = 1.25, p = .01.\n", encoding="utf-8")
        p_def = run_cli(binary, ["check", str(inc_apa)])
        p_str = run_cli(binary, ["check", str(inc_apa), "--strict"])
        assert p_def.returncode == 0 and p_str.returncode == 1
        assert "reason:" in p_def.stdout.decode("utf-8")
        checks += 2

        inc_csv = tmp / "inc.csv"
        inc_csv.write_text("test,df1,df2,stat,op,p\nr,20,,1.25,=,.01\n", encoding="utf-8")
        p_def = run_cli(binary, ["table", str(inc_csv), "--json"])
        p_str = run_cli(binary, ["table", str(inc_csv), "--json", "--strict"])
        assert p_def.returncode == 0 and p_str.returncode == 1
        j_inc = json.loads(p_str.stdout.decode("utf-8"))
        assert j_inc["results"][0]["p_point"] is None and j_inc["results"][0]["reason"]
        checks += 2

        # 4b. Gate 2 regression: malformed APA `p = ns.5` and standalone `ns.5` must return
        # Incomplete with reason and exit 1 under --strict, while valid `p = ns.` stays ok
        # and a semicolon-separated follow-up test is still recovered.
        for label, body in (
            ("p_eq_ns_5", "z = 1.96, p = ns.5; t(28) = 2.20, p = .036.\n"),
            ("bare_ns_5", "z = 1.96, ns.5; t(28) = 2.20, p = .036.\n"),
        ):
            f_ns = tmp / f"{label}.txt"
            f_ns.write_text(body, encoding="utf-8")
            p_ns = run_cli(binary, ["check", str(f_ns), "--strict", "--json"])
            assert p_ns.returncode == 1 and p_ns.stderr == b"", (
                f"{label}: expected exit 1, got rc={p_ns.returncode}, stderr={p_ns.stderr!r}"
            )
            j_ns = json.loads(p_ns.stdout.decode("utf-8"))
            assert len(j_ns["results"]) == 2
            assert j_ns["results"][0]["verdict"] == "Incomplete"
            assert j_ns["results"][0]["p_point"] is None
            assert isinstance(j_ns["results"][0]["reason"], str) and j_ns["results"][0]["reason"]
            assert j_ns["results"][1]["verdict"] == "Consistent"
            checks += 1

        f_ns_dot = tmp / "ns_dot_valid.txt"
        f_ns_dot.write_text("z = 0.50, p = ns.\nz = 0.50, ns.\n", encoding="utf-8")
        p_ns_dot = run_cli(binary, ["check", str(f_ns_dot), "--strict", "--json"])
        assert p_ns_dot.returncode == 0 and p_ns_dot.stderr == b""
        j_ns_dot = json.loads(p_ns_dot.stdout.decode("utf-8"))
        assert j_ns_dot["summary"]["total"] == 2 and j_ns_dot["summary"]["consistent"] == 2
        checks += 1

        # 4c. Gate 2 regression: real subprocess stdout broken-pipe (SIGPIPE) for both `check`
        # and `table` with restore_signals=True must exit 2 with diagnostic on stderr.
        for cmd_args in (
            ["check", str(ex_clean_apa)],
            ["table", str(ex_clean_csv)],
        ):
            r_fd, w_fd = os.pipe()
            os.close(r_fd)
            try:
                p_pipe = subprocess.run(
                    [str(binary), *cmd_args],
                    stdout=w_fd,
                    stderr=subprocess.PIPE,
                    restore_signals=True,
                    check=False,
                )
            finally:
                os.close(w_fd)
            err_s = p_pipe.stderr.decode("utf-8", "replace")
            assert p_pipe.returncode == 2, (
                f"broken pipe {cmd_args}: expected exit 2, got {p_pipe.returncode} (stderr={err_s!r})"
            )
            assert "stdout" in err_s.lower(), (
                f"broken pipe {cmd_args}: expected stdout diagnostic in stderr, got {err_s!r}"
            )
            checks += 1

        # 5. Exit 2 error conditions for BOTH check and table (stderr non-empty, stdout empty)
        bad_utf8 = tmp / "bad_utf8.txt"
        bad_utf8.write_bytes(b"t(28) = 2.20, p = .036 \xff\xfe\n")
        no_hdr_csv = tmp / "no_header.csv"
        no_hdr_csv.write_text("", encoding="utf-8")
        bad_struct_csv = tmp / "bad_struct.csv"
        bad_struct_csv.write_text(
            'test,df1,df2,stat,op,p\nz,,,1.96,=\nz,,,"1.96",=,.05\n',
            encoding="utf-8",
        )
        bad_cr_csv = tmp / "bad_cr.csv"
        bad_cr_csv.write_bytes(b"test,df1,df2,stat,op,p\rz,,,1.96,=,.05\n")

        err_cases: list[tuple[list[str], str]] = [
            ([], "missing command"),
            (["bogus", str(empty_apa)], "unknown command"),
            (["check"], "missing input"),
            (["table"], "missing input"),
            (["check", str(empty_apa), str(empty_apa)], "extra positional"),
            (["check", str(empty_apa), "--unknown"], "unknown option"),
            (["table", str(hdr_csv), "--unknown"], "unknown option"),
            (["check", str(empty_apa), "--json", "--json"], "duplicate"),
            (["table", str(hdr_csv), "--strict", "--strict"], "duplicate"),
            (["check", str(empty_apa), "--one-tailed", "--one-tailed"], "duplicate"),
            (["check", str(empty_apa), "--alpha", "0.05", "--alpha", "0.01"], "duplicate"),
            (["check", str(empty_apa), "--alpha"], "missing value"),
            (["table", str(hdr_csv), "--alpha", "0"], "strictly between 0 and 1"),
            (["table", str(hdr_csv), "--alpha", "1"], "strictly between 0 and 1"),
            (["check", str(empty_apa), "--alpha", "1e-2"], "invalid --alpha"),
            (["check", str(empty_apa), "--alpha", "0.99999999999999999999"], "strictly between 0 and 1"),
            (["check", str(tmp / "does_not_exist.txt")], "failed to read"),
            (["table", str(tmp / "does_not_exist.csv")], "failed to read"),
            (["check", str(tmp)], "failed to read"),
            (["table", str(tmp)], "failed to read"),
            (["check", str(bad_utf8)], "UTF-8"),
            (["table", str(bad_utf8)], "UTF-8"),
            (["table", str(no_hdr_csv)], "line 1"),
            (["table", str(bad_struct_csv)], "line 2"),
            (["table", str(bad_cr_csv)], "line 1"),
        ]
        for argv, needle in err_cases:
            p = run_cli(binary, argv)
            stderr_s = p.stderr.decode("utf-8", "replace")
            assert p.returncode == 2, f"args={argv}: expected exit 2, got {p.returncode} (stderr={stderr_s!r})"
            assert p.stdout == b"", f"args={argv}: expected empty stdout on exit 2, got {p.stdout!r}"
            assert needle.lower() in stderr_s.lower(), (
                f"args={argv}: expected {needle!r} in stderr, got {stderr_s!r}"
            )
            checks += 1

    print("=== Part 3: Native CLI End-to-End Verification (`check` & `table`) ===")
    print(f"Part 3 PASSED: {checks}/{checks} CLI scenarios passed (exit codes 0/1/2, text & JSON, strict, errors).\n")


def main() -> int:
    parser = argparse.ArgumentParser(description="statcheck R6 SciPy oracle & Native CLI verifier")
    parser.add_argument("--bin", dest="binary", default=None, help="Path to compiled statcheck native binary")
    args = parser.parse_args()

    repo_root = Path(__file__).resolve().parent.parent
    binary = resolve_binary(repo_root, args.binary)
    print(f"Using Native binary: {binary}\n")

    verify_300_numerical(binary)
    verify_30_consistency(binary)
    verify_cli_e2e(binary, repo_root)
    print("ALL R6 ORACLE & CLI CHECKS PASSED.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
