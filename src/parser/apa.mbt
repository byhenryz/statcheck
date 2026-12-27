///|
fn is_ws(ch : Char) -> Bool {
  ch == ' ' || ch == '\t'
}

///|
fn is_ascii_alpha(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z')
}

///|
fn is_ascii_digit(ch : Char) -> Bool {
  ch >= '0' && ch <= '9'
}

///|
fn is_word_char(ch : Char) -> Bool {
  is_ascii_alpha(ch) ||
  is_ascii_digit(ch) ||
  ch == '_' ||
  ch == '\u{03C7}' ||
  ch == '\u{03A7}' ||
  ch == '\u{00B2}'
}

///|
fn to_lower_ascii(ch : Char) -> Char {
  if ch >= 'A' && ch <= 'Z' {
    Int32::unsafe_to_char(ch.to_int() + 32)
  } else {
    ch
  }
}

///|
fn slice_chars(chars : Array[Char], start : Int32, end : Int32) -> String {
  let buf = StringBuilder()
  for i in start..<end {
    buf.write_char(chars[i])
  }
  buf.to_string()
}

///|
fn trim_ascii_ws(s : String) -> String {
  let chars = s.to_array()
  let mut lo = 0
  let mut hi = chars.length()
  while lo < hi && is_ws(chars[lo]) {
    lo += 1
  }
  while hi > lo && is_ws(chars[hi - 1]) {
    hi -= 1
  }
  slice_chars(chars, lo, hi)
}

///|
fn skip_ws(chars : Array[Char], pos : Int32) -> Int32 {
  let mut i = pos
  while i < chars.length() && is_ws(chars[i]) {
    i += 1
  }
  i
}

///|
fn match_ci_literal(
  chars : Array[Char],
  pos : Int32,
  target : String,
) -> Int32? {
  let t = target.to_array()
  if pos + t.length() > chars.length() {
    return None
  }
  for i in 0..<t.length() {
    if to_lower_ascii(chars[pos + i]) != t[i] {
      return None
    }
  }
  Some(pos + t.length())
}

///|
fn match_test_ident(
  chars : Array[Char],
  pos : Int32,
) -> (@interval.TestKind, Int32)? {
  if pos > 0 && is_word_char(chars[pos - 1]) {
    return None
  }
  // Try longest test identifiers first
  if match_ci_literal(chars, pos, "chi-square") is Some(end) &&
    (end == chars.length() || !is_word_char(chars[end])) {
    return Some((Chi2, end))
  }
  if match_ci_literal(chars, pos, "chi2") is Some(end) &&
    (end == chars.length() || !is_word_char(chars[end])) {
    return Some((Chi2, end))
  }
  if pos + 2 <= chars.length() &&
    (chars[pos] == '\u{03C7}' || chars[pos] == '\u{03A7}') &&
    (chars[pos + 1] == '\u{00B2}' || chars[pos + 1] == '2') &&
    (pos + 2 == chars.length() || !is_word_char(chars[pos + 2])) {
    return Some((Chi2, pos + 2))
  }
  if match_ci_literal(chars, pos, "x2") is Some(end) &&
    (end == chars.length() || !is_word_char(chars[end])) {
    return Some((Chi2, end))
  }
  if pos < chars.length() &&
    (pos + 1 == chars.length() || !is_word_char(chars[pos + 1])) {
    match to_lower_ascii(chars[pos]) {
      't' => Some((T, pos + 1))
      'f' => Some((F, pos + 1))
      'z' => Some((Z, pos + 1))
      'r' => Some((R, pos + 1))
      _ => None
    }
  } else {
    None
  }
}

///|
fn match_one_tailed_word(chars : Array[Char], pos : Int32) -> Int32? {
  if pos > 0 && is_word_char(chars[pos - 1]) {
    return None
  }
  for pat in ["one-tailed", "one-sided"] {
    if match_ci_literal(chars, pos, pat) is Some(end) &&
      (end == chars.length() || !is_word_char(chars[end])) {
      return Some(end)
    }
  }
  None
}

///|
/// Check whether a `one-tailed` or `one-sided` hint immediately precedes `test_pos`
/// (with only ASCII whitespace in between, and after `min_start`).
fn find_prefix_one_tailed(
  chars : Array[Char],
  test_pos : Int32,
  min_start : Int32,
) -> Int32? {
  let mut end = test_pos
  while end > min_start && is_ws(chars[end - 1]) {
    end -= 1
  }
  if end == test_pos {
    return None
  }
  for pat in ["one-tailed", "one-sided"] {
    let len = pat.length()
    if end - len >= min_start {
      let start = end - len
      if match_one_tailed_word(chars, start) is Some(m_end) && m_end == end {
        return Some(start)
      }
    }
  }
  None
}

