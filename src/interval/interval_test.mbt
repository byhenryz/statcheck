///|
fn make_entry(
  kind : @interval.TestKind,
  df1 : String?,
  df2 : String?,
  stat : String,
  op : @interval.CompareOp,
  p : String?,
  tail~ : @interval.TailSpec = Default,
) -> @interval.StatEntry {
  {
    line: 1,
    snippet: "",
    test_kind: Some(kind),
    df1_raw: df1,
    df2_raw: df2,
    stat_raw: Some(stat),
    op: Some(op),
    p_raw: p,
    tail,
    parse_error: None,
  }
}

///|
test "R1 decision error, same-side inconsistency, bidirectional reversal and crossing alpha" {
  let cfg = @interval.CheckConfig::default()
  // t(28) = 2.20, p = .40 -> DecisionError
  let r1a = @interval.check_entry(
    make_entry(T, Some("28"), None, "2.20", Eq, Some(".40")),
    cfg,
  )
  assert_eq(r1a.verdict, DecisionError)
  assert_true((r1a.p_point.unwrap() - 0.03622548).abs() < 1.0e-7)
  assert_true(r1a.p_lo.unwrap() < r1a.p_point.unwrap())
  assert_true(r1a.p_point.unwrap() < r1a.p_hi.unwrap())

  // F(2, 45) = 3.45, p = .01 -> Inconsistent (both < 0.05)
  let r1b = @interval.check_entry(
    make_entry(F, Some("2"), Some("45"), "3.45", Eq, Some(".01")),
    cfg,
  )
  assert_eq(r1b.verdict, Inconsistent)
  assert_true((r1b.p_point.unwrap() - 0.04036603).abs() < 1.0e-7)

  // Reverse direction DecisionError: reported significant (< .05), recomputed non-sig (>= .05)
  assert_eq(
    @interval.classify_intervals(
      0.08,
      0.075,
      0.085,
      { lo: 0.0, lo_closed: true, hi: 0.05, hi_closed: false, },
      0.05,
    ),
    DecisionError,
  )
  // Recomputed crosses alpha, reported non-sig -> Inconsistent (not DecisionError)
  assert_eq(
    @interval.classify_intervals(
      0.049,
      0.048,
      0.051,
      @interval.Interval::closed(0.2, 0.25),
      0.05,
    ),
    Inconsistent,
  )
  // Reported '=' precision covers alpha ([0.045, 0.055]), disjoint from recomputed [0.01, 0.02] -> Inconsistent
  assert_eq(
    @interval.classify_intervals(
      0.015,
      0.01,
      0.02,
      @interval.Interval::closed(0.045, 0.055),
      0.05,
    ),
    Inconsistent,
  )
}

