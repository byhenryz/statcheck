///|
/// Return the `statcheck` library version string.
pub fn version() -> String {
  "0.1.1"
}

///|
/// Construct a `CheckConfig` (defaults: `alpha = 0.05`, `one_tailed = false`).
pub fn check_config(
  alpha~ : Double = 0.05,
  one_tailed~ : Bool = false,
) -> @interval.CheckConfig {
  { alpha, one_tailed, }
}

///|
/// Extract statistical test reports from APA-style prose using a bounded lexical
/// scanner.
pub fn parse_apa_text(text : String) -> Array[@interval.StatEntry] {
  @parser.parse_apa_text(text)
}

///|
/// Parse a structured CSV statistical table (`test,df1,df2,stat,op,p[,one_tailed]`).
#warnings("-result_error_return")
pub fn parse_stat_csv(
  text : String,
) -> Result[Array[@interval.StatEntry], @parser.CsvStructureError] {
  @parser.parse_stat_csv(text)
}

///|
/// Recompute the point p-value and exact rounding interval `[p_lo, p_hi]` for a
/// single `StatEntry`, returning a five-tier `CheckResult`.
pub fn check_entry(
  entry : @interval.StatEntry,
  config~ : @interval.CheckConfig = @interval.CheckConfig::default(),
) -> @interval.CheckResult {
  @interval.check_entry(entry, config)
}

///|
/// Extract and check all APA statistical reports in `text`.
///
/// # Example
/// ```mbt check
/// test {
///   let results = @statcheck.check_apa(
///     "We found t(28) = 2.15, p = .04, and t(28) = 2.20, p = .40.",
///   )
///   inspect(results.length(), content="2")
///   assert_eq(results[0].verdict, @interval.Consistent)
///   assert_eq(results[1].verdict, @interval.DecisionError)
///   let summary = @statcheck.summarize(results)
///   inspect(summary.decision_error, content="1")
///   inspect(@statcheck.exit_code(summary), content="1")
/// }
/// ```
pub fn check_apa(
  text : String,
  config~ : @interval.CheckConfig = @interval.CheckConfig::default(),
) -> Array[@interval.CheckResult] {
  @parser.parse_apa_text(text).map(entry => @interval.check_entry(entry, config))
}

///|
/// Parse and check all rows in a structured CSV statistical table.
///
/// # Example
/// ```mbt check
/// test {
///   let csv =
///     #|test,df1,df2,stat,op,p
///     #|t,28,,2.15,=,.04
///     #|F,2,45,3.45,=,.01
///     #|
///   let results = @statcheck.check_csv(csv).unwrap()
///   inspect(results.length(), content="2")
///   assert_eq(results[0].verdict, @interval.Consistent)
///   assert_eq(results[1].verdict, @interval.Inconsistent)
/// }
/// ```
#warnings("-result_error_return")
pub fn check_csv(
  text : String,
  config~ : @interval.CheckConfig = @interval.CheckConfig::default(),
) -> Result[Array[@interval.CheckResult], @parser.CsvStructureError] {
  match @parser.parse_stat_csv(text) {
    Ok(entries) =>
      Ok(entries.map(entry => @interval.check_entry(entry, config)))
    Err(e) => Err(e)
  }
}

///|
/// Return the canonical string name of a five-tier `Verdict`.
pub fn verdict_name(verdict : @interval.Verdict) -> String {
  @report.verdict_name(verdict)
}

///|
/// Summarize five-tier verdicts across a batch of `CheckResult` values.
pub fn summarize(
  results : Array[@interval.CheckResult],
) -> @report.SummaryCounts {
  @report.summarize(results)
}

///|
/// Compute the CLI exit code (`0` or `1`) from summary counts and `--strict`.
pub fn exit_code(
  summary : @report.SummaryCounts,
  strict~ : Bool = false,
) -> Int32 {
  @report.exit_code(summary, strict)
}

///|
/// Format ordered verification results as human-readable UTF-8 text.
pub fn format_text(
  results : Array[@interval.CheckResult],
  config~ : @interval.CheckConfig = @interval.CheckConfig::default(),
  mode~ : String = "check",
) -> String {
  @report.format_text(results, config, mode)
}

///|
/// Format ordered verification results as a single RFC-8259 JSON document.
pub fn format_json(
  results : Array[@interval.CheckResult],
  config~ : @interval.CheckConfig = @interval.CheckConfig::default(),
  mode~ : String = "check",
  strict~ : Bool = false,
) -> String {
  @report.format_json(results, config, mode, strict)
}

///|
/// Compute the Student's t tail p-value (two-tailed by default).
pub fn t_pvalue(
  t : Double,
  df : Double,
  one_tailed~ : Bool = false,
) -> Result[Double, @special.SpecialError] {
  @special.t_pvalue(t, df, one_tailed)
}

///|
/// Compute the upper-tail F distribution p-value.
pub fn f_pvalue(
  f : Double,
  df1 : Double,
  df2 : Double,
) -> Result[Double, @special.SpecialError] {
  @special.f_pvalue(f, df1, df2)
}

///|
/// Compute the upper-tail chi-squared distribution p-value.
pub fn chi2_pvalue(
  chi2 : Double,
  df : Double,
) -> Result[Double, @special.SpecialError] {
  @special.chi2_pvalue(chi2, df)
}

///|
/// Compute the standard normal z tail p-value (two-tailed by default).
pub fn z_pvalue(
  z : Double,
  one_tailed~ : Bool = false,
) -> Result[Double, @special.SpecialError] {
  @special.z_pvalue(z, one_tailed)
}

///|
/// Compute the Pearson correlation r tail p-value (two-tailed by default).
pub fn r_pvalue(
  r : Double,
  df : Double,
  one_tailed~ : Bool = false,
) -> Result[Double, @special.SpecialError] {
  @special.r_pvalue(r, df, one_tailed)
}
