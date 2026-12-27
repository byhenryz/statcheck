///|
struct Rng {
  mut state : UInt32
}

///|
fn Rng::next_u32(self : Rng) -> UInt32 {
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
  assert_eq(@special.t_pvalue(0.0, 28.0, false), Ok(1.0))
  assert_eq(@special.t_pvalue(0.0, 28.0, true), Ok(0.5))
  assert_eq(@special.z_pvalue(0.0, false), Ok(1.0))
  assert_eq(@special.z_pvalue(0.0, true), Ok(0.5))
  assert_eq(@special.f_pvalue(0.0, 2.0, 45.0), Ok(1.0))
  assert_eq(@special.chi2_pvalue(0.0, 3.0), Ok(1.0))
  assert_eq(@special.r_pvalue(0.0, 20.0, false), Ok(1.0))
  assert_eq(@special.r_pvalue(0.0, 20.0, true), Ok(0.5))
  assert_eq(@special.r_pvalue(1.0, 20.0, false), Ok(0.0))
  assert_eq(@special.r_pvalue(-1.0, 20.0, true), Ok(0.0))

  // Closed-form analytic checks:
  // chi2(df=2) has exact survival function exp(-x / 2)
  let c2 = @special.chi2_pvalue(4.0, 2.0).unwrap()
  assert_true((c2 - @math.exp(-2.0)).abs() < 1.0e-14)
  // t(df=1) is Cauchy: two-tailed p(1.0) = 0.5 exactly
  let t1 = @special.t_pvalue(1.0, 1.0, false).unwrap()
  assert_true((t1 - 0.5).abs() < 1.0e-14)
  // F(2, 2) has exact survival function 1 / (1 + F)
  let f22 = @special.f_pvalue(3.0, 2.0, 2.0).unwrap()
  assert_true((f22 - 0.25).abs() < 1.0e-14)
  // Spot check PRD R1/R2/R3 known SciPy reference points
  assert_true(
    (@special.t_pvalue(2.20, 28.0, false).unwrap() - 0.0362254837).abs() <
    1.0e-8,
  )
  assert_true(
    (@special.f_pvalue(3.45, 2.0, 45.0).unwrap() - 0.0403660266).abs() < 1.0e-8,
  )
  assert_true(
    (@special.z_pvalue(3.29, false).unwrap() - 0.0010018725).abs() < 1.0e-8,
  )
}

