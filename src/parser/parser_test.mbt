///|
fn check_apa(
  text : String,
  config? : @interval.CheckConfig = @interval.CheckConfig::default(),
) -> Array[@interval.CheckResult] {
  parse_apa_text(text).map(e => @interval.check_entry(e, config))
}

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
test "R3 APA extraction, rounding, unicode, skippable clauses, local one-tailed and stopping boundaries" {
  // Five core PRD R3 valid statements + three incomplete statements
  let text =
    #|First: z = 3.29, p < .001.
    #|Second: z = 0.50, p = ns.
    #|Third: χ²(3, N = 80) = 7.82, p = .05.
    #|Fourth: t(24) = −2.10, p = .046.
    #|Fifth: t(19.6) = 2.09, p = .05.
    #|Invalid r: r(20) = 1.25, p = .01.
    #|Neg df: t(-5) = 2.10, p = .05.
    #|Missing p: F(2, 45) = 3.45.
    #|
  let res = check_apa(text)
  assert_eq(res.length(), 8)

  assert_eq(res[0].line, 1)
  assert_eq(res[0].verdict, ConsistentByRounding)
  assert_true((res[0].p_point.unwrap() - 0.00100187).abs() < 1.0e-7)
  assert_true((res[0].p_lo.unwrap() - 0.00098422).abs() < 1.0e-7)

  assert_eq(res[1].line, 2)
  assert_eq(res[1].verdict, Consistent)

  assert_eq(res[2].line, 3)
  assert_eq(res[2].test_kind, Some(Chi2))
  assert_eq(res[2].verdict, Consistent)

  assert_eq(res[3].line, 4)
  assert_eq(res[3].verdict, Consistent)

  assert_eq(res[4].line, 5)
  assert_eq(res[4].verdict, Consistent)

  assert_eq(res[5].verdict, Incomplete)
  assert_eq(res[6].verdict, Incomplete)
  assert_eq(res[7].verdict, Incomplete)

  // Unicode comparators, CRLF, 2 skippable effect sizes vs 3-clause limit, cross-sentence/line rejection
  let edge_text =
    "t(28) = 2.20, d = 0.81, SE = 0.12, p ≤ .04\r\n" +
    "t(28) = 2.20, d = 0.81, SE = 0.12, r2 = 0.15, p = .036\r\n" +
    "t(28) = 2.20. Later p = .036\r\n" +
    "t(28) = 2.20\r\np = .036\r\n" +
    "t(28) = 2.20; p = .036\r\n" +
    "one-tailed t(28) = 2.20, p = .018, and t(28) = 2.20, p = .036.\r\n" +
    "t(28) = 2.20, p = .018 (one-sided); t(28) = 2.20, p = .036.\r\n" +
    "Out of scope Q(3) = 5.20, p = .15 and isolated p = .04.\r\n"
  let edge = check_apa(edge_text)
  assert_eq(edge.length(), 9)
  assert_eq(edge[0].verdict, Consistent) // 2 skipped clauses + Unicode ≤
  assert_eq(edge[1].verdict, Incomplete) // 3 skipped clauses exceeds max 2
  assert_eq(edge[2].verdict, Incomplete) // period stops binding
  assert_eq(edge[3].verdict, Incomplete) // newline stops binding
  assert_eq(edge[4].verdict, Incomplete) // semicolon stops binding
  // Local one-tailed applies strictly to its own entry, not the adjacent entry
  assert_eq(edge[5].one_tailed, true)
  assert_eq(edge[5].verdict, Consistent)
  assert_eq(edge[6].one_tailed, false)
  assert_eq(edge[6].verdict, Consistent)
  assert_eq(edge[7].one_tailed, true)
  assert_eq(edge[7].verdict, Consistent)
  assert_eq(edge[8].one_tailed, false)
  assert_eq(edge[8].verdict, Consistent)
}

