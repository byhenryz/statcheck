///|
struct Rng {
  mut state : UInt
}

///|
fn Rng::next_u32(self : Rng) -> UInt {
  self.state = self.state * 1664525U + 1013904223U
  self.state
}

///|
fn Rng::unit(self : Rng) -> Double {
  (self.next_u32() >> 8).to_double() / 16777216.0
}

///|
fn Rng::range(self : Rng, lo : Double, hi : Double) -> Double {
  lo + (hi - lo) * self.unit()
}

///|
test "R4 exact endpoints and analytic reference values for all five distributions" {
  // Exact zero and boundary endpoints
  assert_eq(t_pvalue(0.0, 28.0, false), Ok(1.0))
  assert_eq(t_pvalue(0.0, 28.0, true), Ok(0.5))
  assert_eq(z_pvalue(0.0, false), Ok(1.0))
  assert_eq(z_pvalue(0.0, true), Ok(0.5))
  assert_eq(f_pvalue(0.0, 2.0, 45.0), Ok(1.0))
  assert_eq(chi2_pvalue(0.0, 3.0), Ok(1.0))
  assert_eq(r_pvalue(0.0, 20.0, false), Ok(1.0))
  assert_eq(r_pvalue(0.0, 20.0, true), Ok(0.5))
  assert_eq(r_pvalue(1.0, 20.0, false), Ok(0.0))
  assert_eq(r_pvalue(-1.0, 20.0, true), Ok(0.0))

  // Closed-form analytic checks:
  // chi2(df=2) has exact survival function exp(-x / 2)
  let c2 = chi2_pvalue(4.0, 2.0).unwrap()
  assert_true((c2 - @math.exp(-2.0)).abs() < 1.0e-14)
  // t(df=1) is Cauchy: two-tailed p(1.0) = 0.5 exactly
  let t1 = t_pvalue(1.0, 1.0, false).unwrap()
  assert_true((t1 - 0.5).abs() < 1.0e-14)
  // F(2, 2) has exact survival function 1 / (1 + F)
  let f22 = f_pvalue(3.0, 2.0, 2.0).unwrap()
  assert_true((f22 - 0.25).abs() < 1.0e-14)
  // Spot check PRD R1/R2/R3 known SciPy reference points
  assert_true((t_pvalue(2.20, 28.0, false).unwrap() - 0.0362254837).abs() < 1.0e-8)
  assert_true((f_pvalue(3.45, 2.0, 45.0).unwrap() - 0.0403660266).abs() < 1.0e-8)
  assert_true((z_pvalue(3.29, false).unwrap() - 0.0010018725).abs() < 1.0e-8)
}

///|
test "R4 deterministic extreme tails, large df=10000, invalid domains and precision limits" {
  // Extreme tails near 1e-12 across all five families verified to < 1e-11 relative error vs SciPy 1.18.0
  let p_t = t_pvalue(7.1, 10000.0, false).unwrap()
  assert_true((p_t - 1.3324320532245465e-12).abs() / 1.3324320532245465e-12 < 1.0e-11)
  let p_f = f_pvalue(50.5, 1.0, 10000.0).unwrap()
  assert_true((p_f - 1.2730004384431119e-12).abs() / 1.2730004384431119e-12 < 1.0e-11)
  let p_f_big = f_pvalue(1.22, 5000.0, 5000.0).unwrap()
  assert_true((p_f_big - 1.0756344433384422e-12).abs() / 1.0756344433384422e-12 < 1.0e-11)
  let p_c = chi2_pvalue(11050.0, 10000.0).unwrap()
  assert_true((p_c - 3.378269598955999e-13).abs() / 3.378269598955999e-13 < 1.0e-11)
  let p_z = z_pvalue(7.0, false).unwrap()
  assert_true((p_z - 2.55962508777167e-12).abs() / 2.55962508777167e-12 < 1.0e-11)
  let p_r = r_pvalue(0.071, 10000.0, false).unwrap()
  assert_true((p_r - 1.1706076958776005e-12).abs() / 1.1706076958776005e-12 < 1.0e-11)

  // Invalid domain errors
  assert_true(t_pvalue(1.0, 0.0, false) is Err(InvalidParameter(_)))
  assert_true(t_pvalue(1.0, -5.0, false) is Err(InvalidParameter(_)))
  assert_true(t_pvalue(0.0 / 0.0, 10.0, false) is Err(InvalidParameter(_)))
  assert_true(f_pvalue(-0.1, 2.0, 10.0) is Err(InvalidParameter(_)))
  assert_true(f_pvalue(1.0, 0.0, 10.0) is Err(InvalidParameter(_)))
  assert_true(f_pvalue(1.0, 2.0, -1.0) is Err(InvalidParameter(_)))
  assert_true(chi2_pvalue(-1.0, 3.0) is Err(InvalidParameter(_)))
  assert_true(chi2_pvalue(1.0, 0.0) is Err(InvalidParameter(_)))
  assert_true(z_pvalue(1.0 / 0.0, false) is Err(InvalidParameter(_)))
  assert_true(r_pvalue(1.01, 20.0, false) is Err(InvalidParameter(_)))
  assert_true(r_pvalue(-1.01, 20.0, false) is Err(InvalidParameter(_)))
  assert_true(r_pvalue(0.5, 20.5, false) is Err(InvalidParameter(_)))
  assert_true(r_pvalue(0.5, 0.0, false) is Err(InvalidParameter(_)))

  // Controlled convergence failure & precision exhaustion
  assert_true(
    beta_inc_xy_limited(500.0, 500.0, 0.5, 0.5, 1) is Err(DidNotConverge(_)),
  )
  assert_true(gamma_q_limited(500.0, 510.0, 1) is Err(DidNotConverge(_)))
  assert_true(z_pvalue(40.0, false) is Err(PrecisionExhausted(_)))
  assert_true(chi2_pvalue(2000.0, 2.0) is Err(PrecisionExhausted(_)))
  assert_true(z_pvalue(1.0e-20, false) is Err(PrecisionExhausted(_)))
}