///|
/// Check for suffix `(one-tailed)` / `(one-sided)` or `, one-tailed` / `, one-sided`
/// immediately after the p-clause.
fn match_suffix_one_tailed(chars : Array[Char], pos : Int32) -> Int32? {
  let cur = skip_ws(chars, pos)
  if cur >= chars.length() {
    return None
  }
  if chars[cur] == '(' {
    let inner = skip_ws(chars, cur + 1)
    if match_one_tailed_word(chars, inner) is Some(after_word) {
      let close = skip_ws(chars, after_word)
      if close < chars.length() && chars[close] == ')' {
        return Some(close + 1)
      }
    }
    return None
  }
  if chars[cur] == ',' {
    let inner = skip_ws(chars, cur + 1)
    if match_one_tailed_word(chars, inner) is Some(after_word) {
      // Do not steal a prefix `one-tailed` that belongs to an immediately following test.
      if !starts_another_test(chars, after_word) {
        return Some(after_word)
      }
    }
  }
  None
}

///|
fn is_token_delim(ch : Char) -> Bool {
  is_ws(ch) ||
  ch == ',' ||
  ch == ';' ||
  ch == ')' ||
  ch == ']' ||
  ch == '(' ||
  ch == '[' ||
  ch == '!' ||
  ch == '?'
}

///|
/// Read a value token starting at `pos`:
/// - keeps thousands-separator commas inside digits (e.g. `1,000`) intact so
///   parse_decimal rejects them rather than truncating to `1`;
/// - stops before sentence-ending `.`, `!`, `?` or immediate `(` (e.g. `.018(one-tailed)`).
fn read_value_token(chars : Array[Char], pos : Int32) -> (String, Int32) {
  let mut end = pos
  while end < chars.length() {
    let ch = chars[end]
    if ch == ',' {
      // Keep `,` inside a digit run like `1,000` so thousands separators are never truncated.
      if end > pos &&
        is_ascii_digit(chars[end - 1]) &&
        end + 1 < chars.length() &&
        is_ascii_digit(chars[end + 1]) {
        end += 1
        continue
      }
      break
    }
    if is_token_delim(ch) {
      break
    }
    if ch == '.' {
      if end + 1 == chars.length() ||
        is_ws(chars[end + 1]) ||
        chars[end + 1] == ')' ||
        chars[end + 1] == ']' ||
        chars[end + 1] == '(' ||
        chars[end + 1] == '[' ||
        chars[end + 1] == ';' ||
        chars[end + 1] == '!' ||
        chars[end + 1] == '?' {
        break
      }
    }
    end += 1
  }
  (slice_chars(chars, pos, end), end)
}

///|
fn is_numeric_candidate(tok : String) -> Bool {
  if tok.is_empty() {
    return false
  }
  let mut has_digit = false
  for ch in tok {
    if is_ascii_digit(ch) {
      has_digit = true
      break
    }
  }
  if has_digit {
    return true
  }
  let low = tok.to_lower()
  low == "nan" ||
  low == "inf" ||
  low == "+inf" ||
  low == "-inf" ||
  low == "infinity" ||
  low == "+infinity" ||
  low == "-infinity"
}

///|
fn split_comma_strings(s : String) -> Array[String] {
  let parts : Array[String] = []
  let buf = StringBuilder()
  for ch in s {
    if ch == ',' {
      parts.push(trim_ascii_ws(buf.to_string()))
      buf.reset()
    } else {
      buf.write_char(ch)
    }
  }
  parts.push(trim_ascii_ws(buf.to_string()))
  parts
}

///|
fn is_positive_integer_str(s : String) -> Bool {
  match @interval.parse_decimal(s) {
    Ok(d) => d.is_positive() && d.is_integer()
    Err(_) => false
  }
}

///|
/// Validate `N = <positive integer>` inside chi2(df, N = 80).
fn is_valid_chi2_n_clause(clause : String) -> Bool {
  let chars = clause.to_array()
  let mut i = skip_ws(chars, 0)
  if i >= chars.length() || to_lower_ascii(chars[i]) != 'n' {
    return false
  }
  i = skip_ws(chars, i + 1)
  if i >= chars.length() || chars[i] != '=' {
    return false
  }
  i = skip_ws(chars, i + 1)
  let rhs = trim_ascii_ws(slice_chars(chars, i, chars.length()))
  is_positive_integer_str(rhs)
}

///|
fn match_compare_op(
  chars : Array[Char],
  pos : Int32,
) -> (@interval.CompareOp, Int32)? {
  if pos >= chars.length() {
    return None
  }
  match chars[pos] {
    '=' => Some((Eq, pos + 1))
    '<' =>
      if pos + 1 < chars.length() && chars[pos + 1] == '=' {
        Some((Le, pos + 2))
      } else {
        Some((Lt, pos + 1))
      }
    '>' =>
      if pos + 1 < chars.length() && chars[pos + 1] == '=' {
        Some((Ge, pos + 2))
      } else {
        Some((Gt, pos + 1))
      }
    '\u{2264}' => Some((Le, pos + 1))
    '\u{2265}' => Some((Ge, pos + 1))
    _ => None
  }
}

