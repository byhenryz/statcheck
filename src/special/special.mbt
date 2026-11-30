///|
pub(all) enum SpecialError {
  InvalidParameter(String)
  DidNotConverge(String)
  PrecisionExhausted(String)
} derive(Eq, Debug)

///|
const HALF_LN_2PI : Double = 0.91893853320467274178

///|
const SQRT2 : Double = 1.4142135623730950488

///|
const MAX_ITER : Int = 2000

///|
const CF_EPS : Double = 1.0e-15

///|
const CF_FPMIN : Double = 1.0e-300

///|
fn is_finite(x : Double) -> Bool {
  x - x == 0.0
}

///|
/// Bernoulli series remainder Delta(x) = ln(Gamma(x)) - (x - 0.5)*ln(x) + x - 0.5*ln(2*pi)
/// accurate to full IEEE-754 double precision for x >= 10.
fn stirling_corr(x : Double) -> Double {
  let inv = 1.0 / x
  let inv2 = inv * inv
  // B_{2k} / (2k * (2k - 1)) for k = 1..8
  let poly = 1.0 / 12.0 +
    inv2 *
    (
      -1.0 / 360.0 +
      inv2 *
      (
        1.0 / 1260.0 +
        inv2 *
        (
          -1.0 / 1680.0 +
          inv2 *
          (
            1.0 / 1188.0 +
            inv2 *
            (
              -691.0 / 360360.0 +
              inv2 * (1.0 / 156.0 + inv2 * (-3617.0 / 122400.0))
            )
          )
        )
      )
    )
  inv * poly
}

///|
/// Cancellation-free evaluation of ln(1 + u) - u for u > -1.
fn ln1p_minus_u(u : Double) -> Double {
  if u.abs() < 1.0e-4 {
    -u *
    u *
    (
      0.5 +
      u * (-1.0 / 3.0 + u * (0.25 + u * (-0.2 + u * (1.0 / 6.0 - u / 7.0))))
    )
  } else {
    @math.ln_1p(u) - u
  }
}

///|
/// Compute ln(Gamma(x)) for x > 0 to near full double precision.
pub fn ln_gamma(x : Double) -> Result[Double, SpecialError] {
  if !is_finite(x) || x <= 0.0 {
    return Err(InvalidParameter("ln_gamma requires finite x > 0"))
  }
  if x >= 10.0 {
    return Ok((x - 0.5) * @math.ln(x) - x + HALF_LN_2PI + stirling_corr(x))
  }
  let mut y = x
  let mut log_prod = 0.0
  // Handle very small x without product underflow.
  if y < 0.1 {
    log_prod = @math.ln(y)
    y += 1.0
  }
  let mut prod = 1.0
  while y < 10.0 {
    prod *= y
    y += 1.0
  }
  let lg = (y - 0.5) * @math.ln(y) - y + HALF_LN_2PI + stirling_corr(y)
  Ok(lg - log_prod - @math.ln(prod))
}

///|
/// Compute a*ln(x) + b*ln(y) - ln(B(a, b)) with y = 1 - x avoiding large-parameter cancellation.
fn log_beta_prefactor(
  a : Double,
  b : Double,
  x : Double,
  y : Double,
) -> Result[Double, SpecialError] {
  if a >= 10.0 && b >= 10.0 {
    let s = a + b
    let diff = x * b - y * a
    let ua = diff / a
    let ub = -diff / b
    let corr = stirling_corr(s) - stirling_corr(a) - stirling_corr(b)
    // Scale ab/(a+b) without overflow: a * (b / (a + b))
    let half_term = 0.5 * @math.ln(a * (b / s)) - HALF_LN_2PI
    return Ok(
      a * ln1p_minus_u(ua) + b * ln1p_minus_u(ub) + half_term + corr,
    )
  }
  if a >= 10.0 && b < 10.0 {
    let s = a + b
    let lg_b = match ln_gamma(b) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let ratio = b / a
    let corr = stirling_corr(s) - stirling_corr(a)
    let log_x = if y <= 0.5 { @math.ln_1p(-y) } else { @math.ln(x) }
    let term_ba = a * ln1p_minus_u(ratio) - 0.5 * @math.ln_1p(ratio)
    return Ok(a * log_x + term_ba + b * @math.ln(y * s) - lg_b + corr)
  }
  if b >= 10.0 && a < 10.0 {
    return log_beta_prefactor(b, a, y, x)
  }
  let lg_a = match ln_gamma(a) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let lg_b = match ln_gamma(b) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let lg_ab = match ln_gamma(a + b) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let log_x = if y <= 0.5 { @math.ln_1p(-y) } else { @math.ln(x) }
  let log_y = if x <= 0.5 { @math.ln_1p(-x) } else { @math.ln(y) }
  Ok(a * log_x + b * log_y + lg_ab - lg_a - lg_b)
}