///|
test "R4 200 seeded property tests across all five test families (40 each)" {
  let rng : Rng = { state: 0x57A7C4E1U }
  let dfs = [0.5, 1.0, 2.0, 5.5, 12.0, 28.4, 100.0, 1000.0, 10000.0]
  let int_dfs = [1.0, 2.0, 5.0, 15.0, 40.0, 200.0, 2000.0, 10000.0]

  // 1. t-test: 40 cases
  for i in 0..<40 {
    let df = dfs[i % dfs.length()]
    let one = i % 2 == 1
    let a = if i == 0 { 0.0 } else { rng.range(0.01, 4.5) }
    let b = a + rng.range(0.02, 1.5)
    let sign = if i % 3 == 0 { -1.0 } else { 1.0 }
    let pa = t_pvalue(sign * a, df, one).unwrap()
    let pb = t_pvalue(sign * b, df, one).unwrap()
    let p_neg = t_pvalue(-sign * b, df, one).unwrap()
    let p_two = t_pvalue(b, df, false).unwrap()
    let p_one = t_pvalue(b, df, true).unwrap()
    assert_true(pa >= pb && pb > 0.0 && pa <= 1.0)
    assert_true((pb - p_neg).abs() <= 1.0e-12)
    assert_true((p_one - 0.5 * p_two).abs() <= 1.0e-12)
  }

  // 2. F-test: 40 cases (scale range to representable tails when both df1, df2 are large)
  for i in 0..<40 {
    let df1 = dfs[i % dfs.length()]
    let df2 = dfs[(i * 3 + 2) % dfs.length()]
    let min_df = if df1 < df2 { df1 } else { df2 }
    let spread = if min_df >= 100.0 { 4.0 / min_df.sqrt() } else { 3.0 }
    let a = if i == 0 {
      0.0
    } else if min_df >= 100.0 {
      rng.range(1.0 - 0.5 * spread, 1.0 + 0.5 * spread)
    } else {
      rng.range(0.05, 4.0)
    }
    let b = a + rng.range(0.02 * spread, spread)
    let pa = f_pvalue(a, df1, df2).unwrap()
    let pb = f_pvalue(b, df1, df2).unwrap()
    assert_true(pa >= pb && pb > 0.0 && pa <= 1.0)
  }

  // 3. chi2-test: 40 cases (scale around df +- O(sqrt(df)) for large df)
  for i in 0..<40 {
    let df = dfs[i % dfs.length()]
    let sd = (2.0 * df).sqrt()
    let a = if i == 0 {
      0.0
    } else if df >= 100.0 {
      rng.range(df - sd, df + 2.0 * sd)
    } else {
      rng.range(0.05, df + 2.0 * sd)
    }
    let b = a + rng.range(0.05, 2.0 * sd)
    let pa = chi2_pvalue(a, df).unwrap()
    let pb = chi2_pvalue(b, df).unwrap()
    assert_true(pa >= pb && pb > 0.0 && pa <= 1.0)
  }

  // 4. z-test: 40 cases
  for i in 0..<40 {
    let one = i % 2 == 1
    let a = if i == 0 { 0.0 } else { rng.range(0.01, 4.5) }
    let b = a + rng.range(0.02, 1.5)
    let sign = if i % 3 == 0 { -1.0 } else { 1.0 }
    let pa = z_pvalue(sign * a, one).unwrap()
    let pb = z_pvalue(sign * b, one).unwrap()
    let p_neg = z_pvalue(-sign * b, one).unwrap()
    let p_two = z_pvalue(b, false).unwrap()
    let p_one = z_pvalue(b, true).unwrap()
    assert_true(pa >= pb && pb > 0.0 && pa <= 1.0)
    assert_true((pb - p_neg).abs() <= 1.0e-12)
    assert_true((p_one - 0.5 * p_two).abs() <= 1.0e-12)
  }

  // 5. r-test: 40 cases
  for i in 0..<40 {
    let df = int_dfs[i % int_dfs.length()]
    let one = i % 2 == 1
    // Keep r in a numerically non-underflowing range for large df
    let max_r = if df >= 2000.0 {
      0.06
    } else if df >= 200.0 {
      0.25
    } else {
      0.75
    }
    let a = if i == 0 { 0.0 } else { rng.range(0.002, max_r * 0.6) }
    let b = if i == 1 { 1.0 } else { a + rng.range(0.002, max_r * 0.4) }
    let sign = if i % 3 == 0 { -1.0 } else { 1.0 }
    let pa = r_pvalue(sign * a, df, one).unwrap()
    let pb = r_pvalue(sign * b, df, one).unwrap()
    let p_neg = r_pvalue(-sign * b, df, one).unwrap()
    let p_two = r_pvalue(b, df, false).unwrap()
    let p_one = r_pvalue(b, df, true).unwrap()
    assert_true(pa >= pb && pb >= 0.0 && pa <= 1.0)
    assert_true((pb - p_neg).abs() <= 1.0e-12)
    assert_true((p_one - 0.5 * p_two).abs() <= 1.0e-12)
  }
}
