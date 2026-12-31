///|
/// Error returned by special-function and distribution evaluators on invalid
/// domains, non-convergence, or IEEE-754 precision exhaustion.
#derive(Eq, Debug)
pub(all) enum SpecialError {
  InvalidParameter(String)
  DidNotConverge(String)
  PrecisionExhausted(String)
}

///|
const HALF_LN_2PI : Double = 0.91893853320467274178

///|
const SQRT2 : Double = 1.4142135623730950488

///|
const EULER_GAMMA : Double = 0.57721566490153286060651209008240243

///|
const MAX_ITER : Int32 = 2000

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
/// High-precision series for ln(Gamma(1 + a)) on 0 <= a <= 0.5 with the pole at a = -1 removed:
///   ln(Gamma(1 + a)) = -gamma*a - (ln(1 + a) - a) + sum_{k=2}^{26} (-1)^k * (zeta(k) - 1) / k * a^k
/// Because zeta(k) - 1 ~ 2^{-k}, truncation at k = 26 has error < 4^{-27}/27 ~ 2e-18 at a = 0.5,
/// and avoids both ln(9!) cancellation for tiny a and slow convergence near a = 0.5.
fn ln_gamma_1p_small(a : Double) -> Double {
  // Coefficients c_k = (-1)^k * (zeta(k) - 1) / k for k = 2..26 (verified with 40-digit mpmath)
  let coeffs : FixedArray[Double] = [
    0.3224670334241132182362, // k=2
     -0.06735230105319809513325, // k=3
     0.020580808427784547879, // k=4
     -0.007385551028673985266273, // k=5
     0.002890510330741523285753, // k=6
     -0.001192753911703260977114, // k=7
     0.0005096695247430424223357, // k=8
     -0.0002231547584535793797614, // k=9
     0.0000994575127818085337146, // k=10
     -0.00004492623673813314170021, // k=11
     0.00002050721277567069155317, // k=12
     -0.000009439488275268395903987, // k=13
     0.000004374866789907487804182, // k=14
     -0.000002039215753801366236782, // k=15
     9.551412130407419832857e-7, // k=16
     -4.492469198764566043294e-7, // k=17
     2.120718480555466586923e-7, // k=18
     -1.004322482396809960872e-7, // k=19
     4.76981016936398056576e-8, // k=20
     -2.271109460894316491032e-8, // k=21
     1.083865921489695409107e-8, // k=22
     -5.183475041970046655121e-9, // k=23
     2.483674543802478317185e-9, // k=24
     -1.192140140586091207443e-9, // k=25
     5.73136724167886201333e-10, // k=26
  ]
  let mut acc = coeffs[coeffs.length() - 1]
  let mut i = coeffs.length() - 2
  while i >= 0 {
    acc = acc * a + coeffs[i]
    i -= 1
  }
  -EULER_GAMMA * a - ln1p_minus_u(a) + a * a * acc
}