///|
test "R4 deterministic extreme tails, large df=10000, invalid domains and precision limits" {
  // Extreme tails near 1e-12 across all five families verified to < 1e-11 relative error vs SciPy 1.18.0
  let p_t = @special.t_pvalue(7.1, 10000.0, false).unwrap()
  assert_true(
    (p_t - 1.3324320532245465e-12).abs() / 1.3324320532245465e-12 < 1.0e-11,
  )
  let p_f = @special.f_pvalue(50.5, 1.0, 10000.0).unwrap()
  assert_true(
    (p_f - 1.2730004384431119e-12).abs() / 1.2730004384431119e-12 < 1.0e-11,
  )
  let p_f_big = @special.f_pvalue(1.22, 5000.0, 5000.0).unwrap()
  assert_true(
    (p_f_big - 1.0756344433384422e-12).abs() / 1.0756344433384422e-12 < 1.0e-11,
  )
  let p_c = @special.chi2_pvalue(11050.0, 10000.0).unwrap()
  assert_true(
    (p_c - 3.378269598955999e-13).abs() / 3.378269598955999e-13 < 1.0e-11,
  )
  let p_z = @special.z_pvalue(7.0, false).unwrap()
  assert_true(
    (p_z - 2.55962508777167e-12).abs() / 2.55962508777167e-12 < 1.0e-11,
  )
  let p_r = @special.r_pvalue(0.071, 10000.0, false).unwrap()
  assert_true(
    (p_r - 1.1706076958776005e-12).abs() / 1.1706076958776005e-12 < 1.0e-11,
  )

  // Gate 1 low-df / complement-near-1 / small-shape-gamma regression cases (verified vs mpmath & SciPy 1.18.0)
  let cauchy_ref = 6.3661977236758135e-12 // 2 * atan(1e-11) / pi
  let p_t_lowdf = @special.t_pvalue(1.0e11, 1.0, false).unwrap()
  assert_true((p_t_lowdf - cauchy_ref).abs() / cauchy_ref < 1.0e-12)
  let p_f_lowdf = @special.f_pvalue(1.0e22, 1.0, 1.0).unwrap()
  assert_true((p_f_lowdf - cauchy_ref).abs() / cauchy_ref < 1.0e-12)
  // Reverse complement near 1: t(28) = 1e-10 and F(1, 28) = 1e-20
  let t_tiny_ref = 0.9999999999209206
  let p_t_tiny = @special.t_pvalue(1.0e-10, 28.0, false).unwrap()
  assert_true((p_t_tiny - t_tiny_ref).abs() < 1.0e-13)
  let p_f_tiny = @special.f_pvalue(1.0e-20, 1.0, 28.0).unwrap()
  assert_true((p_f_tiny - t_tiny_ref).abs() < 1.0e-13)
  // Large a,b with very small x in log_beta_prefactor
  let f_20_ref = 9.236120561650557e-46
  let p_f_20 = @special.f_pvalue(1.0e5, 20.0, 20.0).unwrap()
  assert_true((p_f_20 - f_20_ref).abs() / f_20_ref < 1.0e-11)
  // Small shape chi2(0.5, df=1e-11) -> SciPy 5.22141317222025e-12 (no 1-P cancellation)
  let chi2_small_ref = 5.22141317222025e-12
  let p_c_small = @special.chi2_pvalue(0.5, 1.0e-11).unwrap()
  assert_true((p_c_small - chi2_small_ref).abs() / chi2_small_ref < 1.0e-12)
  // Small shape chi2 across x < a+1 / x >= a+1 boundary: chi2(2.0, 1e-11) and chi2(5.0, 1e-11)
  let chi2_mid_ref = 1.0969196719832132e-12
  let p_c_mid = @special.chi2_pvalue(2.0, 1.0e-11).unwrap()
  assert_true((p_c_mid - chi2_mid_ref).abs() / chi2_mid_ref < 1.0e-12)
  let chi2_cf_ref = 1.245745893524352e-13
  let p_c_small_cf = @special.chi2_pvalue(5.0, 1.0e-11).unwrap()
  assert_true((p_c_small_cf - chi2_cf_ref).abs() / chi2_cf_ref < 1.0e-12)
  // Continuity across a = 0.5 and x = a + 1 boundaries
  let p_c_b1 = @special.chi2_pvalue(2.99, 1.0).unwrap()
  assert_true(
    (p_c_b1 - 0.08378016850333054).abs() / 0.08378016850333054 < 1.0e-12,
  )
  let p_c_b2 = @special.chi2_pvalue(3.01, 1.0).unwrap()
  assert_true(
    (p_c_b2 - 0.08275229107235617).abs() / 0.08275229107235617 < 1.0e-12,
  )
  let p_c_b3 = @special.chi2_pvalue(0.5, 1.0001).unwrap()
  assert_true((p_c_b3 - 0.479540018540709).abs() / 0.479540018540709 < 1.0e-12)
  // Small-df beta without 1 - I_y cancellation (F with tiny df1, t with tiny df)
  let p_f_small_df1 = @special.f_pvalue(1.0, 1.0e-11, 1.0).unwrap()
  assert_true(
    (p_f_small_df1 - 1.335736519113349e-10).abs() / 1.335736519113349e-10 <
    1.0e-12,
  )
  let p_f_small_df1_big2 = @special.f_pvalue(1.0, 1.0e-11, 100.0).unwrap()
  assert_true(
    (p_f_small_df1_big2 - 1.27272004344912e-10).abs() / 1.27272004344912e-10 <
    1.0e-12,
  )
  let p_t_small_df = @special.t_pvalue(1.0, 1.0e-11, false).unwrap()
  assert_true((p_t_small_df - 0.9999999998664264).abs() < 1.0e-13)
  // r-test near |r| -> 1 and |r| -> 0 (evaluated at exact IEEE-754 double values)
  let p_r_tiny = @special.r_pvalue(1.0e-10, 28.0, false).unwrap()
  assert_true((p_r_tiny - 0.9999999995815513).abs() < 1.0e-13)
  let p_r_near1 = @special.r_pvalue(0.999999999999, 1.0, false).unwrap()
  assert_true(
    (p_r_near1 - 9.003063578293235e-7).abs() / 9.003063578293235e-7 < 1.0e-12,
  )

  // Invalid domain errors
  assert_true(@special.t_pvalue(1.0, 0.0, false) is Err(InvalidParameter(_)))
  assert_true(@special.t_pvalue(1.0, -5.0, false) is Err(InvalidParameter(_)))
  assert_true(
    @special.t_pvalue(0.0 / 0.0, 10.0, false) is Err(InvalidParameter(_)),
  )
  assert_true(@special.f_pvalue(-0.1, 2.0, 10.0) is Err(InvalidParameter(_)))
  assert_true(@special.f_pvalue(1.0, 0.0, 10.0) is Err(InvalidParameter(_)))
  assert_true(@special.f_pvalue(1.0, 2.0, -1.0) is Err(InvalidParameter(_)))
  assert_true(@special.chi2_pvalue(-1.0, 3.0) is Err(InvalidParameter(_)))
  assert_true(@special.chi2_pvalue(1.0, 0.0) is Err(InvalidParameter(_)))
  assert_true(@special.z_pvalue(1.0 / 0.0, false) is Err(InvalidParameter(_)))
  assert_true(@special.r_pvalue(1.01, 20.0, false) is Err(InvalidParameter(_)))
  assert_true(@special.r_pvalue(-1.01, 20.0, false) is Err(InvalidParameter(_)))
  assert_true(@special.r_pvalue(0.5, 20.5, false) is Err(InvalidParameter(_)))
  assert_true(@special.r_pvalue(0.5, 0.0, false) is Err(InvalidParameter(_)))

  // Controlled convergence failure & precision exhaustion
  assert_true(
    @special.beta_inc_xy_limited(500.0, 500.0, 0.5, 0.5, 1)
    is Err(DidNotConverge(_)),
  )
  assert_true(
    @special.gamma_q_limited(500.0, 510.0, 1) is Err(DidNotConverge(_)),
  )
  assert_true(@special.z_pvalue(40.0, false) is Err(PrecisionExhausted(_)))
  assert_true(@special.chi2_pvalue(2000.0, 2.0) is Err(PrecisionExhausted(_)))
  assert_true(@special.z_pvalue(1.0e-20, false) is Err(PrecisionExhausted(_)))
}

