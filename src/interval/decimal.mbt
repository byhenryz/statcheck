///|
/// Error returned when parsing a fixed-point decimal literal fails.
#derive(Eq, Debug)
pub(all) enum DecimalError {
  InvalidSyntax(String)
  Overflow(String)
  Underflow(String)
}

///|
/// Exact decimal literal preserving sign, normalized integer digits, and
/// original fractional digits (including trailing zeros for rounding width).
#derive(Eq, Debug)
pub struct DecimalLiteral {
  negative : Bool
  int_digits : String
  frac_digits : String
  decimals : Int32
  value : Double
}

///|
fn is_finite(x : Double) -> Bool {
  x - x == 0.0
}

///|
fn all_zeros(s : String) -> Bool {
  for ch in s {
    if ch != '0' {
      return false
    }
  }
  true
}

///|
fn strip_leading_zeros(s : String) -> String {
  let chars = s.to_array()
  let mut idx = 0
  while idx < chars.length() && chars[idx] == '0' {
    idx += 1
  }
  if idx == chars.length() {
    "0"
  } else {
    let out = StringBuilder()
    for i in idx..<chars.length() {
      out.write_char(chars[i])
    }
    out.to_string()
  }
}

///|
/// Parse an ordinary signed decimal literal (allowing leading-dot like `.04`
/// and Unicode minus `−` / en-dash `–`). Rejects scientific notation, commas,
/// trailing dots, NaN/Inf, and whitespace.
pub fn parse_decimal(raw : String) -> Result[DecimalLiteral, DecimalError] {
  if raw.is_empty() {
    return Err(InvalidSyntax("empty number"))
  }
  let chars = raw.to_array()
  let mut idx = 0
  let mut negative = false
  if chars[0] == '+' {
    idx = 1
  } else if chars[0] == '-' || chars[0] == '\u{2212}' || chars[0] == '\u{2013}' {
    negative = true
    idx = 1
  }
  if idx >= chars.length() {
    return Err(InvalidSyntax("missing digits in '\{raw}'"))
  }
  let int_buf = StringBuilder()
  let frac_buf = StringBuilder()
  let mut seen_dot = false
  let mut int_count = 0
  let mut frac_count = 0
  while idx < chars.length() {
    let ch = chars[idx]
    if ch >= '0' && ch <= '9' {
      if seen_dot {
        frac_buf.write_char(ch)
        frac_count += 1
      } else {
        int_buf.write_char(ch)
        int_count += 1
      }
    } else if ch == '.' && !seen_dot {
      seen_dot = true
    } else {
      return Err(InvalidSyntax("invalid decimal literal '\{raw}'"))
    }
    idx += 1
  }
  if int_count == 0 && frac_count == 0 {
    return Err(InvalidSyntax("missing digits in '\{raw}'"))
  }
  if seen_dot && frac_count == 0 {
    return Err(InvalidSyntax("trailing decimal point in '\{raw}'"))
  }
  let int_raw = if int_count == 0 { "0" } else { int_buf.to_string() }
  let int_digits = strip_leading_zeros(int_raw)
  let frac_digits = frac_buf.to_string()
  let zero = int_digits == "0" && all_zeros(frac_digits)
  let norm_neg = if zero { false } else { negative }
  let canonical = format_decimal_parts(norm_neg, int_digits, frac_digits)
  let value = @string.parse_double(canonical[:]) catch {
    _ => return Err(Overflow("cannot convert '\{raw}' to Double"))
  }
  if !is_finite(value) {
    return Err(Overflow("decimal '\{raw}' overflows IEEE-754 Double"))
  }
  if !zero && value == 0.0 {
    return Err(Underflow("non-zero decimal '\{raw}' underflows to 0.0"))
  }
  Ok({
    negative: norm_neg,
    int_digits,
    frac_digits,
    decimals: frac_count,
    value,
  })
}

///|
fn format_decimal_parts(
  negative : Bool,
  int_digits : String,
  frac_digits : String,
) -> String {
  let out = StringBuilder()
  if negative {
    out.write_char('-')
  }
  out.write_string(int_digits)
  if !frac_digits.is_empty() {
    out.write_char('.')
    out.write_string(frac_digits)
  }
  out.to_string()
}

