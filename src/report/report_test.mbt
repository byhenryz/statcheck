///|
test "report text, JSON parsing, five-tier counts, null fields, and strict exit codes" {
  let apa = "Line 1 ok: t(28) = 2.15, p = .04.\n" +
    "Line 2 round: t(28) = 2.10, p = .05.\n" +
    "Line 3 incons: F(2, 45) = 3.45, p = .01.\n" +
    "Line 4 dec: t(28) = 2.20, p = .40.\n" +
    "Line 5 bad: r(20) = 1.25, p = .01.\n"
  let config = @interval.CheckConfig::default()
  let results = @parser.parse_apa_text(apa).map(e => {
    @interval.check_entry(e, config)
  })
  let summary = @report.summarize(results)
  assert_eq(summary.total, 5)
  assert_eq(summary.consistent, 1)
  assert_eq(summary.consistent_by_rounding, 1)
  assert_eq(summary.inconsistent, 1)
  assert_eq(summary.decision_error, 1)
  assert_eq(summary.incomplete, 1)
  assert_eq(@report.exit_code(summary, false), 1)
  assert_eq(@report.exit_code(summary, true), 1)

  // Text report preserves order, line numbers, snippets, p_point/p_lo/p_hi, reason, and summary counts
  let text = @report.format_text(results, config, "check")
  assert_true(text.contains("line 1 | Consistent | t(28) = 2.15, p = .04"))
  assert_true(
    text.contains("line 2 | ConsistentByRounding | t(28) = 2.10, p = .05"),
  )
  assert_true(text.contains("line 3 | Inconsistent | F(2, 45) = 3.45, p = .01"))
  assert_true(text.contains("line 4 | DecisionError | t(28) = 2.20, p = .40"))
  assert_true(text.contains("line 5 | Incomplete | r(20) = 1.25, p = .01"))
  assert_true(text.contains("p_point=null p_lo=null p_hi=null"))
  assert_true(text.contains("reason: r statistic must lie in [-1, 1]"))
  assert_true(
    text.contains(
      "total=5 consistent=1 consistent_by_rounding=1 inconsistent=1 decision_error=1 incomplete=1",
    ),
  )

  // JSON report parses cleanly with stdlib @json.parse on Native / JS / Wasm-GC
  let json_str = @report.format_json(results, config, "check", false)
  let parsed = @json.parse(json_str) catch {
    e => fail("report JSON failed to parse: \{e}")
  }
  match parsed {
    Object(root) => {
      assert_eq(root.get("mode"), Some(Json::string("check")))
      assert_eq(root.get("alpha"), Some(Json::number(0.05)))
      assert_eq(root.get("one_tailed"), Some(Json::boolean(false)))
      assert_eq(root.get("strict"), Some(Json::boolean(false)))
      match root.get("summary") {
        Some(Object(sum_obj)) => {
          assert_eq(sum_obj.get("total"), Some(Json::number(5.0)))
          assert_eq(sum_obj.get("consistent"), Some(Json::number(1.0)))
          assert_eq(
            sum_obj.get("consistent_by_rounding"),
            Some(Json::number(1.0)),
          )
          assert_eq(sum_obj.get("inconsistent"), Some(Json::number(1.0)))
          assert_eq(sum_obj.get("decision_error"), Some(Json::number(1.0)))
          assert_eq(sum_obj.get("incomplete"), Some(Json::number(1.0)))
        }
        _ => fail("missing summary object")
      }
      match root.get("results") {
        Some(Array(items)) => {
          assert_eq(items.length(), 5)
          match items[4] {
            Object(bad) => {
              assert_eq(bad.get("verdict"), Some(Json::string("Incomplete")))
              assert_eq(bad.get("p_point"), Some(Json::null()))
              assert_eq(bad.get("p_lo"), Some(Json::null()))
              assert_eq(bad.get("p_hi"), Some(Json::null()))
              assert_true(bad.get("reason") is Some(String(_)))
            }
            _ => fail("expected result object at index 4")
          }
        }
        _ => fail("missing results array")
      }
    }
    _ => fail("expected top-level JSON object")
  }
}

///|
test "report empty results, strict vs default exit code on Incomplete, and JSON escaping" {
  let config = @interval.CheckConfig::default()
  // Empty input -> total=0, exit 0 in both default and strict modes
  let empty : Array[@interval.CheckResult] = []
  let empty_sum = @report.summarize(empty)
  assert_eq(empty_sum.total, 0)
  assert_eq(@report.exit_code(empty_sum, false), 0)
  assert_eq(@report.exit_code(empty_sum, true), 0)
  let empty_json = @report.format_json(empty, config, "table", true)
  let empty_parsed = @json.parse(empty_json) catch {
    e => fail("empty JSON failed to parse: \{e}")
  }
  assert_true(empty_parsed is Object(_))

  // Only Incomplete -> exit 0 default, exit 1 under --strict
  let inc_entry : @interval.StatEntry = {
    line: 3,
    snippet: "quote \" and slash \\ and tab \t test",
    test_kind: Some(R),
    df1_raw: Some("20"),
    df2_raw: None,
    stat_raw: Some("1.5"),
    op: Some(Eq),
    p_raw: Some(".01"),
    tail: Default,
    parse_error: None,
  }
  let inc_res = [@interval.check_entry(inc_entry, config)]
  let inc_sum = @report.summarize(inc_res)
  assert_eq(@report.exit_code(inc_sum, false), 0)
  assert_eq(@report.exit_code(inc_sum, true), 1)
  let esc_json = @report.format_json(inc_res, config, "check", true)
  let esc_parsed = @json.parse(esc_json) catch {
    e => fail("escaped JSON failed to parse: \{e}")
  }
  match esc_parsed {
    Object(root) =>
      match root.get("results") {
        Some(Array(items)) =>
          match items[0] {
            Object(obj) =>
              assert_eq(
                obj.get("snippet"),
                Some(Json::string("quote \" and slash \\ and tab \t test")),
              )
            _ => fail("expected item object")
          }
        _ => fail("expected results array")
      }
    _ => fail("expected top-level JSON object")
  }
}