///|
/// Modified Lentz continued fraction for I_x(a, b) = exp(log_front) * cf / a.
fn beta_cf(
  a : Double,
  b : Double,
  x : Double,
  max_iter : Int,
) -> Result[Double, SpecialError] {
  let qab = a + b
  let qap = a + 1.0
  let qam = a - 1.0
  let mut c = 1.0
  let mut d = 1.0 - qab * x / qap
  if d.abs() < CF_FPMIN {
    d = CF_FPMIN
  }
  d = 1.0 / d
  let mut h = d
  for m in 1..<=max_iter {
    let mf = m.to_double()
    let m2 = 2.0 * mf
    let aa_even = mf * (b - mf) * x / ((qam + m2) * (a + m2))
    d = 1.0 + aa_even * d
    if d.abs() < CF_FPMIN {
      d = CF_FPMIN
    }
    c = 1.0 + aa_even / c
    if c.abs() < CF_FPMIN {
      c = CF_FPMIN
    }
    d = 1.0 / d
    h *= d * c

    let aa_odd = -(a + mf) * (qab + mf) * x / ((a + m2) * (qap + m2))
    d = 1.0 + aa_odd * d
    if d.abs() < CF_FPMIN {
      d = CF_FPMIN
    }
    c = 1.0 + aa_odd / c
    if c.abs() < CF_FPMIN {
      c = CF_FPMIN
    }
    d = 1.0 / d
    let delta = d * c
    h *= delta
    if !is_finite(h) {
      return Err(DidNotConverge("beta continued fraction became non-finite"))
    }
    if (delta - 1.0).abs() <= CF_EPS {
      return Ok(h)
    }
  }
  Err(DidNotConverge("beta continued fraction did not converge"))
}

///|
/// Internal beta_inc_xy with configurable iteration limit for deterministic convergence tests.
pub fn beta_inc_xy_limited(
  a : Double,
  b : Double,
  x : Double,
  y : Double,
  max_iter : Int,
) -> Result[Double, SpecialError] {
  if !is_finite(a) ||
    !is_finite(b) ||
    !is_finite(x) ||
    !is_finite(y) ||
    a <= 0.0 ||
    b <= 0.0 ||
    x < 0.0 ||
    x > 1.0 ||
    y < 0.0 ||
    y > 1.0 {
    return Err(InvalidParameter("beta_inc requires finite a,b > 0 and x,y in [0,1]"))
  }
  if max_iter <= 0 {
    return Err(DidNotConverge("iteration budget exhausted"))
  }
  if x == 0.0 || y == 1.0 {
    return Ok(0.0)
  }
  if x == 1.0 || y == 0.0 {
    return Ok(1.0)
  }
  let threshold = (a + 1.0) / (a + b + 2.0)
  let flip = x > threshold
  let (pa, pb, px, py) = if flip { (b, a, y, x) } else { (a, b, x, y) }
  let log_front = match log_beta_prefactor(pa, pb, px, py) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if !is_finite(log_front) {
    return Err(PrecisionExhausted("beta log prefactor is not finite"))
  }
  let cf = match beta_cf(pa, pb, px, max_iter) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if cf <= 0.0 {
    return Err(DidNotConverge("beta continued fraction produced non-positive factor"))
  }
  let val = @math.exp(log_front + @math.ln(cf / pa))
  if !is_finite(val) {
    return Err(PrecisionExhausted("beta value overflowed"))
  }
  let clamped = if val < 0.0 { 0.0 } else if val > 1.0 { 1.0 } else { val }
  Ok(if flip { 1.0 - clamped } else { clamped })
}

