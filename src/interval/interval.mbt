///|
/// Supported statistical test family (`t`, `F`, `chi2`, `z`, or `r`).
#derive(Eq, Debug)
pub(all) enum TestKind {
  T
  F
  Chi2
  Z
  R
}

///|
/// Comparison operator reported alongside a p-value (`=`, `<`, `<=`, `>`, `>=`, `ns`).
#derive(Eq, Debug)
pub(all) enum CompareOp {
  Eq
  Lt
  Le
  Gt
  Ge
  Ns
}

///|
/// Tail-direction specification carried by an extracted test entry.
#derive(Eq, Debug)
pub(all) enum TailSpec {
  Default
  Explicit(Bool)
  LocalOneTailed
}

///|
/// Five-tier p-value consistency diagnostic verdict.
#derive(Eq, Debug)
pub(all) enum Verdict {
  Consistent
  ConsistentByRounding
  Inconsistent
  DecisionError
  Incomplete
}

///|
/// Real interval with explicit open/closed endpoints (no fixed epsilon padding).
#derive(Eq, Debug)
pub(all) struct Interval {
  lo : Double
  lo_closed : Bool
  hi : Double
  hi_closed : Bool
}

///|
/// Construct a closed real interval `[lo, hi]`.
pub fn Interval::closed(lo : Double, hi : Double) -> Interval {
  { lo, lo_closed: true, hi, hi_closed: true, }
}

///|
/// Return true iff the interval contains no real points.
pub fn Interval::is_empty(self : Interval) -> Bool {
  self.lo > self.hi ||
  (self.lo == self.hi && !(self.lo_closed && self.hi_closed))
}

///|
/// Return true iff finite point `x` lies inside `self` respecting open/closed endpoints.
pub fn Interval::contains(self : Interval, x : Double) -> Bool {
  if self.is_empty() || !is_finite(x) {
    return false
  }
  let above_lo = x > self.lo || (x == self.lo && self.lo_closed)
  let below_hi = x < self.hi || (x == self.hi && self.hi_closed)
  above_lo && below_hi
}

///|
/// Return true iff `self` and `other` have a non-empty intersection respecting open/closed endpoints.
pub fn Interval::intersects(self : Interval, other : Interval) -> Bool {
  if self.is_empty() || other.is_empty() {
    return false
  }
  let lo_ok = self.lo < other.hi ||
    (self.lo == other.hi && self.lo_closed && other.hi_closed)
  let hi_ok = other.lo < self.hi ||
    (other.lo == self.hi && other.lo_closed && self.hi_closed)
  lo_ok && hi_ok
}

///|
/// True iff the interval is non-empty and contained in [0, alpha).
pub fn Interval::is_strictly_sig(self : Interval, alpha : Double) -> Bool {
  !self.is_empty() && (self.hi < alpha || (self.hi == alpha && !self.hi_closed))
}

///|
/// True iff the interval is non-empty and contained in [alpha, 1].
pub fn Interval::is_non_sig(self : Interval, alpha : Double) -> Bool {
  !self.is_empty() && self.lo >= alpha
}

///|
/// Direct interval comparator matching PRD §2 five-tier priority.
/// `p = alpha` is non-significant ([alpha, 1]). Empty `reported` is Inconsistent.
pub fn classify_intervals(
  p_point : Double,
  p_lo : Double,
  p_hi : Double,
  reported : Interval,
  alpha : Double,
) -> Verdict {
  if !is_finite(p_point) ||
    !is_finite(p_lo) ||
    !is_finite(p_hi) ||
    !is_finite(alpha) ||
    alpha <= 0.0 ||
    alpha >= 1.0 ||
    p_lo < 0.0 ||
    p_hi > 1.0 ||
    p_lo > p_point ||
    p_point > p_hi {
    return Incomplete
  }
  let feasible = Interval::closed(p_lo, p_hi)
  if reported.contains(p_point) {
    Consistent
  } else if feasible.intersects(reported) {
    ConsistentByRounding
  } else if (feasible.is_strictly_sig(alpha) && reported.is_non_sig(alpha)) ||
    (feasible.is_non_sig(alpha) && reported.is_strictly_sig(alpha)) {
    DecisionError
  } else {
    Inconsistent
  }
}

