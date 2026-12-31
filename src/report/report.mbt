///|
/// Aggregated counts across all five verification verdict categories.
#derive(Eq, Debug)
pub(all) struct SummaryCounts {
  total : Int32
  consistent : Int32
  consistent_by_rounding : Int32
  inconsistent : Int32
  decision_error : Int32
  incomplete : Int32
}

///|
/// Return the canonical name of a `Verdict`.
pub fn verdict_name(v : @interval.Verdict) -> String {
  match v {
    Consistent => "Consistent"
    ConsistentByRounding => "ConsistentByRounding"
    Inconsistent => "Inconsistent"
    DecisionError => "DecisionError"
    Incomplete => "Incomplete"
  }
}

///|
/// Return the canonical name of a `TestKind`.
pub fn test_kind_name(k : @interval.TestKind) -> String {
  match k {
    T => "t"
    F => "F"
    Chi2 => "chi2"
    Z => "z"
    R => "r"
  }
}

///|
/// Return the canonical string representation of a `CompareOp`.
pub fn compare_op_name(op : @interval.CompareOp) -> String {
  match op {
    Eq => "="
    Lt => "<"
    Le => "<="
    Gt => ">"
    Ge => ">="
    Ns => "ns"
  }
}

///|
/// Tally verdict counts across an ordered array of `CheckResult` records.
pub fn summarize(results : Array[@interval.CheckResult]) -> SummaryCounts {
  let mut consistent = 0
  let mut consistent_by_rounding = 0
  let mut inconsistent = 0
  let mut decision_error = 0
  let mut incomplete = 0
  for r in results {
    match r.verdict {
      Consistent => consistent += 1
      ConsistentByRounding => consistent_by_rounding += 1
      Inconsistent => inconsistent += 1
      DecisionError => decision_error += 1
      Incomplete => incomplete += 1
    }
  }
  {
    total: results.length(),
    consistent,
    consistent_by_rounding,
    inconsistent,
    decision_error,
    incomplete,
  }
}

///|
/// PRD §3 exit code policy:
/// default exits 1 on Inconsistent or DecisionError;
/// --strict also exits 1 on Incomplete; otherwise 0.
pub fn exit_code(summary : SummaryCounts, strict : Bool) -> Int32 {
  if summary.inconsistent > 0 ||
    summary.decision_error > 0 ||
    (strict && summary.incomplete > 0) {
    1
  } else {
    0
  }
}

///|
fn is_finite(x : Double) -> Bool {
  x - x == 0.0
}

///|
fn format_double(x : Double) -> String {
  if !is_finite(x) {
    "null"
  } else if x == 0.0 {
    "0"
  } else {
    x.to_string()
  }
}

///|
fn format_opt_double(v : Double?) -> String {
  match v {
    Some(x) => format_double(x)
    None => "null"
  }
}

///|
fn hex_digit(n : Int32) -> Char {
  if n < 10 {
    Int32::unsafe_to_char('0'.to_int() + n)
  } else {
    Int32::unsafe_to_char('a'.to_int() + (n - 10))
  }
}

///|
fn write_json_string(buf : StringBuilder, s : String) -> Unit {
  buf.write_char('"')
  for ch in s {
    let code = ch.to_int()
    if ch == '"' {
      buf.write_string("\\\"")
    } else if ch == '\\' {
      buf.write_string("\\\\")
    } else if code == 0x08 {
      buf.write_string("\\b")
    } else if code == 0x0C {
      buf.write_string("\\f")
    } else if ch == '\n' {
      buf.write_string("\\n")
    } else if ch == '\r' {
      buf.write_string("\\r")
    } else if ch == '\t' {
      buf.write_string("\\t")
    } else if code < 0x20 {
      buf.write_string("\\u00")
      buf.write_char(hex_digit((code >> 4) & 0xF))
      buf.write_char(hex_digit(code & 0xF))
    } else {
      buf.write_char(ch)
    }
  }
  buf.write_char('"')
}

///|
fn write_json_opt_string(buf : StringBuilder, v : String?) -> Unit {
  match v {
    Some(s) => write_json_string(buf, s)
    None => buf.write_string("null")
  }
}