///|
test "R2 rounding boundary, open/closed comparator at p=alpha, q=0/1, crossing zero and r=+-1" {
  let cfg = @interval.CheckConfig::default()
  // t(28) = 2.15, p = .04 -> Consistent
  let c1 = @interval.check_entry(
    make_entry(T, Some("28"), None, "2.15", Eq, Some(".04")),
    cfg,
  )
  assert_eq(c1.verdict, Consistent)

  // t(28) = 2.10, p = .05 -> ConsistentByRounding (p_point ~ 0.044863, p_hi ~ 0.045340)
  let c2 = @interval.check_entry(
    make_entry(T, Some("28"), None, "2.10", Eq, Some(".05")),
    cfg,
  )
  assert_eq(c2.verdict, ConsistentByRounding)
  assert_true((c2.p_point.unwrap() - 0.044863).abs() < 1.0e-5)
  assert_true((c2.p_hi.unwrap() - 0.045340).abs() < 1.0e-5)

  // Direct comparator tests on recomputed singleton {.05}
  assert_eq(
    @interval.classify_intervals(
      0.05,
      0.05,
      0.05,
      { lo: 0.0, lo_closed: true, hi: 0.05, hi_closed: false, },
      0.05,
    ),
    DecisionError,
  )
  assert_eq(
    @interval.classify_intervals(
      0.05,
      0.05,
      0.05,
      @interval.Interval::closed(0.0, 0.05),
      0.05,
    ),
    Consistent,
  )
  assert_eq(
    @interval.classify_intervals(
      0.05,
      0.05,
      0.05,
      { lo: 0.05, lo_closed: false, hi: 1.0, hi_closed: true, },
      0.05,
    ),
    Inconsistent,
  )
  assert_eq(
    @interval.classify_intervals(
      0.05,
      0.05,
      0.05,
      @interval.Interval::closed(0.05, 1.0),
      0.05,
    ),
    Consistent,
  )

  // q = 0 and q = 1 open/closed endpoints
  // p < 0 -> empty report set -> Inconsistent (never DecisionError)
  let lt0 = @interval.check_entry(
    make_entry(T, Some("28"), None, "2.20", Lt, Some("0")),
    cfg,
  )
  assert_eq(lt0.verdict, Inconsistent)
  // p > 1 -> empty report set -> Inconsistent
  let gt1 = @interval.check_entry(
    make_entry(T, Some("28"), None, "2.20", Gt, Some("1")),
    cfg,
  )
  assert_eq(gt1.verdict, Inconsistent)
  // r = 1.00, p <= 0 -> singleton {0} contains p_point=0 -> Consistent
  let r_one = @interval.check_entry(
    make_entry(R, Some("20"), None, "1.00", Le, Some("0")),
    cfg,
  )
  assert_eq(r_one.verdict, Consistent)
  assert_eq(r_one.p_point, Some(0.0))
  assert_eq(r_one.p_lo, Some(0.0))
  // r = -1, p = 0.00 -> Consistent
  let r_neg_one = @interval.check_entry(
    make_entry(R, Some("20"), None, "-1", Eq, Some("0.00")),
    cfg,
  )
  assert_eq(r_neg_one.verdict, Consistent)
  assert_eq(r_neg_one.p_point, Some(0.0))
  // Stat interval crossing zero: t(20) = 0 (0 dec -> [-0.5, +0.5]) -> mag_min=0 (p_hi=1.0), mag_max=0.5 (p_lo~0.6225)
  let cross0 = @interval.check_entry(
    make_entry(T, Some("20"), None, "0", Eq, Some(".70")),
    cfg,
  )
  assert_eq(cross0.p_point, Some(1.0))
  assert_eq(cross0.p_hi, Some(1.0))
  assert_true(cross0.p_lo.unwrap() < 0.65 && cross0.p_lo.unwrap() > 0.60)
  assert_eq(cross0.verdict, ConsistentByRounding)
  // F(2, 20) = 0 clamped at 0 -> [0, 0.5] -> p_hi = 1.0
  let f_zero = @interval.check_entry(
    make_entry(F, Some("2"), Some("20"), "0", Ge, Some("1")),
    cfg,
  )
  assert_eq(f_zero.p_point, Some(1.0))
  assert_eq(f_zero.p_hi, Some(1.0))
  assert_eq(f_zero.verdict, Consistent)
}

///|
test "DecimalLiteral domain checks, precision collapse and tail precedence" {
  // Interior decimal exceeding 1 only past float precision is rejected as Incomplete
  let bad_r = @interval.check_entry(
    make_entry(R, Some("20"), None, "1.00000000000000000001", Eq, Some(".01")),
    @interval.CheckConfig::default(),
  )
  assert_eq(bad_r.verdict, Incomplete)
  // Collapsed stat rounding endpoints (1e18 with integer h=0.5 collapses in Double)
  let collapsed = @interval.check_entry(
    make_entry(Z, None, None, "1000000000000000000", Eq, Some(".01")),
    @interval.CheckConfig::default(),
  )
  assert_eq(collapsed.verdict, Incomplete)
  // Tail precedence: CSV Explicit(false) overrides global one_tailed=true
  let global_one : @interval.CheckConfig = { alpha: 0.05, one_tailed: true, }
  let res_csv_false = @interval.check_entry(
    make_entry(Z, None, None, "1.96", Eq, Some(".05"), tail=Explicit(false)),
    global_one,
  )
  assert_eq(res_csv_false.one_tailed, false)
  assert_eq(res_csv_false.verdict, Consistent)
  // F ignores one-tailed flag
  let res_f = @interval.check_entry(
    make_entry(
      F,
      Some("2"),
      Some("45"),
      "3.45",
      Eq,
      Some(".04"),
      tail=LocalOneTailed,
    ),
    global_one,
  )
  assert_eq(res_f.one_tailed, false)
  assert_eq(res_f.verdict, Consistent)
}