///|
/// Check if `pos` begins a new stat test (optionally prefixed with one-tailed/one-sided).
fn starts_another_test(chars : Array[Char], pos : Int32) -> Bool {
  let mut cur = skip_ws(chars, pos)
  if match_one_tailed_word(chars, cur) is Some(after) {
    cur = skip_ws(chars, after)
  }
  match match_test_ident(chars, cur) {
    None => false
    Some((_, after_ident)) => {
      let mut p = skip_ws(chars, after_ident)
      if p < chars.length() && chars[p] == '(' {
        let mut depth = 1
        p += 1
        while p < chars.length() && depth > 0 {
          if chars[p] == '(' {
            depth += 1
          } else if chars[p] == ')' {
            depth -= 1
          }
          p += 1
        }
        p = skip_ws(chars, p)
      }
      p < chars.length() && chars[p] == '='
    }
  }
}

///|
/// Try to consume one skippable named numeric clause like `d = 0.42` or `η² = .12`.
fn try_skip_named_numeric(chars : Array[Char], pos : Int32) -> Int32? {
  let mut cur = skip_ws(chars, pos)
  let name_start = cur
  while cur < chars.length() &&
        chars[cur] != '=' &&
        chars[cur] != ',' &&
        chars[cur] != ';' &&
        chars[cur] != ')' {
    if chars[cur] == '.' &&
      (cur + 1 == chars.length() || is_token_delim(chars[cur + 1])) {
      return None
    }
    cur += 1
  }
  if cur >= chars.length() || chars[cur] != '=' {
    return None
  }
  let name = trim_ascii_ws(slice_chars(chars, name_start, cur))
  if name.is_empty() || name.to_lower() == "p" {
    return None
  }
  let val_start = skip_ws(chars, cur + 1)
  let (tok, after_val) = read_value_token(chars, val_start)
  if !is_numeric_candidate(tok) {
    return None
  }
  Some(after_val)
}