///|
/// Format ordered diagnostic report as human-readable UTF-8 text.
pub fn format_text(
  results : Array[@interval.CheckResult],
  config : @interval.CheckConfig,
  mode : String,
) -> String {
  let buf = StringBuilder()
  for r in results {
    buf.write_string(
      "line \{r.line} | \{verdict_name(r.verdict)} | \{r.snippet}\n",
    )
    buf.write_string(
      "  p_point=\{format_opt_double(r.p_point)} p_lo=\{format_opt_double(r.p_lo)} p_hi=\{format_opt_double(r.p_hi)} one_tailed=\{r.one_tailed}\n",
    )
    match r.reason {
      Some(msg) => buf.write_string("  reason: \{msg}\n")
      None => ()
    }
  }
  let s = summarize(results)
  buf.write_string(
    "summary: mode=\{mode} alpha=\{format_double(config.alpha)} one_tailed=\{config.one_tailed} total=\{s.total} consistent=\{s.consistent} consistent_by_rounding=\{s.consistent_by_rounding} inconsistent=\{s.inconsistent} decision_error=\{s.decision_error} incomplete=\{s.incomplete}\n",
  )
  buf.to_string()
}

///|
/// Format ordered diagnostic report as a single RFC-8259 JSON document.
pub fn format_json(
  results : Array[@interval.CheckResult],
  config : @interval.CheckConfig,
  mode : String,
  strict : Bool,
) -> String {
  let s = summarize(results)
  let buf = StringBuilder()
  buf.write_string("{\n")
  buf.write_string("  \"mode\": ")
  write_json_string(buf, mode)
  buf.write_string(",\n")
  buf.write_string("  \"alpha\": \{format_double(config.alpha)},\n")
  buf.write_string("  \"one_tailed\": \{config.one_tailed},\n")
  buf.write_string("  \"strict\": \{strict},\n")
  buf.write_string("  \"summary\": {\n")
  buf.write_string("    \"total\": \{s.total},\n")
  buf.write_string("    \"consistent\": \{s.consistent},\n")
  buf.write_string(
    "    \"consistent_by_rounding\": \{s.consistent_by_rounding},\n",
  )
  buf.write_string("    \"inconsistent\": \{s.inconsistent},\n")
  buf.write_string("    \"decision_error\": \{s.decision_error},\n")
  buf.write_string("    \"incomplete\": \{s.incomplete}\n")
  buf.write_string("  },\n")
  buf.write_string("  \"results\": [")
  if results.length() > 0 {
    buf.write_char('\n')
    for i, r in results {
      if i > 0 {
        buf.write_string(",\n")
      }
      buf.write_string("    {\n")
      buf.write_string("      \"line\": \{r.line},\n")
      buf.write_string("      \"snippet\": ")
      write_json_string(buf, r.snippet)
      buf.write_string(",\n")
      buf.write_string("      \"test\": ")
      write_json_opt_string(buf, r.test_kind.map(test_kind_name))
      buf.write_string(",\n")
      buf.write_string("      \"df1\": \{format_opt_double(r.df1)},\n")
      buf.write_string("      \"df2\": \{format_opt_double(r.df2)},\n")
      buf.write_string("      \"stat\": \{format_opt_double(r.stat)},\n")
      buf.write_string("      \"op\": ")
      write_json_opt_string(buf, r.op.map(compare_op_name))
      buf.write_string(",\n")
      buf.write_string(
        "      \"reported_p\": \{format_opt_double(r.reported_p)},\n",
      )
      buf.write_string("      \"one_tailed\": \{r.one_tailed},\n")
      buf.write_string("      \"p_point\": \{format_opt_double(r.p_point)},\n")
      buf.write_string("      \"p_lo\": \{format_opt_double(r.p_lo)},\n")
      buf.write_string("      \"p_hi\": \{format_opt_double(r.p_hi)},\n")
      buf.write_string("      \"verdict\": ")
      write_json_string(buf, verdict_name(r.verdict))
      buf.write_string(",\n")
      buf.write_string("      \"reason\": ")
      write_json_opt_string(buf, r.reason)
      buf.write_string("\n    }")
    }
    buf.write_string("\n  ]\n")
  } else {
    buf.write_string("]\n")
  }
  buf.write_string("}\n")
  buf.to_string()
}