///|
/// Return true iff the decimal literal represents exact zero.
pub fn DecimalLiteral::is_zero(self : DecimalLiteral) -> Bool {
  self.int_digits == "0" && all_zeros(self.frac_digits)
}

///|
/// Return true iff the decimal literal is strictly greater than zero.
pub fn DecimalLiteral::is_positive(self : DecimalLiteral) -> Bool {
  !self.negative && !self.is_zero()
}

///|
/// Return true iff the decimal literal is strictly less than zero.
pub fn DecimalLiteral::is_negative(self : DecimalLiteral) -> Bool {
  self.negative && !self.is_zero()
}

///|
/// Return true iff the decimal literal has zero fractional part.
pub fn DecimalLiteral::is_integer(self : DecimalLiteral) -> Bool {
  all_zeros(self.frac_digits)
}

///|
/// Exact comparison of |self| against 1: returns -1 (< 1), 0 (== 1), or 1 (> 1).
pub fn DecimalLiteral::cmp_abs_one(self : DecimalLiteral) -> Int32 {
  if self.int_digits.length() > 1 {
    return 1
  }
  let ch = self.int_digits[0]
  if ch == '0' {
    -1
  } else if ch == '1' {
    if all_zeros(self.frac_digits) {
      0
    } else {
      1
    }
  } else {
    1
  }
}

///|
/// Exact decimal check 0 <= self <= 1.
pub fn DecimalLiteral::in_unit_interval(self : DecimalLiteral) -> Bool {
  !self.is_negative() && self.cmp_abs_one() <= 0
}

///|
/// Exact decimal check 0 < self < 1 (used for alpha validation).
pub fn DecimalLiteral::in_open_unit_interval(self : DecimalLiteral) -> Bool {
  self.is_positive() && self.cmp_abs_one() < 0
}

///|
/// Exact decimal check -1 <= self <= 1.
pub fn DecimalLiteral::in_signed_unit_interval(self : DecimalLiteral) -> Bool {
  self.cmp_abs_one() <= 0
}

///|
/// Add an unsigned digit string and a small digit (0..9), returning normalized unsigned digits.
fn add_small_digit(digits : Array[Int32], add : Int32) -> Array[Int32] {
  let out = digits.copy()
  let mut carry = add
  let mut i = out.length() - 1
  while i >= 0 && carry > 0 {
    let sum = out[i] + carry
    out[i] = sum % 10
    carry = sum / 10
    i -= 1
  }
  if carry > 0 {
    let prefixed = [carry]
    for d in out {
      prefixed.push(d)
    }
    prefixed
  } else {
    out
  }
}

///|
/// Subtract a small digit `sub` (0..9) from an unsigned digit array >= `sub`.
fn sub_small_digit(digits : Array[Int32], sub : Int32) -> Array[Int32] {
  let out = digits.copy()
  let mut borrow = sub
  let mut i = out.length() - 1
  while i >= 0 && borrow > 0 {
    if out[i] >= borrow {
      out[i] -= borrow
      borrow = 0
    } else {
      out[i] = out[i] + 10 - borrow
      borrow = 1
    }
    i -= 1
  }
  out
}

///|
/// Compare unsigned digit array representing |x| * 10^(scale) against integer `small` (0..9).
fn is_less_than_small(digits : Array[Int32], small : Int32) -> Bool {
  let mut i = 0
  while i < digits.length() - 1 {
    if digits[i] != 0 {
      return false
    }
    i += 1
  }
  digits[digits.length() - 1] < small
}

///|
fn digits_to_decimal_literal(
  negative : Bool,
  digits : Array[Int32],
  scale : Int32,
) -> Result[DecimalLiteral, DecimalError] {
  let padded = if digits.length() <= scale {
    let arr = Array::make(scale + 1 - digits.length(), 0)
    for d in digits {
      arr.push(d)
    }
    arr
  } else {
    digits
  }
  let split = padded.length() - scale
  let int_buf = StringBuilder()
  for i in 0..<split {
    int_buf.write_char(Int32::unsafe_to_char('0'.to_int() + padded[i]))
  }
  let frac_buf = StringBuilder()
  for i in split..<padded.length() {
    frac_buf.write_char(Int32::unsafe_to_char('0'.to_int() + padded[i]))
  }
  let int_digits = strip_leading_zeros(int_buf.to_string())
  let frac_digits = frac_buf.to_string()
  let zero = int_digits == "0" && all_zeros(frac_digits)
  let norm_neg = if zero { false } else { negative }
  let canonical = format_decimal_parts(norm_neg, int_digits, frac_digits)
  let value = @string.parse_double(canonical[:]) catch {
    _ => return Err(Overflow("cannot convert shifted endpoint to Double"))
  }
  if !is_finite(value) {
    return Err(Overflow("shifted endpoint overflows IEEE-754 Double"))
  }
  if !zero && value == 0.0 {
    return Err(Underflow("non-zero shifted endpoint underflows to 0.0"))
  }
  Ok({ negative: norm_neg, int_digits, frac_digits, decimals: scale, value, })
}