///|
/// Regularized incomplete beta function I_x(a, b) with explicit complement y = 1 - x.
pub fn beta_inc_xy(
  a : Double,
  b : Double,
  x : Double,
  y : Double,
) -> Result[Double, SpecialError] {
  beta_inc_xy_limited(a, b, x, y, MAX_ITER)
}

///|
/// Regularized incomplete beta function I_x(a, b).
pub fn beta_inc(
  a : Double,
  b : Double,
  x : Double,
) -> Result[Double, SpecialError] {
  beta_inc_xy(a, b, x, 1.0 - x)
}

///|
/// Compute a*ln(x) - x - ln(Gamma(a)) without cancellation for large a.
fn log_gamma_prefactor(a : Double, x : Double) -> Result[Double, SpecialError] {
  if a >= 10.0 {
    let u = (x - a) / a
    return Ok(
      a * ln1p_minus_u(u) + 0.5 * @math.ln(a) - HALF_LN_2PI - stirling_corr(a),
    )
  }
  match ln_gamma(a) {
    Ok(lg) => Ok(a * @math.ln(x) - x - lg)
    Err(e) => Err(e)
  }
}

///|
/// Upper regularized incomplete gamma function Q(a, x) with configurable iteration limit.
pub fn gamma_q_limited(
  a : Double,
  x : Double,
  max_iter : Int,
) -> Result[Double, SpecialError] {
  if !is_finite(a) || !is_finite(x) || a <= 0.0 || x < 0.0 {
    return Err(InvalidParameter("gamma_q requires finite a > 0 and x >= 0"))
  }
  if max_iter <= 0 {
    return Err(DidNotConverge("iteration budget exhausted"))
  }
  if x == 0.0 {
    return Ok(1.0)
  }
  let log_pref = match log_gamma_prefactor(a, x) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if !is_finite(log_pref) {
    return Err(PrecisionExhausted("gamma log prefactor is not finite"))
  }
  if x < a + 1.0 {
    // Lower series P(a, x) = exp(log_pref) * sum_{k>=0} x^k / prod_{j=0}^k (a + j)
    let mut ap = a
    let mut term = 1.0 / a
    let mut sum = term
    for _ in 1..<=max_iter {
      ap += 1.0
      term *= x / ap
      sum += term
      if !is_finite(sum) {
        return Err(DidNotConverge("gamma series became non-finite"))
      }
      if term.abs() <= sum.abs() * CF_EPS {
        let p = @math.exp(log_pref + @math.ln(sum))
        if !is_finite(p) {
          return Err(PrecisionExhausted("gamma series overflowed"))
        }
        let q = 1.0 - p
        return Ok(if q < 0.0 { 0.0 } else if q > 1.0 { 1.0 } else { q })
      }
    }
    Err(DidNotConverge("gamma series did not converge"))
  } else {
    // Upper continued fraction Q(a, x) = exp(log_pref) * h
    let mut b = x + 1.0 - a
    let mut c = 1.0 / CF_FPMIN
    let mut d = 1.0 / b
    let mut h = d
    for i in 1..<=max_iter {
      let fi = i.to_double()
      let an = -fi * (fi - a)
      b += 2.0
      d = an * d + b
      if d.abs() < CF_FPMIN {
        d = CF_FPMIN
      }
      c = b + an / c
      if c.abs() < CF_FPMIN {
        c = CF_FPMIN
      }
      d = 1.0 / d
      let delta = d * c
      h *= delta
      if !is_finite(h) {
        return Err(DidNotConverge("gamma continued fraction became non-finite"))
      }
      if (delta - 1.0).abs() <= CF_EPS {
        if h <= 0.0 {
          return Err(DidNotConverge("gamma continued fraction non-positive"))
        }
        let q = @math.exp(log_pref + @math.ln(h))
        if !is_finite(q) {
          return Err(PrecisionExhausted("gamma CF overflowed"))
        }
        return Ok(if q < 0.0 { 0.0 } else if q > 1.0 { 1.0 } else { q })
      }
    }
    Err(DidNotConverge("gamma continued fraction did not converge"))
  }
}

