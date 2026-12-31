///|
test "CLI arg parsing accepts check/table options and rejects bad, duplicate, missing, or out-of-range alpha" {
  // Valid check and table invocations (options before or after path, --alpha= form)
  match
    parse_cli_args([
      "check", "paper.txt", "--alpha", "0.01", "--one-tailed", "--json", "--strict",
    ]) {
    Ok(Run(o)) => {
      assert_true(o.mode is Check)
      assert_eq(o.input_path, "paper.txt")
      assert_eq(o.alpha, 0.01)
      assert_eq(o.one_tailed, true)
      assert_eq(o.json, true)
      assert_eq(o.strict, true)
    }
    _ => fail("expected valid check command")
  }
  match parse_cli_args(["table", "--alpha=.05", "stats.csv"]) {
    Ok(Run(o)) => {
      assert_true(o.mode is Table)
      assert_eq(o.input_path, "stats.csv")
      assert_eq(o.alpha, 0.05)
      assert_eq(o.one_tailed, false)
      assert_eq(o.json, false)
      assert_eq(o.strict, false)
    }
    _ => fail("expected valid table command")
  }
  assert_true(parse_cli_args(["--help"]) is Ok(Help))
  assert_true(parse_cli_args(["--version"]) is Ok(Version))
  assert_true(parse_cli_args(["-V"]) is Ok(Version))

  // Invalid / missing / duplicate options -> Err (exit 2)
  assert_true(parse_cli_args([]) is Err(_))
  assert_true(parse_cli_args(["unknown", "a.txt"]) is Err(_))
  assert_true(parse_cli_args(["check"]) is Err(_))
  assert_true(parse_cli_args(["check", "a.txt", "b.txt"]) is Err(_))
  assert_true(parse_cli_args(["check", "a.txt", "--bogus"]) is Err(_))
  assert_true(parse_cli_args(["check", "a.txt", "--json", "--json"]) is Err(_))
  assert_true(
    parse_cli_args(["check", "a.txt", "--strict", "--strict"]) is Err(_),
  )
  assert_true(
    parse_cli_args(["check", "a.txt", "--one-tailed", "--one-tailed"]) is Err(_),
  )
  assert_true(
    parse_cli_args(["check", "a.txt", "--alpha", "0.05", "--alpha", "0.01"])
    is Err(_),
  )
  assert_true(parse_cli_args(["check", "a.txt", "--alpha"]) is Err(_))
  assert_true(parse_cli_args(["check", "a.txt", "--alpha="]) is Err(_))

  // Alpha must be fixed-point decimal strictly in (0, 1) both originally and as Double
  assert_true(parse_cli_args(["check", "a.txt", "--alpha", "0"]) is Err(_))
  assert_true(parse_cli_args(["check", "a.txt", "--alpha", "1"]) is Err(_))
  assert_true(parse_cli_args(["check", "a.txt", "--alpha", "-0.05"]) is Err(_))
  assert_true(parse_cli_args(["check", "a.txt", "--alpha", "1.05"]) is Err(_))
  assert_true(parse_cli_args(["check", "a.txt", "--alpha", "1e-2"]) is Err(_))
  assert_true(parse_cli_args(["check", "a.txt", "--alpha", "NaN"]) is Err(_))
  assert_true(
    parse_cli_args(["check", "a.txt", "--alpha", "0.99999999999999999999"])
    is Err(_),
  )
}

///|
test "CLI run_on_text covers check/table exit codes 0/1/2, strict mode, empty matches, and JSON output" {
  // Check: consistent -> 0
  let ok_opts : CliOptions = {
    mode: Check,
    input_path: "ok.txt",
    alpha: 0.05,
    one_tailed: false,
    json: true,
    strict: false,
  }
  let r0 = run_on_text(ok_opts, "t(28) = 2.15, p = .04.")
  assert_eq(r0.exit_code, 0)
  assert_eq(r0.stderr_text, "")
  assert_true(
    (@json.parse(r0.stdout_text) catch { _ => fail("bad json") }) is Object(_),
  )

  // Check: zero matches -> total 0, exit 0 even with --strict
  let empty_r = run_on_text(
    { ..ok_opts, strict: true, },
    "No statistical tests here.\n",
  )
  assert_eq(empty_r.exit_code, 0)
  assert_true(empty_r.stdout_text.contains("\"total\": 0"))

  // Check: Incomplete only -> exit 0 default, exit 1 --strict
  let inc_default = run_on_text(ok_opts, "r(20) = 1.25, p = .01.")
  assert_eq(inc_default.exit_code, 0)
  let inc_strict = run_on_text(
    { ..ok_opts, strict: true, },
    "r(20) = 1.25, p = .01.",
  )
  assert_eq(inc_strict.exit_code, 1)

  // Table: header-only CSV -> total 0, exit 0
  let tbl_opts : CliOptions = {
    mode: Table,
    input_path: "t.csv",
    alpha: 0.05,
    one_tailed: false,
    json: false,
    strict: false,
  }
  let hdr_only = run_on_text(tbl_opts, "test,df1,df2,stat,op,p\n")
  assert_eq(hdr_only.exit_code, 0)
  assert_true(hdr_only.stdout_text.contains("total=0"))

  // Table: missing header -> exit 2 with stderr and empty stdout
  let bad_csv = run_on_text(tbl_opts, "")
  assert_eq(bad_csv.exit_code, 2)
  assert_eq(bad_csv.stdout_text, "")
  assert_true(bad_csv.stderr_text.contains("line 1"))

  // Table: decision error -> exit 1
  let dec_csv = run_on_text(
    tbl_opts, "test,df1,df2,stat,op,p\nt,28,,2.20,=,.40\n",
  )
  assert_eq(dec_csv.exit_code, 1)
  assert_true(dec_csv.stdout_text.contains("DecisionError"))
}