///|
/// Compute ln(Gamma(x)) for x > 0 to near full double precision.
pub fn ln_gamma(x : Double) -> Result[Double, SpecialError] {
  if !is_finite(x) || x <= 0.0 {
    return Err(InvalidParameter("ln_gamma requires finite x > 0"))
  }
  if x <= 0.5 {
    // ln(Gamma(x)) = ln(Gamma(1 + x)) - ln(x)
    return Ok(ln_gamma_1p_small(x) - @math.ln(x))
  }
  if x >= 10.0 {
    return Ok((x - 0.5) * @math.ln(x) - x + HALF_LN_2PI + stirling_corr(x))
  }
  let mut y = x
  let mut prod = 1.0
  while y < 10.0 {
    prod *= y
    y += 1.0
  }
  let lg = (y - 0.5) * @math.ln(y) - y + HALF_LN_2PI + stirling_corr(y)
  Ok(lg - @math.ln(prod))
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
    let term_a = if x * s <= 0.5 * a {
      @math.ln(x) + @math.ln(s / a) - (x * (s / a) - 1.0)
    } else {
      ln1p_minus_u(diff / a)
    }
    let term_b = if y * s <= 0.5 * b {
      @math.ln(y) + @math.ln(s / b) - (y * (s / b) - 1.0)
    } else {
      ln1p_minus_u(-diff / b)
    }
    let corr = stirling_corr(s) - stirling_corr(a) - stirling_corr(b)
    let half_term = 0.5 * @math.ln(a * (b / s)) - HALF_LN_2PI
    return Ok(a * term_a + b * term_b + half_term + corr)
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
    return Ok(
      a * log_x + term_ba + b * (@math.ln(y) + @math.ln(s)) - lg_b + corr,
    )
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
  max_iter : Int32,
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
/// Cancellation-free evaluation of stirling_corr(a + b) - stirling_corr(a) for a >= 10, b > 0.
fn stirling_corr_diff(a : Double, b : Double) -> Double {
  let coeffs : FixedArray[Double] = [
    1.0 / 12.0,
    -1.0 / 360.0,
    1.0 / 1260.0,
    -1.0 / 1680.0,
    1.0 / 1188.0,
    -691.0 / 360360.0,
    1.0 / 156.0,
    -3617.0 / 122400.0,
  ]
  let r = 1.0 / a
  let s = 1.0 / (a + b)
  let d = -b * r * s
  let s2 = s * s
  let mut p = 1.0
  let mut rm = 1.0
  let mut total = coeffs[0] * p
  for k in 1..<coeffs.length() {
    let rm_next = rm * r
    p = s2 * p + (s + r) * rm_next
    total += coeffs[k] * p
    rm = rm_next * r
  }
  d * total
}

///|
/// Cancellation-free evaluation of ln(Gamma(a + b)) - ln(Gamma(a)) for a > 0, 0 < b <= 0.5.
fn ln_gamma_diff(a : Double, b : Double) -> Double {
  let mut shift_sum = 0.0
  let mut aa = a
  while aa < 10.0 {
    shift_sum += @math.ln_1p(b / aa)
    aa += 1.0
  }
  let ratio = b / aa
  let big_diff = b * @math.ln(aa) +
    aa * ln1p_minus_u(ratio) +
    (b - 0.5) * @math.ln_1p(ratio) +
    stirling_corr_diff(aa, b)
  big_diff - shift_sum
}

///|
/// Direct cancellation-free evaluation of I_{1-y}(a, b) = 1 - I_y(b, a) when 0 < b <= 0.1
/// and x > (a + 1)/(a + b + 2) (so unconditionally a*y < b + 1 < 1.1 and y < 0.55):
///   1 - I_y(b, a) = -expm1(u) - b * exp(u) * sum_{k>=1} ((1 - a)_k / k!) * y^k / (b + k)
///   where u = b*ln(y) + [ln(Gamma(a + b)) - ln(Gamma(a))] - ln(Gamma(1 + b)).
fn beta_inc_small_b_upper(
  a : Double,
  b : Double,
  y : Double,
  max_iter : Int32,
) -> Result[Double, SpecialError] {
  let u = b * @math.ln(y) + ln_gamma_diff(a, b) - ln_gamma_1p_small(b)
  if !is_finite(u) {
    return Err(PrecisionExhausted("beta small-b exponent not finite"))
  }
  let head = -@math.expm1(u)
  let scale = @math.exp(u)
  let mut coeff = 1.0
  let mut sum = 0.0
  for k in 1..<=max_iter {
    let kf = k.to_double()
    coeff *= (kf - a) * y / kf
    if coeff == 0.0 {
      let val = head - b * scale * sum
      if !is_finite(val) {
        return Err(PrecisionExhausted("beta small-b value not finite"))
      }
      return Ok(if val < 0.0 { 0.0 } else if val > 1.0 { 1.0 } else { val })
    }
    let term = coeff / (b + kf)
    sum += term
    if !is_finite(sum) {
      return Err(DidNotConverge("beta small-b series became non-finite"))
    }
    if term.abs() <= sum.abs() * CF_EPS {
      let val = head - b * scale * sum
      if !is_finite(val) {
        return Err(PrecisionExhausted("beta small-b value not finite"))
      }
      return Ok(if val < 0.0 { 0.0 } else if val > 1.0 { 1.0 } else { val })
    }
  }
  Err(DidNotConverge("beta small-b series did not converge"))
}

///|
/// Internal beta_inc_xy with configurable iteration limit for deterministic convergence tests.
/// Note: when x is tiny (e.g. 1e-22), its IEEE-754 complement y may round to 1.0 while x > 0
/// remains exact; therefore boundary returns check ONLY `x == 0.0` and `y == 0.0`.
pub fn beta_inc_xy_limited(
  a : Double,
  b : Double,
  x : Double,
  y : Double,
  max_iter : Int32,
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
    return Err(
      InvalidParameter("beta_inc requires finite a,b > 0 and x,y in [0,1]"),
    )
  }
  if max_iter <= 0 {
    return Err(DidNotConverge("iteration budget exhausted"))
  }
  if x == 0.0 {
    return Ok(0.0)
  }
  if y == 0.0 {
    return Ok(1.0)
  }
  let threshold = (a + 1.0) / (a + b + 2.0)
  let flip = x > threshold
  if flip && b <= 0.1 {
    return beta_inc_small_b_upper(a, b, y, max_iter)
  }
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
    return Err(
      DidNotConverge("beta continued fraction produced non-positive factor"),
    )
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
/// Compute a*ln(x) - x - ln(Gamma(a)) without cancellation for large or tiny a.
fn log_gamma_prefactor(a : Double, x : Double) -> Result[Double, SpecialError] {
  if a >= 10.0 {
    let u = (x - a) / a
    return Ok(
      a * ln1p_minus_u(u) + 0.5 * @math.ln(a) - HALF_LN_2PI - stirling_corr(a),
    )
  }
  if a <= 0.5 {
    // -ln(Gamma(a)) = ln(a) - ln(Gamma(1 + a))
    return Ok(@math.ln(a) + a * @math.ln(x) - x - ln_gamma_1p_small(a))
  }
  match ln_gamma(a) {
    Ok(lg) => Ok(a * @math.ln(x) - x - lg)
    Err(e) => Err(e)
  }
}

///|
/// Direct cancellation-free upper regularized incomplete gamma Q(a, x) for 0 < a <= 0.5
/// and 0 < x < a + 1 (Temme / Boost small-shape formula):
///   Q(a, x) = -expm1(a*ln(x) - ln(Gamma(1+a))) - (a * x^a / Gamma(1+a)) * sum_{n>=1} (-x)^n / (n! * (a + n))
fn gamma_q_small_a(
  a : Double,
  x : Double,
  max_iter : Int32,
) -> Result[Double, SpecialError] {
  let u = a * @math.ln(x) - ln_gamma_1p_small(a)
  if !is_finite(u) {
    return Err(PrecisionExhausted("gamma small-a exponent not finite"))
  }
  let head = -@math.expm1(u)
  let scale = @math.exp(u)
  // Alternating series S = sum_{n=1..} (-x)^n / (n! * (a + n))
  let mut pow_fact = 1.0
  let mut sum = 0.0
  for n in 1..<=max_iter {
    let nf = n.to_double()
    pow_fact *= -x / nf
    let term = pow_fact / (a + nf)
    sum += term
    if !is_finite(sum) {
      return Err(DidNotConverge("gamma small-a series became non-finite"))
    }
    if term.abs() <= sum.abs() * CF_EPS {
      let q = head - a * scale * sum
      if !is_finite(q) {
        return Err(PrecisionExhausted("gamma small-a value not finite"))
      }
      return Ok(if q < 0.0 { 0.0 } else if q > 1.0 { 1.0 } else { q })
    }
  }
  Err(DidNotConverge("gamma small-a series did not converge"))
}

///|
/// Upper regularized incomplete gamma function Q(a, x) with configurable iteration limit.
pub fn gamma_q_limited(
  a : Double,
  x : Double,
  max_iter : Int32,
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
  if a <= 0.5 && x < a + 1.0 {
    return gamma_q_small_a(a, x, max_iter)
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
  let direct = df1 / df2 * f
  let ratio = if is_finite(direct) && direct > 0.0 {
    direct
  } else {
    let log_r = @math.ln(df1) + @math.ln(f) - @math.ln(df2)
    if log_r > 700.0 || log_r < -700.0 {
      return Err(PrecisionExhausted("f_pvalue: scaled ratio out of range"))
    }
    @math.exp(log_r)
  }
  if !is_finite(ratio) || ratio <= 0.0 {
    return Err(
      PrecisionExhausted("f_pvalue: scaled ratio underflowed or overflowed"),
    )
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