///|
/// Compute exact decimal [self - h, self + h] where h = 0.5 * 10^(-self.decimals).
pub fn DecimalLiteral::rounding_bounds(
  self : DecimalLiteral,
) -> Result[(DecimalLiteral, DecimalLiteral), DecimalError] {
  let scale = self.decimals + 1
  let mag : Array[Int32] = []
  for ch in self.int_digits {
    mag.push(ch.to_int() - '0'.to_int())
  }
  for ch in self.frac_digits {
    mag.push(ch.to_int() - '0'.to_int())
  }
  mag.push(0) // multiply by 10 so h = 5 units at `scale`

  let plus_mag = add_small_digit(mag, 5)
  let (minus_neg, minus_mag) = if is_less_than_small(mag, 5) {
    let last = mag[mag.length() - 1]
    (true, [5 - last])
  } else {
    (false, sub_small_digit(mag, 5))
  }

  let (lo_res, hi_res) = if self.negative {
    // self = -|s|: self - h = -(|s| + h), self + h = -(|s| - h)
    (
      digits_to_decimal_literal(true, plus_mag, scale),
      digits_to_decimal_literal(!minus_neg, minus_mag, scale),
    )
  } else {
    (
      digits_to_decimal_literal(minus_neg, minus_mag, scale),
      digits_to_decimal_literal(false, plus_mag, scale),
    )
  }
  match (lo_res, hi_res) {
    (Ok(lo), Ok(hi)) => Ok((lo, hi))
    (Err(e), _) | (_, Err(e)) => Err(e)
  }
}

///|
/// Exact comparison of two non-negative DecimalLiterals.
pub fn cmp_abs(a : DecimalLiteral, b : DecimalLiteral) -> Int32 {
  if a.int_digits.length() != b.int_digits.length() {
    return a.int_digits.length().compare(b.int_digits.length())
  }
  let c_int = a.int_digits.compare(b.int_digits)
  if c_int != 0 {
    return c_int
  }
  let max_f = if a.frac_digits.length() > b.frac_digits.length() {
    a.frac_digits.length()
  } else {
    b.frac_digits.length()
  }
  let af = a.frac_digits.to_array()
  let bf = b.frac_digits.to_array()
  for i in 0..<max_f {
    let ca = if i < af.length() { af[i] } else { '0' }
    let cb = if i < bf.length() { bf[i] } else { '0' }
    if ca != cb {
      return ca.compare(cb)
    }
  }
  0
}

///|
/// Exact signed comparison of two DecimalLiterals.
pub fn cmp_decimal(a : DecimalLiteral, b : DecimalLiteral) -> Int32 {
  if a.is_zero() && b.is_zero() {
    return 0
  }
  if a.negative != b.negative {
    return if a.negative { -1 } else { 1 }
  }
  let mag = cmp_abs(a, b)
  if a.negative {
    -mag
  } else {
    mag
  }
}

///|
/// Construct the exact decimal literal `0`.
pub fn zero_decimal() -> DecimalLiteral {
  {
    negative: false,
    int_digits: "0",
    frac_digits: "",
    decimals: 0,
    value: 0.0,
  }
}

///|
/// Construct the exact decimal literal `1`.
pub fn one_decimal() -> DecimalLiteral {
  {
    negative: false,
    int_digits: "1",
    frac_digits: "",
    decimals: 0,
    value: 1.0,
  }
}

///|
/// Return the non-negative magnitude of `self` preserving decimal places.
pub fn DecimalLiteral::abs_literal(self : DecimalLiteral) -> DecimalLiteral {
  { ..self, negative: false, value: self.value.abs(), }
}