///|
/// Parse all APA statistical test entries from UTF-8 text (line-by-line, 1-based line numbers).
pub fn parse_apa_text(text : String) -> Array[@interval.StatEntry] {
  let entries : Array[@interval.StatEntry] = []
  let raw_lines = text.split("\n").collect()
  for line_idx, raw_line in raw_lines {
    let line_view = raw_line.strip_suffix("\r").unwrap_or(raw_line)
    let chars = line_view.to_owned().to_array()
    let line_no = line_idx + 1
    let mut pos = 0
    let mut last_end = 0
    while pos < chars.length() {
      let (kind, after_ident) = match match_test_ident(chars, pos) {
        Some(pair) => pair
        None => {
          pos += 1
          continue
        }
      }
      let mut cur = skip_ws(chars, after_ident)
      let mut has_parens = false
      let mut df1_raw : String? = None
      let mut df2_raw : String? = None
      let mut parse_error : String? = None

      if cur < chars.length() && chars[cur] == '(' {
        let mut close = cur + 1
        while close < chars.length() && chars[close] != ')' {
          close += 1
        }
        if close >= chars.length() {
          pos += 1
          continue
        }
        has_parens = true
        let inside = trim_ascii_ws(slice_chars(chars, cur + 1, close))
        let parts = split_comma_strings(inside)
        match kind {
          T | R =>
            if parts.length() == 1 {
              if !parts[0].is_empty() {
                df1_raw = Some(parts[0])
              }
            } else {
              parse_error = Some("expected 1 df inside parentheses")
            }
          F =>
            if parts.length() == 2 {
              if !parts[0].is_empty() {
                df1_raw = Some(parts[0])
              }
              if !parts[1].is_empty() {
                df2_raw = Some(parts[1])
              }
            } else {
              parse_error = Some("expected 2 dfs inside F(...)")
            }
          Chi2 =>
            if parts.length() == 1 {
              if !parts[0].is_empty() {
                df1_raw = Some(parts[0])
              }
            } else if parts.length() == 2 {
              if !parts[0].is_empty() {
                df1_raw = Some(parts[0])
              }
              if !is_valid_chi2_n_clause(parts[1]) {
                parse_error = Some("invalid N annotation in chi2(...)")
              }
            } else {
              parse_error = Some("too many arguments inside chi2(...)")
            }
          Z => parse_error = Some("z-test must not specify degrees of freedom")
        }
        cur = skip_ws(chars, close + 1)
      }

      // Require `=` followed by a numeric or invalid-numeric candidate to bind a test skeleton.
      if cur >= chars.length() || chars[cur] != '=' {
        pos += 1
        continue
      }
      let stat_start = skip_ws(chars, cur + 1)
      if starts_another_test(chars, stat_start) {
        if has_parens {
          let mut entry_start = pos
          let mut local_one_tailed = false
          if find_prefix_one_tailed(chars, pos, last_end) is Some(hint_start) {
            entry_start = hint_start
            local_one_tailed = true
          }
          entries.push({
            line: line_no,
            snippet: slice_chars(chars, entry_start, cur + 1),
            test_kind: Some(kind),
            df1_raw,
            df2_raw,
            stat_raw: None,
            op: None,
            p_raw: None,
            tail: if local_one_tailed {
              LocalOneTailed
            } else {
              Default
            },
            parse_error: Some("missing statistic before next test"),
          })
          last_end = cur + 1
          pos = stat_start
          continue
        } else {
          pos += 1
          continue
        }
      }
      let (stat_tok, after_stat) = read_value_token(chars, stat_start)
      if !is_numeric_candidate(stat_tok) {
        if !has_parens {
          pos += 1
          continue
        }
        // Bound `t(28) = abc` skeleton with invalid stat candidate -> emit Incomplete.
        if stat_tok.is_empty() {
          pos += 1
          continue
        }
      }

      // Entry is now bound! Check for immediately adjacent prefix one-tailed hint.
      let mut entry_start = pos
      let mut local_one_tailed = false
      if find_prefix_one_tailed(chars, pos, last_end) is Some(hint_start) {
        entry_start = hint_start
        local_one_tailed = true
      }

      let mut scan = after_stat
      let mut op : @interval.CompareOp? = None
      let mut p_raw : String? = None
      let mut skipped = 0
      let mut entry_end = after_stat

      while true {
        let next = skip_ws(chars, scan)
        if next >= chars.length() {
          break
        }
        if chars[next] != ',' {
          break
        }
        let after_comma = skip_ws(chars, next + 1)
        if after_comma >= chars.length() {
          break
        }
        if starts_another_test(chars, after_comma) {
          break
        }
        // Check standalone `ns` (must match full value token; reject malformed e.g. `ns.5`)
        let (cand_tok, after_cand) = read_value_token(chars, after_comma)
        if cand_tok.to_lower() == "ns" {
          op = Some(Ns)
          p_raw = None
          entry_end = after_cand
          break
        }
        if cand_tok.length() > 2 &&
          match_ci_literal(chars, after_comma, "ns") is Some(after_ns_prefix) &&
          !is_ascii_alpha(chars[after_ns_prefix]) {
          if parse_error is None {
            parse_error = Some("invalid ns token '\{cand_tok}'")
          }
          entry_end = after_cand
          break
        }
        // Check `p <op> <val>` or `p = ns`
        if to_lower_ascii(chars[after_comma]) == 'p' &&
          (
            after_comma + 1 == chars.length() ||
            !is_word_char(chars[after_comma + 1])
          ) {
          let op_pos = skip_ws(chars, after_comma + 1)
          if match_compare_op(chars, op_pos) is Some((parsed_op, after_op)) {
            let val_pos = skip_ws(chars, after_op)
            if starts_another_test(chars, val_pos) {
              op = Some(parsed_op)
              if parse_error is None {
                parse_error = Some("missing p-value before next test")
              }
              entry_end = after_op
              break
            }
            let (p_tok, after_p) = read_value_token(chars, val_pos)
            if parsed_op is Eq && p_tok.to_lower() == "ns" {
              op = Some(Ns)
              p_raw = None
              entry_end = after_p
              break
            }
            op = Some(parsed_op)
            if p_tok.is_empty() {
              if parse_error is None {
                parse_error = Some("missing p-value after comparator")
              }
              entry_end = after_op
            } else {
              p_raw = Some(p_tok)
              entry_end = after_p
            }
            break
          }
        }
        // Try skipping at most 2 named numeric fields (e.g., `d = 0.42`)
        if skipped < 2 {
          if try_skip_named_numeric(chars, after_comma) is Some(after_skip) {
            skipped += 1
            scan = after_skip
            continue
          }
        }
        break
      }

      if op is None && parse_error is None {
        parse_error = Some("missing p-value clause")
      } else if op is Some(_) {
        if match_suffix_one_tailed(chars, entry_end) is Some(after_hint) {
          local_one_tailed = true
          entry_end = after_hint
        }
      }

      let tail : @interval.TailSpec = if local_one_tailed {
        LocalOneTailed
      } else {
        Default
      }
      entries.push({
        line: line_no,
        snippet: slice_chars(chars, entry_start, entry_end),
        test_kind: Some(kind),
        df1_raw,
        df2_raw,
        stat_raw: Some(stat_tok),
        op,
        p_raw,
        tail,
        parse_error,
      })
      last_end = entry_end
      pos = entry_end
    }
  }
  entries
}
