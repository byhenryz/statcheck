// SPDX-License-Identifier: GPL-3.0-only
//
// Adapted from R statcheck 1.6.1 test fixtures
// (https://github.com/cran/statcheck/tree/c4b90b10b79e27707e9568a2a5ba5fb47d554af2).
//
// Upstream copyright and license notice (verbatim from inst/COPYRIGHT.txt):
//   statcheck: Extract statistics from articles and recompute p-values
//   Copyright (C) <2020>  <Michèle B. Nuijten & Sacha Epskamp>
//   (CRAN DESCRIPTION authors: Michele B. Nuijten, Sacha Epskamp, and contributors)
//
// Modified work copyright (C) 2026 Hengrui Zhang (byhenryz).
//
// This file is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, version 3 (GPL-3.0-only).
//
// This file is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this repository in LICENSES/GPL-3.0-only.txt.  If not, see
// <https://www.gnu.org/licenses/>.
//
// Modification notices (GPLv3 Section 5(a)):
// - 2026-11-30: selected APA fixtures from tests/testthat/{test-error.R,
//   test-decisionerror.R,test-extract-t-tests.R}, translated assertions into
//   MoonBit, mapped upstream error/decision_error flags, and added project
//   boundary assertions.
// - 2026-12-03: moved this suite from parser_test.mbt into an isolated
//   GPL-3.0-only test file with SPDX header and license texts.
// - 2026-12-04: carried verbatim upstream copyright and warranty notices from
//   inst/COPYRIGHT.txt into this file, LICENSES/R-statcheck-COPYRIGHT.txt, and
//   THIRD_PARTY_NOTICES.md.
// - 2026-12-27: formatted with MoonBit 1.0.0-rc3 `moon fmt`.
//
// See LICENSES/R-statcheck-COPYRIGHT.txt, LICENSES/GPL-3.0-only.txt, and
// THIRD_PARTY_NOTICES.md at the repository root.

///|
/// Map a non-Incomplete verdict to R statcheck's (error, decision_error) pair.
/// Returns None for Incomplete so missing/invalid entries never masquerade as consistent.
fn verdict_to_r_flags(v : @interval.Verdict) -> (Bool, Bool)? {
  match v {
    Consistent | ConsistentByRounding => Some((false, false))
    Inconsistent => Some((true, false))
    DecisionError => Some((true, true))
    Incomplete => None
  }
}