///|
test "R3 CSV parser handles BOM, CRLF, blank rows, boolean precedence, semantic Incomplete and structural errors" {
  let csv =
    "\u{feff} test , df1 , df2 , stat , op , p , one_tailed \r\n" +
    "z, , , 1.96, =, .05, false\r\n" +
    "   \t  \r\n" +
    "z, , , 1.96, =, .025, true\r\n" +
    "F, 2, 45, 3.45, =, .04, true\r\n" +
    "chi2, 3, , 7.82, ≤, .05, true\r\n" +
    "t, 28, , 2.20, ns, , \r\n" +
    "t, 28, 10, 2.20, =, .036, \r\n" +
    "t, 28, , 2.20, =, .036, maybe\r\n"
  let entries = parse_stat_csv(csv).unwrap()
  assert_eq(entries.length(), 7)
  // Physical line numbers preserved across blank row 3
  assert_eq(entries[0].line, 2)
  assert_eq(entries[1].line, 4)
  assert_eq(entries[6].line, 9)

  // Global one_tailed=true: row 1 explicit false overrides to two-tailed
  let cfg : @interval.CheckConfig = { alpha: 0.05, one_tailed: true }
  let results = entries.map(e => @interval.check_entry(e, cfg))
  assert_eq(results[0].one_tailed, false)
  assert_eq(results[0].verdict, Consistent)
  assert_eq(results[1].one_tailed, true)
  assert_eq(results[1].verdict, Consistent)
  // F and chi2 ignore one_tailed=true
  assert_eq(results[2].one_tailed, false)
  assert_eq(results[2].verdict, Consistent)
  assert_eq(results[3].one_tailed, false)
  assert_eq(results[3].verdict, Consistent)
  // t(28)=2.20, ns (global one_tailed=true -> p~0.018) -> DecisionError
  assert_eq(results[4].verdict, DecisionError)
  // Semantic errors produce Incomplete and continue parsing
  assert_eq(results[5].verdict, Incomplete) // df2 non-empty on t-test
  assert_eq(results[6].verdict, Incomplete) // invalid boolean 'maybe'

  // Header-only CSV -> empty Ok
  assert_eq(parse_stat_csv("test,df1,df2,stat,op,p\n").unwrap().length(), 0)

  // Structural errors report first offending line number
  assert_eq(
    parse_stat_csv("bad,header\n"),
    Err(CsvStructureError(1, "invalid CSV header: expected test,df1,df2,stat,op,p[,one_tailed]")),
  )
  match parse_stat_csv("test,df1,df2,stat,op,p\nz,,,1.96,=\n") {
    Err(CsvStructureError(line, _)) => assert_eq(line, 2)
    _ => fail("expected column count error on line 2")
  }
  match parse_stat_csv("test,df1,df2,stat,op,p\nz,,,\"1.96\",=,.05\n") {
    Err(CsvStructureError(line, _)) => assert_eq(line, 2)
    _ => fail("expected quote error on line 2")
  }
  match parse_stat_csv("test,df1,df2,stat,op,p\r") {
    Err(CsvStructureError(line, _)) => assert_eq(line, 1)
    _ => fail("expected bare CR error on line 1")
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
    ("test-error.R:t", "t(28) = 2.20, p = .03", T, Some(28.0), None, 2.20, true, false),
    // 2. test-decisionerror.R: t(28) = 2.20, p = .06 -> decision error
    ("test-decisionerror.R:t1", "t(28) = 2.20, p = .06", T, Some(28.0), None, 2.20, true, true),
    // 3. test-decisionerror.R: t(28) = 1.20, p = .03 -> reverse decision error
    ("test-decisionerror.R:t2", "t(28) = 1.20, p = .03", T, Some(28.0), None, 1.20, true, true),
    // 4. test-error.R: negative t error
    ("test-error.R:t_neg", "t(28) = -2.20, p = .03", T, Some(28.0), None, -2.20, true, false),
    // 5. test-error.R: standalone ns -> decision error
    ("test-error.R:t_ns", "t(28) = 2.20, ns", T, Some(28.0), None, 2.20, true, true),
    // 6. test-error.R: t(28) = 2.0, p < .05 -> consistent by rounding (t=2.048 gives p=.05)
    ("test-error.R:t_lt05", "t(28) = 2.0, p < .05", T, Some(28.0), None, 2.0, false, false),
    // 7. test-decisionerror.R: F(2, 28) = 22.20, p = .06 -> decision error
    ("test-decisionerror.R:F3", "F(2, 28) = 22.20, p = .06", F, Some(2.0), Some(28.0), 22.20, true, true),
    // 8. test-decisionerror.R: F(2, 28) = 2.20, p = .03 -> decision error
    ("test-decisionerror.R:F4", "F(2, 28) = 2.20, p = .03", F, Some(2.0), Some(28.0), 2.20, true, true),
    // 9. test-error.R: F(2, 28) = 2.20, p = .15 -> same-side non-sig error (p~0.1296)
    ("test-error.R:F", "F(2, 28) = 2.20, p = .15", F, Some(2.0), Some(28.0), 2.20, true, false),
    // 10. test-decisionerror.R: r(28) = .22, p = .03 -> decision error
    ("test-decisionerror.R:r5", "r(28) = .22, p = .03", R, Some(28.0), None, 0.22, true, true),
    // 11. test-decisionerror.R: r(28) = .52, p = .06 -> decision error
    ("test-decisionerror.R:r6", "r(28) = .52, p = .06", R, Some(28.0), None, 0.52, true, true),
    // 12. test-decisionerror.R: chi2(28) = 2.20, p = .03 -> decision error
    ("test-decisionerror.R:chi7", "chi2(28) = 2.20, p = .03", Chi2, Some(28.0), None, 2.20, true, true),
    // 13. test-decisionerror.R: chi2(28) = 52.20, p = .06 -> decision error
    ("test-decisionerror.R:chi8", "chi2(28) = 52.20, p = .06", Chi2, Some(28.0), None, 52.20, true, true),
    // 14. test-error.R: Z = -2.42, p = 0.016 -> consistent (no error)
    ("test-error.R:z_neg", " Z = -2.42, p = 0.016", Z, None, None, -2.42, false, false),
    // 15. test-decisionerror.R: z = 1.20, p = .03 -> decision error
    ("test-decisionerror.R:z9", " z = 1.20, p = .03", Z, None, None, 1.20, true, true),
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

///|
test "R3 adversarial APA and CSV boundaries preserve scoping, full numbers, recovery and first error line" {
  // Gate 1 regressions: thousands-separated number must NOT be truncated to 1 (and recovery continues)
  let comma_num = check_apa("z = 0, p = 1,000")
  assert_eq(comma_num.length(), 1)
  assert_eq(comma_num[0].verdict, Incomplete)
  let comma_then_ok = check_apa("z = 0, p = 1,000, t(28) = 2.20, p = .036")
  assert_eq(comma_then_ok.length(), 2)
  assert_eq(comma_then_ok[0].verdict, Incomplete)
  assert_eq(comma_then_ok[1].verdict, Consistent)

  // Immediate `(one-tailed)` without space after p-value
  let tight_hint = check_apa("t(28) = 2.20, p = .018(one-tailed)")
  assert_eq(tight_hint.length(), 1)
  assert_eq(tight_hint[0].one_tailed, true)
  assert_eq(tight_hint[0].verdict, Consistent)

  // Sentence-ending `!` and `?` do not corrupt p-value
  let excl = check_apa("z = 1.96, p = .05! Also z = 1.96, p = .05?")
  assert_eq(excl.length(), 2)
  assert_eq(excl[0].verdict, Consistent)
  assert_eq(excl[1].verdict, Consistent)

  // Gate 2 regression: malformed `ns.5` (both `p = ns.5` and standalone `ns.5`) must NOT
  // truncate to `ns`; must return Incomplete with reason and still recover following tests,
  // while preserving valid sentence-ending `p = ns.` and `ns.`.
  let ns_bad_eq = check_apa("z = 1.96, p = ns.5; t(28) = 2.20, p = .036.")
  assert_eq(ns_bad_eq.length(), 2)
  assert_eq(ns_bad_eq[0].verdict, Incomplete)
  assert_true(ns_bad_eq[0].reason is Some(_))
  assert_eq(ns_bad_eq[1].test_kind, Some(T))
  assert_eq(ns_bad_eq[1].verdict, Consistent)

  let ns_bad_bare = check_apa("z = 1.96, ns.5; t(28) = 2.20, p = .036.")
  assert_eq(ns_bad_bare.length(), 2)
  assert_eq(ns_bad_bare[0].verdict, Incomplete)
  assert_true(ns_bad_bare[0].reason is Some(_))
  assert_eq(ns_bad_bare[1].test_kind, Some(T))
  assert_eq(ns_bad_bare[1].verdict, Consistent)

  let ns_good_dot = check_apa(
    "z = 0.50, p = ns. Also z = 0.50, ns. And z = 1.96, p = ns; t(28) = 2.20, p = .036.",
  )
  assert_eq(ns_good_dot.length(), 4)
  assert_eq(ns_good_dot[0].verdict, Consistent)
  assert_eq(ns_good_dot[1].verdict, Consistent)
  assert_eq(ns_good_dot[2].verdict, ConsistentByRounding)
  assert_eq(ns_good_dot[3].verdict, Consistent)

  // Missing p-value or stat immediately followed by next test: preserve first Incomplete + recover second
  let recov = check_apa("z = 1.96, p = t(28) = 2.20, p = .036")
  assert_eq(recov.length(), 2)
  assert_eq(recov[0].test_kind, Some(Z))
  assert_eq(recov[0].verdict, Incomplete)
  assert_eq(recov[1].test_kind, Some(T))
  assert_eq(recov[1].verdict, Consistent)
  let recov_one = check_apa("z = 1.96, p = one-tailed t(28) = 2.20, p = .018")
  assert_eq(recov_one.length(), 2)
  assert_eq(recov_one[0].verdict, Incomplete)
  assert_eq(recov_one[1].one_tailed, true)
  assert_eq(recov_one[1].verdict, Consistent)
  let recov_stat = check_apa("t(28) = t(28) = 2.20, p = .036")
  assert_eq(recov_stat.length(), 2)
  assert_eq(recov_stat[0].verdict, Incomplete)
  assert_eq(recov_stat[1].verdict, Consistent)

  // `, one-tailed` followed by a new test belongs to the NEXT test, not the previous one
  let scoped = check_apa(
    "t(28) = 2.20, p = .036, one-tailed t(28) = 2.20, p = .018.",
  )
  assert_eq(scoped.length(), 2)
  assert_eq(scoped[0].one_tailed, false)
  assert_eq(scoped[0].verdict, Consistent)
  assert_eq(scoped[1].one_tailed, true)
  assert_eq(scoped[1].verdict, Consistent)

  // Comma suffix one-tailed inside parens + malformed skeletons continue scanning
  let mixed = check_apa(
    "(t(28) = 2.20, p = .018, one-tailed); chi2(3, N = 0) = 7.82, p = .05; z(10) = 1.96, p = .05; t = 2.20, p = .036; t(28) = 2.20, p = 1.5; z = 1.96, p = .05.",
  )
  assert_eq(mixed.length(), 6)
  assert_eq(mixed[0].one_tailed, true)
  assert_eq(mixed[0].verdict, Consistent)
  assert_eq(mixed[1].verdict, Incomplete) // N = 0 invalid
  assert_eq(mixed[2].verdict, Incomplete) // z with df invalid
  assert_eq(mixed[3].verdict, Incomplete) // t missing df
  assert_eq(mixed[4].verdict, Incomplete) // p = 1.5 > 1
  assert_eq(mixed[5].verdict, Consistent) // scanning recovered cleanly

  // Gate 1 CSV first-error-line regressions (asserting both line number and reason):
  // (a) line 2 missing column + line 3 quote -> must report line 2 column count error
  match
    parse_stat_csv(
      "test,df1,df2,stat,op,p\nz,,,1.96,=\nz,,,\"1.96\",=,.05\n",
    ) {
    Err(CsvStructureError(line, msg)) => {
      assert_eq(line, 2)
      assert_true(msg.contains("expected 6 columns"))
    }
    _ => fail("expected column count error on line 2 first")
  }
  // (b) line 1 bad header + line 2 quote -> must report line 1 header error
  match parse_stat_csv("bad,header\nz,,,\"1.96\",=,.05\n") {
    Err(CsvStructureError(line, msg)) => {
      assert_eq(line, 1)
      assert_true(msg.contains("invalid CSV header"))
    }
    _ => fail("expected bad header error on line 1 first")
  }

  // CSV: ns with non-empty p -> Incomplete; chi2 with df2 -> Incomplete
  let csv =
    "test,df1,df2,stat,op,p\n" +
    "t,28,,2.20,ns,.05\n" +
    "chi2,3,80,7.82,=,.05\n" +
    "r,20.5,,0.45,=,.04\n"
  let rows = parse_stat_csv(csv).unwrap().map(e => {
    @interval.check_entry(e, @interval.CheckConfig::default())
  })
  assert_eq(rows.length(), 3)
  assert_eq(rows[0].verdict, Incomplete)
  assert_eq(rows[1].verdict, Incomplete)
  assert_eq(rows[2].verdict, Incomplete)
}
