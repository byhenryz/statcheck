///|
fn check_apa(
  text : String,
  config~ : @interval.CheckConfig = @interval.CheckConfig::default(),
) -> Array[@interval.CheckResult] {
  @parser.parse_apa_text(text).map(e => @interval.check_entry(e, config))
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
  let edge_text = "t(28) = 2.20, d = 0.81, SE = 0.12, p ≤ .04\r\n" +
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
  let csv = "\u{feff} test , df1 , df2 , stat , op , p , one_tailed \r\n" +
    "z, , , 1.96, =, .05, false\r\n" +
    "   \t  \r\n" +
    "z, , , 1.96, =, .025, true\r\n" +
    "F, 2, 45, 3.45, =, .04, true\r\n" +
    "chi2, 3, , 7.82, ≤, .05, true\r\n" +
    "t, 28, , 2.20, ns, , \r\n" +
    "t, 28, 10, 2.20, =, .036, \r\n" +
    "t, 28, , 2.20, =, .036, maybe\r\n"
  let entries = @parser.parse_stat_csv(csv).unwrap()
  assert_eq(entries.length(), 7)
  // Physical line numbers preserved across blank row 3
  assert_eq(entries[0].line, 2)
  assert_eq(entries[1].line, 4)
  assert_eq(entries[6].line, 9)

  // Global one_tailed=true: row 1 explicit false overrides to two-tailed
  let cfg : @interval.CheckConfig = { alpha: 0.05, one_tailed: true, }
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
  assert_eq(
    @parser.parse_stat_csv("test,df1,df2,stat,op,p\n").unwrap().length(),
    0,
  )

  // Structural errors report first offending line number
  assert_eq(
    @parser.parse_stat_csv("bad,header\n"),
    Err(
      @parser.CsvStructureError(
        1, "invalid CSV header: expected test,df1,df2,stat,op,p[,one_tailed]",
      ),
    ),
  )
  match @parser.parse_stat_csv("test,df1,df2,stat,op,p\nz,,,1.96,=\n") {
    Err(@parser.CsvStructureError(line, _)) => assert_eq(line, 2)
    _ => fail("expected column count error on line 2")
  }
  match @parser.parse_stat_csv("test,df1,df2,stat,op,p\nz,,,\"1.96\",=,.05\n") {
    Err(@parser.CsvStructureError(line, _)) => assert_eq(line, 2)
    _ => fail("expected quote error on line 2")
  }
  match @parser.parse_stat_csv("test,df1,df2,stat,op,p\r") {
    Err(@parser.CsvStructureError(line, _)) => assert_eq(line, 1)
    _ => fail("expected bare CR error on line 1")
  }
}

// The upstream-derived R5 suite is in r_statcheck_golden_test.mbt.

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
    @parser.parse_stat_csv(
      "test,df1,df2,stat,op,p\nz,,,1.96,=\nz,,,\"1.96\",=,.05\n",
    ) {
    Err(@parser.CsvStructureError(line, msg)) => {
      assert_eq(line, 2)
      assert_true(msg.contains("expected 6 columns"))
    }
    _ => fail("expected column count error on line 2 first")
  }
  // (b) line 1 bad header + line 2 quote -> must report line 1 header error
  match @parser.parse_stat_csv("bad,header\nz,,,\"1.96\",=,.05\n") {
    Err(@parser.CsvStructureError(line, msg)) => {
      assert_eq(line, 1)
      assert_true(msg.contains("invalid CSV header"))
    }
    _ => fail("expected bad header error on line 1 first")
  }

  // CSV: ns with non-empty p -> Incomplete; chi2 with df2 -> Incomplete
  let csv = "test,df1,df2,stat,op,p\n" +
    "t,28,,2.20,ns,.05\n" +
    "chi2,3,80,7.82,=,.05\n" +
    "r,20.5,,0.45,=,.04\n"
  let rows = @parser.parse_stat_csv(csv)
    .unwrap()
    .map(e => @interval.check_entry(e, @interval.CheckConfig::default()))
  assert_eq(rows.length(), 3)
  assert_eq(rows[0].verdict, Incomplete)
  assert_eq(rows[1].verdict, Incomplete)
  assert_eq(rows[2].verdict, Incomplete)
}