///|
/// Extracted statistical test record from APA prose or a CSV table row.
#derive(Eq, Debug)
pub(all) struct StatEntry {
  line : Int32
  snippet : String
  test_kind : TestKind?
  df1_raw : String?
  df2_raw : String?
  stat_raw : String?
  op : CompareOp?
  p_raw : String?
  tail : TailSpec
  parse_error : String?
}

///|
/// Verification configuration specifying significance threshold `alpha` and default tail mode.
#derive(Eq, Debug)
pub(all) struct CheckConfig {
  alpha : Double
  one_tailed : Bool
}

///|
pub extend CheckConfig with Default::{default}

///|
pub impl Default for CheckConfig with fn default() {
  { alpha: 0.05, one_tailed: false, }
}

///|
/// Complete five-tier verification outcome for a single statistical entry.
#derive(Eq, Debug)
pub(all) struct CheckResult {
  line : Int32
  snippet : String
  test_kind : TestKind?
  df1 : Double?
  df2 : Double?
  stat : Double?
  op : CompareOp?
  reported_p : Double?
  one_tailed : Bool
  p_point : Double?
  p_lo : Double?
  p_hi : Double?
  verdict : Verdict
  reason : String?
}

///|
fn incomplete(
  entry : StatEntry,
  one_tailed : Bool,
  df1 : Double?,
  df2 : Double?,
  stat : Double?,
  reported_p : Double?,
  reason : String,
) -> CheckResult {
  {
    line: entry.line,
    snippet: entry.snippet,
    test_kind: entry.test_kind,
    df1,
    df2,
    stat,
    op: entry.op,
    reported_p,
    one_tailed,
    p_point: None,
    p_lo: None,
    p_hi: None,
    verdict: Incomplete,
    reason: Some(reason),
  }
}

///|
fn effective_one_tailed(
  kind : TestKind?,
  tail : TailSpec,
  global_one_tailed : Bool,
) -> Bool {
  match kind {
    Some(F) | Some(Chi2) => false
    _ =>
      match tail {
        Default => global_one_tailed
        Explicit(b) => b
        LocalOneTailed => true
      }
  }
}

///|
fn decimal_error_msg(err : DecimalError) -> String {
  match err {
    InvalidSyntax(m) | Overflow(m) | Underflow(m) => m
  }
}

///|
fn special_error_msg(err : @special.SpecialError) -> String {
  match err {
    InvalidParameter(m) | DidNotConverge(m) | PrecisionExhausted(m) => m
  }
}

///|
/// Build the reported p-value set with exact open/closed literal semantics.
fn build_reported_set(
  op : CompareOp,
  p_raw : String?,
  alpha : Double,
) -> Result[(Double?, Interval), String] {
  match op {
    Ns =>
      match p_raw {
        None => Ok((None, Interval::closed(alpha, 1.0)))
        Some(_) => Err("ns must not include a numeric p-value")
      }
    Eq | Lt | Le | Gt | Ge => {
      let raw = match p_raw {
        Some(s) => s
        None => return Err("missing reported p-value")
      }
      let dec = match parse_decimal(raw) {
        Ok(d) => d
        Err(e) =>
          return Err("invalid reported p-value: " + decimal_error_msg(e))
      }
      if !dec.in_unit_interval() {
        return Err("reported p-value must lie in [0, 1]")
      }
      let q = dec.value
      match op {
        Eq => {
          let (lo_d, hi_d) = match dec.rounding_bounds() {
            Ok(pair) => pair
            Err(e) =>
              return Err(
                "reported p rounding bounds unavailable: " +
                decimal_error_msg(e),
              )
          }
          let zero = zero_decimal()
          let one = one_decimal()
          let lo_clamped = if cmp_decimal(lo_d, zero) < 0 { zero } else { lo_d }
          let hi_clamped = if cmp_decimal(hi_d, one) > 0 { one } else { hi_d }
          if cmp_decimal(lo_clamped, hi_clamped) != 0 &&
            lo_clamped.value == hi_clamped.value {
            return Err(
              "precision exhausted: reported p rounding endpoints collapsed in Double",
            )
          }
          Ok((Some(q), Interval::closed(lo_clamped.value, hi_clamped.value)))
        }
        Lt =>
          Ok((Some(q), { lo: 0.0, lo_closed: true, hi: q, hi_closed: false, }))
        Le => Ok((Some(q), Interval::closed(0.0, q)))
        Gt =>
          Ok((Some(q), { lo: q, lo_closed: false, hi: 1.0, hi_closed: true, }))
        Ge => Ok((Some(q), Interval::closed(q, 1.0)))
        Ns => Err("unreachable")
      }
    }
  }
}