///|
/// Upper regularized incomplete gamma function Q(a, x).
pub fn gamma_q(a : Double, x : Double) -> Result[Double, SpecialError] {
  gamma_q_limited(a, x, MAX_ITER)
}

///|
/// Complementary error function erfc(x) using Q(0.5, x^2).
pub fn erfc(x : Double) -> Result[Double, SpecialError] {
  if !is_finite(x) {
    return Err(InvalidParameter("erfc requires finite x"))
  }
  if x == 0.0 {
    return Ok(1.0)
  }
  let ax = x.abs()
  let x2 = ax * ax
  if !is_finite(x2) {
    return Ok(if x > 0.0 { 0.0 } else { 2.0 })
  }
  match gamma_q(0.5, x2) {
    Ok(q) => Ok(if x > 0.0 { q } else { 2.0 - q })
    Err(e) => Err(e)
  }
}

///|
fn check_interior(
  p : Double,
  upper : Double,
  label : String,
) -> Result[Double, SpecialError] {
  if !is_finite(p) || p <= 0.0 || p >= upper {
    Err(
      PrecisionExhausted(
        label + ": strictly interior probability rounded to boundary",
      ),
    )
  } else {
    Ok(p)
  }
}

///|
/// Student t-test p-value (two-tailed by default; smaller tail if one_tailed=true).
pub fn t_pvalue(
  t : Double,
  df : Double,
  one_tailed : Bool,
) -> Result[Double, SpecialError] {
  if !is_finite(t) || !is_finite(df) || df <= 0.0 {
    return Err(InvalidParameter("t_pvalue requires finite t and df > 0"))
  }
  let at = t.abs()
  if at == 0.0 {
    return Ok(if one_tailed { 0.5 } else { 1.0 })
  }
  let s = at / df.sqrt()
  if !is_finite(s) {
    return Err(PrecisionExhausted("t_pvalue: ratio |t|/sqrt(df) overflowed"))
  }
  let (x, y) = if s <= 1.0 {
    let s2 = s * s
    (1.0 / (1.0 + s2), s2 / (1.0 + s2))
  } else {
    let inv = 1.0 / s
    let inv2 = inv * inv
    (inv2 / (1.0 + inv2), 1.0 / (1.0 + inv2))
  }
  if x <= 0.0 || y <= 0.0 || !is_finite(x) || !is_finite(y) {
    return Err(PrecisionExhausted("t_pvalue: beta argument underflowed"))
  }
  match beta_inc_xy(0.5 * df, 0.5, x, y) {
    Ok(two_tailed) => {
      let checked = match check_interior(two_tailed, 1.0, "t_pvalue") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if one_tailed {
        check_interior(0.5 * checked, 0.5, "t_pvalue(one-tailed)")
      } else {
        Ok(checked)
      }
    }
    Err(e) => Err(e)
  }
}