///|
test "R4 200 seeded property tests across all five test families (40 each)" {
  let rng : Rng = { state: 0x57A7C4E1U, }
  let dfs = [0.5, 1.0, 2.0, 5.5, 12.0, 28.4, 100.0, 1000.0, 10000.0]
  let int_dfs = [1.0, 2.0, 5.0, 15.0, 40.0, 200.0, 2000.0, 10000.0]

  // 1. t-test: 40 cases
  for i in 0..<40 {
    let df = dfs[i % dfs.length()]
    let one = i % 2 == 1
    let a = if i == 0 { 0.0 } else { rng.range(0.01, 4.5) }
    let b = a + rng.range(0.02, 1.5)
    let sign = if i % 3 == 0 { -1.0 } else { 1.0 }
    let pa = @special.t_pvalue(sign * a, df, one).unwrap()
    let pb = @special.t_pvalue(sign * b, df, one).unwrap()
    let p_neg = @special.t_pvalue(-sign * b, df, one).unwrap()
    let p_two = @special.t_pvalue(b, df, false).unwrap()
    let p_one = @special.t_pvalue(b, df, true).unwrap()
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
    let pa = @special.f_pvalue(a, df1, df2).unwrap()
    let pb = @special.f_pvalue(b, df1, df2).unwrap()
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
    let pa = @special.chi2_pvalue(a, df).unwrap()
    let pb = @special.chi2_pvalue(b, df).unwrap()
    assert_true(pa >= pb && pb > 0.0 && pa <= 1.0)
  }

  // 4. z-test: 40 cases
  for i in 0..<40 {
    let one = i % 2 == 1
    let a = if i == 0 { 0.0 } else { rng.range(0.01, 4.5) }
    let b = a + rng.range(0.02, 1.5)
    let sign = if i % 3 == 0 { -1.0 } else { 1.0 }
    let pa = @special.z_pvalue(sign * a, one).unwrap()
    let pb = @special.z_pvalue(sign * b, one).unwrap()
    let p_neg = @special.z_pvalue(-sign * b, one).unwrap()
    let p_two = @special.z_pvalue(b, false).unwrap()
    let p_one = @special.z_pvalue(b, true).unwrap()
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
    let pa = @special.r_pvalue(sign * a, df, one).unwrap()
    let pb = @special.r_pvalue(sign * b, df, one).unwrap()
    let p_neg = @special.r_pvalue(-sign * b, df, one).unwrap()
    let p_two = @special.r_pvalue(b, df, false).unwrap()
    let p_one = @special.r_pvalue(b, df, true).unwrap()
    assert_true(pa >= pb && pb >= 0.0 && pa <= 1.0)
    assert_true((pb - p_neg).abs() <= 1.0e-12)
    assert_true((p_one - 0.5 * p_two).abs() <= 1.0e-12)
  }
}