///|
/// R5: 15 upstream golden cases traced to cran/statcheck 1.6.1
/// (commit c4b90b10b79e27707e9568a2a5ba5fb47d554af2, tests/testthat/*.R).
/// Upstream config: alpha = 0.05, pEqualAlphaSig = FALSE, pZeroError = FALSE.
/// Semantic differences documented in comments and verified separately:
/// - For `t(28) = 2.20, p = .05`: R 1.6.1 evaluates reported point 0.05 as non-sig
///   (DecisionError), whereas statcheck PRD §2 treats `=` as closed rounding interval
///   [0.045, 0.055] crossing alpha -> Inconsistent (verified below).
test "R5 15 golden cases match R statcheck 1.6.1 extraction and error/decision_error flags" {
  // (source_citation, apa_text, expected_count, expected_kind, df1, df2, stat, error, decision_error)
  let single_cases : Array[
    (String, String, @interval.TestKind, Double?, Double?, Double, Bool, Bool),
  ] = [
    // 1. test-extract-t-tests.R & test-error.R: t(28) = 2.20, p = .03 -> same-side error
    (
      "test-error.R:t",
      "t(28) = 2.20, p = .03",
      T,
      Some(28.0),
      None,
      2.20,
      true,
      false,
    ),
    // 2. test-decisionerror.R: t(28) = 2.20, p = .06 -> decision error
    (
      "test-decisionerror.R:t1",
      "t(28) = 2.20, p = .06",
      T,
      Some(28.0),
      None,
      2.20,
      true,
      true,
    ),
    // 3. test-decisionerror.R: t(28) = 1.20, p = .03 -> reverse decision error
    (
      "test-decisionerror.R:t2",
      "t(28) = 1.20, p = .03",
      T,
      Some(28.0),
      None,
      1.20,
      true,
      true,
    ),
    // 4. test-error.R: negative t error
    (
      "test-error.R:t_neg",
      "t(28) = -2.20, p = .03",
      T,
      Some(28.0),
      None,
      -2.20,
      true,
      false,
    ),
    // 5. test-error.R: standalone ns -> decision error
    (
      "test-error.R:t_ns",
      "t(28) = 2.20, ns",
      T,
      Some(28.0),
      None,
      2.20,
      true,
      true,
    ),
    // 6. test-error.R: t(28) = 2.0, p < .05 -> consistent by rounding (t=2.048 gives p=.05)
    (
      "test-error.R:t_lt05",
      "t(28) = 2.0, p < .05",
      T,
      Some(28.0),
      None,
      2.0,
      false,
      false,
    ),
    // 7. test-decisionerror.R: F(2, 28) = 22.20, p = .06 -> decision error
    (
      "test-decisionerror.R:F3",
      "F(2, 28) = 22.20, p = .06",
      F,
      Some(2.0),
      Some(28.0),
      22.20,
      true,
      true,
    ),
    // 8. test-decisionerror.R: F(2, 28) = 2.20, p = .03 -> decision error
    (
      "test-decisionerror.R:F4",
      "F(2, 28) = 2.20, p = .03",
      F,
      Some(2.0),
      Some(28.0),
      2.20,
      true,
      true,
    ),
    // 9. test-error.R: F(2, 28) = 2.20, p = .15 -> same-side non-sig error (p~0.1296)
    (
      "test-error.R:F",
      "F(2, 28) = 2.20, p = .15",
      F,
      Some(2.0),
      Some(28.0),
      2.20,
      true,
      false,
    ),
    // 10. test-decisionerror.R: r(28) = .22, p = .03 -> decision error
    (
      "test-decisionerror.R:r5",
      "r(28) = .22, p = .03",
      R,
      Some(28.0),
      None,
      0.22,
      true,
      true,
    ),
    // 11. test-decisionerror.R: r(28) = .52, p = .06 -> decision error
    (
      "test-decisionerror.R:r6",
      "r(28) = .52, p = .06",
      R,
      Some(28.0),
      None,
      0.52,
      true,
      true,
    ),
    // 12. test-decisionerror.R: chi2(28) = 2.20, p = .03 -> decision error
    (
      "test-decisionerror.R:chi7",
      "chi2(28) = 2.20, p = .03",
      Chi2,
      Some(28.0),
      None,
      2.20,
      true,
      true,
    ),
    // 13. test-decisionerror.R: chi2(28) = 52.20, p = .06 -> decision error
    (
      "test-decisionerror.R:chi8",
      "chi2(28) = 52.20, p = .06",
      Chi2,
      Some(28.0),
      None,
      52.20,
      true,
      true,
    ),
    // 14. test-error.R: Z = -2.42, p = 0.016 -> consistent (no error)
    (
      "test-error.R:z_neg",
      " Z = -2.42, p = 0.016",
      Z,
      None,
      None,
      -2.42,
      false,
      false,
    ),
    // 15. test-decisionerror.R: z = 1.20, p = .03 -> decision error
    (
      "test-decisionerror.R:z9",
      " z = 1.20, p = .03",
      Z,
      None,
      None,
      1.20,
      true,
      true,
    ),
  ]

  for item in single_cases {
    let (_src, apa, kind, df1, df2, stat, exp_err, exp_dec) = item
    let out = check_apa(apa)
    assert_eq(out.length(), 1)
    assert_eq(out[0].test_kind, Some(kind))
    assert_eq(out[0].df1, df1)
    assert_eq(out[0].df2, df2)
    assert_eq(out[0].stat, Some(stat))
    assert_eq(verdict_to_r_flags(out[0].verdict), Some((exp_err, exp_dec)))
  }

  // Multi-test sentence from test-extract-t-tests.R & spacing variation
  let multi = check_apa(
    "Both effects were very significant, t(28) = 2.20, p = .03, t(28) = 1.23, p = .04.",
  )
  assert_eq(multi.length(), 2)
  assert_eq(verdict_to_r_flags(multi[0].verdict), Some((true, false)))
  assert_eq(verdict_to_r_flags(multi[1].verdict), Some((true, true)))

  let spaced = check_apa(" t ( 28 ) = 2.20 , p = .03\nt(28)=2.20,p=.03\n")
  assert_eq(spaced.length(), 2)
  assert_eq(spaced[0].df1, Some(28.0))
  assert_eq(spaced[1].df1, Some(28.0))

  // Local one-tailed case: t(28) = 2.20, p = .018 (one-tailed) -> consistent (false, false)
  let one_t = check_apa("t(28) = 2.20, p = .018 (one-tailed)")
  assert_eq(one_t.length(), 1)
  assert_eq(one_t[0].one_tailed, true)
  assert_eq(verdict_to_r_flags(one_t[0].verdict), Some((false, false)))

  // p = .05 boundary cases:
  // (a) R 1.6.1 regex.R requires a leading character before z/Z; "Result: Z = 1.96, p = .05"
  //     and critical t(28) = 2.0484, p = .05 (qt(.05/2, 28)) are consistent in both R 1.6.1 and statcheck.
  let p05_z = check_apa("Result: Z = 1.96, p = .05")
  assert_eq(p05_z.length(), 1)
  assert_eq(verdict_to_r_flags(p05_z[0].verdict), Some((false, false)))
  let p05_t = check_apa("t(28) = 2.0484, p = .05")
  assert_eq(p05_t.length(), 1)
  assert_eq(verdict_to_r_flags(p05_t[0].verdict), Some((false, false)))
  // (b) MoonBit APA extension: line-start z without leading space is also extracted cleanly.
  let p05_z_start = check_apa("z = 1.96, p = .05")
  assert_eq(p05_z_start.length(), 1)
  assert_eq(p05_z_start[0].verdict, Consistent)
  // Verify Incomplete is excluded from the R (error, decision_error) mapping
  assert_eq(verdict_to_r_flags(Incomplete), None)
  // (c) Documented semantic difference: t(28) = 2.20, p = .05 has reported interval [0.045, 0.055]
  // crossing alpha = 0.05 -> PRD §2 requires Inconsistent (true/false), whereas R 1.6.1
  // (pEqualAlphaSig=FALSE) reports DecisionError (true/true).
  let p05_diff = check_apa("t(28) = 2.20, p = .05")
  assert_eq(p05_diff.length(), 1)
  assert_eq(p05_diff[0].verdict, Inconsistent)
  assert_eq(verdict_to_r_flags(p05_diff[0].verdict), Some((true, false)))
}