///|
/// F-test upper-tail p-value (always right-tailed).
pub fn f_pvalue(
  f : Double,
  df1 : Double,
  df2 : Double,
) -> Result[Double, SpecialError] {
  if !is_finite(f) ||
    !is_finite(df1) ||
    !is_finite(df2) ||
    df1 <= 0.0 ||
    df2 <= 0.0 ||
    f < 0.0 {
    return Err(
      InvalidParameter("f_pvalue requires finite df1 > 0, df2 > 0, and F >= 0"),
    )
  }
  if f == 0.0 {
    return Ok(1.0)
  }
  // Compute ratio = (df1 * f) / df2 safely without premature overflow.
  let ratio = if f > 1.0 && df1 > 1.0 {
    let log_r = @math.ln(df1) + @math.ln(f) - @math.ln(df2)
    if log_r > 700.0 {
      return Err(PrecisionExhausted("f_pvalue: scaled ratio overflowed"))
    }
    @math.exp(log_r)
  } else {
    (df1 * f) / df2
  }
  if !is_finite(ratio) || ratio <= 0.0 {
    return Err(PrecisionExhausted("f_pvalue: scaled ratio underflowed or overflowed"))
  }
  let (x, y) = if ratio <= 1.0 {
    (1.0 / (1.0 + ratio), ratio / (1.0 + ratio))
  } else {
    let inv = 1.0 / ratio
    (inv / (1.0 + inv), 1.0 / (1.0 + inv))
  }
  if x <= 0.0 || y <= 0.0 || !is_finite(x) || !is_finite(y) {
    return Err(PrecisionExhausted("f_pvalue: beta argument underflowed"))
  }
  match beta_inc_xy(0.5 * df2, 0.5 * df1, x, y) {
    Ok(p) => check_interior(p, 1.0, "f_pvalue")
    Err(e) => Err(e)
  }
}

///|
/// Chi-square upper-tail p-value (always right-tailed).
pub fn chi2_pvalue(c : Double, df : Double) -> Result[Double, SpecialError] {
  if !is_finite(c) || !is_finite(df) || df <= 0.0 || c < 0.0 {
    return Err(
      InvalidParameter("chi2_pvalue requires finite df > 0 and chi2 >= 0"),
    )
  }
  if c == 0.0 {
    return Ok(1.0)
  }
  match gamma_q(0.5 * df, 0.5 * c) {
    Ok(p) => check_interior(p, 1.0, "chi2_pvalue")
    Err(e) => Err(e)
  }
}

///|
/// Standard normal z-test p-value (two-tailed by default; smaller tail if one_tailed=true).
pub fn z_pvalue(z : Double, one_tailed : Bool) -> Result[Double, SpecialError] {
  if !is_finite(z) {
    return Err(InvalidParameter("z_pvalue requires finite z"))
  }
  let az = z.abs()
  if az == 0.0 {
    return Ok(if one_tailed { 0.5 } else { 1.0 })
  }
  match erfc(az / SQRT2) {
    Ok(two_tailed) => {
      let checked = match check_interior(two_tailed, 1.0, "z_pvalue") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if one_tailed {
        check_interior(0.5 * checked, 0.5, "z_pvalue(one-tailed)")
      } else {
        Ok(checked)
      }
    }
    Err(e) => Err(e)
  }
}

///|
/// Pearson correlation r-test p-value with positive integer df = n - 2.
pub fn r_pvalue(
  r : Double,
  df : Double,
  one_tailed : Bool,
) -> Result[Double, SpecialError] {
  if !is_finite(r) ||
    !is_finite(df) ||
    df < 1.0 ||
    @math.floor(df) != df ||
    r < -1.0 ||
    r > 1.0 {
    return Err(
      InvalidParameter("r_pvalue requires integer df >= 1 and r in [-1, 1]"),
    )
  }
  let ar = r.abs()
  if ar == 0.0 {
    return Ok(if one_tailed { 0.5 } else { 1.0 })
  }
  if ar == 1.0 {
    return Ok(0.0)
  }
  let x = (1.0 - ar) * (1.0 + ar)
  let y = ar * ar
  if x <= 0.0 || y <= 0.0 || !is_finite(x) || !is_finite(y) {
    return Err(PrecisionExhausted("r_pvalue: beta argument underflowed"))
  }
  match beta_inc_xy(0.5 * df, 0.5, x, y) {
    Ok(two_tailed) => {
      let checked = match check_interior(two_tailed, 1.0, "r_pvalue") {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if one_tailed {
        check_interior(0.5 * checked, 0.5, "r_pvalue(one-tailed)")
      } else {
        Ok(checked)
      }
    }
    Err(e) => Err(e)
  }
}
