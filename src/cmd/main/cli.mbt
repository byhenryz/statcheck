///|
const USAGE : String =
  #|Usage:
  #|  statcheck check <input.txt> [--alpha 0.05] [--one-tailed] [--json] [--strict]
  #|  statcheck table <input.csv> [--alpha 0.05] [--one-tailed] [--json] [--strict]
  #|  statcheck --version
  #|

///|
const VERSION_TEXT : String = "statcheck 0.1.0\n"

///|
#derive(Eq, Debug)
enum Mode {
  Check
  Table
}

///|
#derive(Eq, Debug)
struct CliOptions {
  mode : Mode
  input_path : String
  alpha : Double
  one_tailed : Bool
  json : Bool
  strict : Bool
}

///|
#derive(Eq, Debug)
enum ParsedCommand {
  Help
  Version
  Run(CliOptions)
}

///|
#derive(Eq, Debug)
struct CliOutcome {
  exit_code : Int32
  stdout_text : String
  stderr_text : String
}

///|
fn parse_alpha_arg(raw : String) -> Result[Double, String] {
  let dec = match @interval.parse_decimal(raw) {
    Ok(d) => d
    Err(InvalidSyntax(m) | Overflow(m) | Underflow(m)) =>
      return Err("invalid --alpha value '\{raw}': \{m}")
  }
  // Both the original decimal literal and its Double conversion must lie strictly in (0, 1).
  if !dec.in_open_unit_interval() || dec.value <= 0.0 || dec.value >= 1.0 {
    return Err(
      "invalid --alpha value '\{raw}': must be strictly between 0 and 1",
    )
  }
  Ok(dec.value)
}

///|
fn parse_cli_args(args : Array[String]) -> Result[ParsedCommand, String] {
  if args.is_empty() {
    return Err("missing command (expected 'check' or 'table')")
  }
  if args.length() == 1 && (args[0] == "--help" || args[0] == "-h") {
    return Ok(Help)
  }
  if args.length() == 1 && (args[0] == "--version" || args[0] == "-V") {
    return Ok(Version)
  }
  let mode = match args[0] {
    "check" => Check
    "table" => Table
    other =>
      return Err("unknown command '\{other}' (expected 'check' or 'table')")
  }
  let mut input_path : String? = None
  let mut alpha = 0.05
  let mut seen_alpha = false
  let mut one_tailed = false
  let mut seen_one_tailed = false
  let mut json = false
  let mut seen_json = false
  let mut strict = false
  let mut seen_strict = false
  let mut i = 1
  while i < args.length() {
    let arg = args[i]
    if arg == "--alpha" {
      if seen_alpha {
        return Err("duplicate option '--alpha'")
      }
      if i + 1 >= args.length() {
        return Err("missing value for '--alpha'")
      }
      alpha = match parse_alpha_arg(args[i + 1]) {
        Ok(v) => v
        Err(msg) => return Err(msg)
      }
      seen_alpha = true
      i += 2
    } else if arg.has_prefix("--alpha=") {
      if seen_alpha {
        return Err("duplicate option '--alpha'")
      }
      let raw_val = arg.strip_prefix("--alpha=").unwrap().to_owned()
      if raw_val.is_empty() {
        return Err("missing value for '--alpha'")
      }
      alpha = match parse_alpha_arg(raw_val) {
        Ok(v) => v
        Err(msg) => return Err(msg)
      }
      seen_alpha = true
      i += 1
    } else if arg == "--one-tailed" {
      if seen_one_tailed {
        return Err("duplicate option '--one-tailed'")
      }
      one_tailed = true
      seen_one_tailed = true
      i += 1
    } else if arg == "--json" {
      if seen_json {
        return Err("duplicate option '--json'")
      }
      json = true
      seen_json = true
      i += 1
    } else if arg == "--strict" {
      if seen_strict {
        return Err("duplicate option '--strict'")
      }
      strict = true
      seen_strict = true
      i += 1
    } else if arg.has_prefix("-") {
      return Err("unknown option '\{arg}'")
    } else {
      match input_path {
        None => input_path = Some(arg)
        Some(_) => return Err("unexpected extra positional argument '\{arg}'")
      }
      i += 1
    }
  }
  match input_path {
    None => Err("missing input file path")
    Some(path) =>
      Ok(Run({ mode, input_path: path, alpha, one_tailed, json, strict, }))
  }
}

///|
fn run_on_text(opts : CliOptions, text : String) -> CliOutcome {
  let config : @interval.CheckConfig = {
    alpha: opts.alpha,
    one_tailed: opts.one_tailed,
  }
  let (mode_name, entries) = match opts.mode {
    Check => ("check", @parser.parse_apa_text(text))
    Table =>
      match @parser.parse_stat_csv(text) {
        Ok(rows) => ("table", rows)
        Err(@parser.CsvStructureError(line, msg)) =>
          return {
            exit_code: 2,
            stdout_text: "",
            stderr_text: "error: CSV structure error at line \{line}: \{msg}\n",
          }
      }
  }
  let results = entries.map(e => @interval.check_entry(e, config))
  let summary = @report.summarize(results)
  let code = @report.exit_code(summary, opts.strict)
  let out = if opts.json {
    @report.format_json(results, config, mode_name, opts.strict)
  } else {
    @report.format_text(results, config, mode_name)
  }
  { exit_code: code, stdout_text: out, stderr_text: "", }
}
