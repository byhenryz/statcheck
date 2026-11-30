///|
pub(all) suberror CsvStructureError {
  CsvStructureError(Int, String)
} derive(Eq, Debug)

///|
fn parse_test_name(s : String) -> @interval.TestKind? {
  let low = s.to_lower()
  if low == "t" {
    Some(T)
  } else if low == "f" {
    Some(F)
  } else if low == "z" {
    Some(Z)
  } else if low == "r" {
    Some(R)
  } else if low == "chi2" ||
    low == "chi-square" ||
    low == "x2" ||
    s == "\u{03C7}\u{00B2}" ||
    s == "\u{03A7}\u{00B2}" ||
    s == "\u{03C7}2" ||
    s == "\u{03A7}2" {
    Some(Chi2)
  } else {
    None
  }
}

///|
fn parse_op_str(s : String) -> @interval.CompareOp? {
  let low = s.to_lower()
  match low {
    "=" => Some(Eq)
    "<" => Some(Lt)
    "<=" | "\u{2264}" => Some(Le)
    ">" => Some(Gt)
    ">=" | "\u{2265}" => Some(Ge)
    "ns" => Some(Ns)
    _ => None
  }
}

///|
fn split_csv_fields(line : String) -> Array[String] {
  let fields : Array[String] = []
  let buf = StringBuilder::new()
  for ch in line {
    if ch == ',' {
      fields.push(trim_ascii_ws(buf.to_string()))
      buf.reset()
    } else {
      buf.write_char(ch)
    }
  }
  fields.push(trim_ascii_ws(buf.to_string()))
  fields
}

///|
fn is_blank_ascii(s : String) -> Bool {
  for ch in s {
    if ch != ' ' && ch != '\t' {
      return false
    }
  }
  true
}

///|
/// Parse a structured CSV statistical table per PRD §3.
/// Structural errors (missing/bad header, quotes, bare CR, wrong column count)
/// return Err(CsvStructureError(line, message)); per-row field semantic errors
/// produce Incomplete entries and continue parsing.
pub fn parse_stat_csv(
  text : String,
) -> Result[Array[@interval.StatEntry], CsvStructureError] {
  let body = text.strip_prefix("\u{feff}").unwrap_or(text[:]).to_owned()
  if body.is_empty() {
    return Err(CsvStructureError(1, "empty CSV input: missing header"))
  }
  let raw_lines = body.split("\n").collect()
  let line_count = if body.has_suffix("\n") {
    raw_lines.length() - 1
  } else {
    raw_lines.length()
  }
  if line_count == 0 {
    return Err(CsvStructureError(1, "empty CSV input: missing header"))
  }

  let clean_lines : Array[String] = []
  for i in 0..<line_count {
    let raw = raw_lines[i]
    let followed_by_lf = i < raw_lines.length() - 1
    let stripped = if followed_by_lf {
      raw.strip_suffix("\r").unwrap_or(raw)
    } else {
      raw
    }
    let line_str = stripped.to_owned()
    for ch in line_str {
      if ch == '\r' {
        return Err(
          CsvStructureError(i + 1, "unsupported bare CR line ending"),
        )
      }
      if ch == '"' {
        return Err(
          CsvStructureError(i + 1, "quoted CSV fields are not supported"),
        )
      }
    }
    clean_lines.push(line_str)
  }

  let header_line = clean_lines[0]
  if is_blank_ascii(header_line) {
    return Err(CsvStructureError(1, "missing CSV header"))
  }
  let header = split_csv_fields(header_line)
  let base_header = ["test", "df1", "df2", "stat", "op", "p"]
  let ext_header = ["test", "df1", "df2", "stat", "op", "p", "one_tailed"]
  let has_tail_col = if header == base_header {
    false
  } else if header == ext_header {
    true
  } else {
    return Err(
      CsvStructureError(
        1,
        "invalid CSV header: expected test,df1,df2,stat,op,p[,one_tailed]",
      ),
    )
  }
  let expected_cols = if has_tail_col { 7 } else { 6 }

  let entries : Array[@interval.StatEntry] = []
  for i in 1..<clean_lines.length() {
    let line_no = i + 1
    let raw_line = clean_lines[i]
    if is_blank_ascii(raw_line) {
      continue
    }
    let cols = split_csv_fields(raw_line)
    if cols.length() != expected_cols {
      return Err(
        CsvStructureError(
          line_no,
          "expected \{expected_cols} columns, got \{cols.length()}",
        ),
      )
    }
    let test_kind = parse_test_name(cols[0])
    let df1_raw = if cols[1].is_empty() { None } else { Some(cols[1]) }
    let df2_raw = if cols[2].is_empty() { None } else { Some(cols[2]) }
    let stat_raw = if cols[3].is_empty() { None } else { Some(cols[3]) }
    let op = parse_op_str(cols[4])
    let p_raw = if cols[5].is_empty() { None } else { Some(cols[5]) }
    let mut parse_error : String? = None
    if test_kind is None {
      parse_error = Some("unknown test type '\{cols[0]}'")
    } else if op is None {
      parse_error = Some("invalid comparison operator '\{cols[4]}'")
    }
    let tail : @interval.TailSpec = if has_tail_col {
      let low = cols[6].to_lower()
      if low.is_empty() {
        Default
      } else if low == "true" {
        Explicit(true)
      } else if low == "false" {
        Explicit(false)
      } else {
        if parse_error is None {
          parse_error = Some("invalid one_tailed boolean '\{cols[6]}'")
        }
        Default
      }
    } else {
      Default
    }
    entries.push({
      line: line_no,
      snippet: raw_line,
      test_kind,
      df1_raw,
      df2_raw,
      stat_raw,
      op,
      p_raw,
      tail,
      parse_error,
    })
  }
  Ok(entries)
}