///|
fn eval_stat(
  kind : TestKind,
  stat : Double,
  df1 : Double?,
  df2 : Double?,
  one_tailed : Bool,
) -> Result[Double, @special.SpecialError] {
  match kind {
    T => @special.t_pvalue(stat, df1.unwrap(), one_tailed)
    F => @special.f_pvalue(stat, df1.unwrap(), df2.unwrap())
    Chi2 => @special.chi2_pvalue(stat, df1.unwrap())
    Z => @special.z_pvalue(stat, one_tailed)
    R => @special.r_pvalue(stat, df1.unwrap(), one_tailed)
  }
}

///|
/// Evaluate a single StatEntry with exact literal rounding intervals and 5-tier verdict.
pub fn check_entry(entry : StatEntry, config : CheckConfig) -> CheckResult {
  let one_tailed = effective_one_tailed(
    entry.test_kind,
    entry.tail,
    config.one_tailed,
  )
  if !is_finite(config.alpha) || config.alpha <= 0.0 || config.alpha >= 1.0 {
    return incomplete(
      entry,
      one_tailed,
      None,
      None,
      None,
      None,
      "alpha must be finite and strictly in (0, 1)",
    )
  }
  if entry.parse_error is Some(msg) {
    return incomplete(entry, one_tailed, None, None, None, None, msg)
  }
  let kind = match entry.test_kind {
    Some(k) => k
    None =>
      return incomplete(
        entry,
        one_tailed,
        None,
        None,
        None,
        None,
        "missing or unknown test type",
      )
  }

  // Parse and validate df1 / df2 according to distribution rules.
  let (df1_opt, df2_opt) = match kind {
    Z => {
      if entry.df1_raw is Some(_) || entry.df2_raw is Some(_) {
        return incomplete(
          entry,
          one_tailed,
          None,
          None,
          None,
          None,
          "z-test must not specify degrees of freedom",
        )
      }
      (None, None)
    }
    T | Chi2 | R => {
      if entry.df2_raw is Some(_) {
        return incomplete(
          entry,
          one_tailed,
          None,
          None,
          None,
          None,
          "df2 must be empty for single-df test",
        )
      }
      let raw = match entry.df1_raw {
        Some(s) => s
        None =>
          return incomplete(
            entry,
            one_tailed,
            None,
            None,
            None,
            None,
            "missing df1",
          )
      }
      let dec = match parse_decimal(raw) {
        Ok(d) => d
        Err(e) =>
          return incomplete(
            entry,
            one_tailed,
            None,
            None,
            None,
            None,
            "invalid df1: " + decimal_error_msg(e),
          )
      }
      if !dec.is_positive() {
        return incomplete(
          entry,
          one_tailed,
          Some(dec.value),
          None,
          None,
          None,
          "df1 must be > 0",
        )
      }
      if kind is R && (!dec.is_integer() || dec.value < 1.0) {
        return incomplete(
          entry,
          one_tailed,
          Some(dec.value),
          None,
          None,
          None,
          "r-test requires positive integer df1",
        )
      }
      (Some(dec.value), None)
    }
    F => {
      let raw1 = match entry.df1_raw {
        Some(s) => s
        None =>
          return incomplete(
            entry,
            one_tailed,
            None,
            None,
            None,
            None,
            "missing df1 for F-test",
          )
      }
      let raw2 = match entry.df2_raw {
        Some(s) => s
        None =>
          return incomplete(
            entry,
            one_tailed,
            None,
            None,
            None,
            None,
            "missing df2 for F-test",
          )
      }
      let d1 = match parse_decimal(raw1) {
        Ok(d) => d
        Err(e) =>
          return incomplete(
            entry,
            one_tailed,
            None,
            None,
            None,
            None,
            "invalid df1: " + decimal_error_msg(e),
          )
      }
      let d2 = match parse_decimal(raw2) {
        Ok(d) => d
        Err(e) =>
          return incomplete(
            entry,
            one_tailed,
            Some(d1.value),
            None,
            None,
            None,
            "invalid df2: " + decimal_error_msg(e),
          )
      }
      if !d1.is_positive() || !d2.is_positive() {
        return incomplete(
          entry,
          one_tailed,
          Some(d1.value),
          Some(d2.value),
          None,
          None,
          "F-test requires df1 > 0 and df2 > 0",
        )
      }
      (Some(d1.value), Some(d2.value))
    }
  }

  // Parse and validate test statistic literal and domain.
  let stat_raw = match entry.stat_raw {
    Some(s) => s
    None =>
      return incomplete(
        entry,
        one_tailed,
        df1_opt,
        df2_opt,
        None,
        None,
        "missing test statistic",
      )
  }
  let stat_dec = match parse_decimal(stat_raw) {
    Ok(d) => d
    Err(e) =>
      return incomplete(
        entry,
        one_tailed,
        df1_opt,
        df2_opt,
        None,
        None,
        "invalid test statistic: " + decimal_error_msg(e),
      )
  }
  match kind {
    F | Chi2 =>
      if stat_dec.is_negative() {
        return incomplete(
          entry,
          one_tailed,
          df1_opt,
          df2_opt,
          Some(stat_dec.value),
          None,
          "F/chi2 statistic must be >= 0",
        )
      }
    R =>
      if !stat_dec.in_signed_unit_interval() {
        return incomplete(
          entry,
          one_tailed,
          df1_opt,
          df2_opt,
          Some(stat_dec.value),
          None,
          "r statistic must lie in [-1, 1]",
        )
      }
    T | Z => ()
  }

  // Parse and validate reported p-value and operator.
  let op = match entry.op {
    Some(o) => o
    None =>
      return incomplete(
        entry,
        one_tailed,
        df1_opt,
        df2_opt,
        Some(stat_dec.value),
        None,
        "missing p-value comparison operator",
      )
  }
  let (reported_p, reported_set) = match
    build_reported_set(op, entry.p_raw, config.alpha) {
    Ok(pair) => pair
    Err(msg) =>
      return incomplete(
        entry,
        one_tailed,
        df1_opt,
        df2_opt,
        Some(stat_dec.value),
        None,
        msg,
      )
  }

  // Build exact decimal rounding interval [s - h, s + h] intersected with domain.
  let (s_lo_raw, s_hi_raw) = match stat_dec.rounding_bounds() {
    Ok(pair) => pair
    Err(e) =>
      return incomplete(
        entry,
        one_tailed,
        df1_opt,
        df2_opt,
        Some(stat_dec.value),
        reported_p,
        "statistic rounding bounds unavailable: " + decimal_error_msg(e),
      )
  }
  let zero = zero_decimal()
  let one = one_decimal()
  let neg_one : DecimalLiteral = { ..one, negative: true, value: -1.0, }
  let (dom_lo, dom_hi) = match kind {
    F | Chi2 => {
      let lo = if cmp_decimal(s_lo_raw, zero) < 0 { zero } else { s_lo_raw }
      (lo, s_hi_raw)
    }
    R => {
      let lo = if cmp_decimal(s_lo_raw, neg_one) < 0 {
        neg_one
      } else {
        s_lo_raw
      }
      let hi = if cmp_decimal(s_hi_raw, one) > 0 { one } else { s_hi_raw }
      (lo, hi)
    }
    T | Z => (s_lo_raw, s_hi_raw)
  }

  // Compute effective magnitude bounds [mag_min, mag_max].
  let (mag_min_dec, mag_max_dec) = match kind {
    F | Chi2 => (dom_lo, dom_hi)
    T | Z | R => {
      let lo_abs = dom_lo.abs_literal()
      let hi_abs = dom_hi.abs_literal()
      let max_abs = if cmp_abs(lo_abs, hi_abs) >= 0 { lo_abs } else { hi_abs }
      let min_abs = if cmp_decimal(dom_lo, zero) <= 0 &&
        cmp_decimal(dom_hi, zero) >= 0 {
        zero
      } else if cmp_abs(lo_abs, hi_abs) <= 0 {
        lo_abs
      } else {
        hi_abs
      }
      (min_abs, max_abs)
    }
  }

  // Detect floating-point collapse of distinct rounding endpoints or boundary collapse.
  if cmp_decimal(mag_min_dec, mag_max_dec) != 0 &&
    mag_min_dec.value == mag_max_dec.value {
    return incomplete(
      entry,
      one_tailed,
      df1_opt,
      df2_opt,
      Some(stat_dec.value),
      reported_p,
      "precision exhausted: statistic rounding endpoints collapsed in Double",
    )
  }
  if kind is R {
    if stat_dec.cmp_abs_one() < 0 && stat_dec.value.abs() == 1.0 {
      return incomplete(
        entry,
        one_tailed,
        df1_opt,
        df2_opt,
        Some(stat_dec.value),
        reported_p,
        "precision exhausted: interior |r| < 1 rounded to 1.0 in Double",
      )
    }
    if mag_min_dec.cmp_abs_one() < 0 && mag_min_dec.value == 1.0 {
      return incomplete(
        entry,
        one_tailed,
        df1_opt,
        df2_opt,
        Some(stat_dec.value),
        reported_p,
        "precision exhausted: interior r rounding lower bound rounded to 1.0",
      )
    }
    if mag_max_dec.cmp_abs_one() < 0 && mag_max_dec.value == 1.0 {
      return incomplete(
        entry,
        one_tailed,
        df1_opt,
        df2_opt,
        Some(stat_dec.value),
        reported_p,
        "precision exhausted: interior r rounding upper bound rounded to 1.0",
      )
    }
  }

  // Evaluate p_point, p_lo = p(mag_max), p_hi = p(mag_min).
  let p_point = match
    eval_stat(kind, stat_dec.value, df1_opt, df2_opt, one_tailed) {
    Ok(v) => v
    Err(e) =>
      return incomplete(
        entry,
        one_tailed,
        df1_opt,
        df2_opt,
        Some(stat_dec.value),
        reported_p,
        special_error_msg(e),
      )
  }
  let p_lo = match
    eval_stat(kind, mag_max_dec.value, df1_opt, df2_opt, one_tailed) {
    Ok(v) => v
    Err(e) =>
      return incomplete(
        entry,
        one_tailed,
        df1_opt,
        df2_opt,
        Some(stat_dec.value),
        reported_p,
        special_error_msg(e),
      )
  }
  let p_hi = match
    eval_stat(kind, mag_min_dec.value, df1_opt, df2_opt, one_tailed) {
    Ok(v) => v
    Err(e) =>
      return incomplete(
        entry,
        one_tailed,
        df1_opt,
        df2_opt,
        Some(stat_dec.value),
        reported_p,
        special_error_msg(e),
      )
  }
  if !is_finite(p_point) ||
    !is_finite(p_lo) ||
    !is_finite(p_hi) ||
    p_lo < 0.0 ||
    p_hi > 1.0 ||
    p_lo > p_point ||
    p_point > p_hi {
    return incomplete(
      entry,
      one_tailed,
      df1_opt,
      df2_opt,
      Some(stat_dec.value),
      reported_p,
      "computed p-value interval is not finite or ordered",
    )
  }

  let verdict = classify_intervals(
    p_point,
    p_lo,
    p_hi,
    reported_set,
    config.alpha,
  )
  {
    line: entry.line,
    snippet: entry.snippet,
    test_kind: Some(kind),
    df1: df1_opt,
    df2: df2_opt,
    stat: Some(stat_dec.value),
    op: Some(op),
    reported_p,
    one_tailed,
    p_point: Some(p_point),
    p_lo: Some(p_lo),
    p_hi: Some(p_hi),
    verdict,
    reason: None,
  }
}
