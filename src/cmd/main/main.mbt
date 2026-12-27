///|
fn main {
  let raw_args = @env.args()
  let args : Array[String] = []
  for i in 1..<raw_args.length() {
    args.push(raw_args[i])
  }
  let code = execute_cli(args)
  if code != 0 {
    exit_ffi(code)
  }
}

///|
fn execute_cli(args : Array[String]) -> Int32 {
  let cmd = match parse_cli_args(args) {
    Ok(c) => c
    Err(msg) => {
      write_stderr("error: \{msg}\n")
      return 2
    }
  }
  match cmd {
    Help =>
      match write_stdout(USAGE) {
        Ok(_) => 0
        Err(msg) => {
          write_stderr("error: \{msg}\n")
          2
        }
      }
    Version =>
      match write_stdout(VERSION_TEXT) {
        Ok(_) => 0
        Err(msg) => {
          write_stderr("error: \{msg}\n")
          2
        }
      }
    Run(opts) => {
      let text = match read_utf8_file(opts.input_path) {
        Ok(s) => s
        Err(msg) => {
          write_stderr("error: \{msg}\n")
          return 2
        }
      }
      let outcome = run_on_text(opts, text)
      if !outcome.stdout_text.is_empty() {
        match write_stdout(outcome.stdout_text) {
          Ok(_) => ()
          Err(msg) => {
            write_stderr("error: \{msg}\n")
            return 2
          }
        }
      }
      if !outcome.stderr_text.is_empty() {
        write_stderr(outcome.stderr_text)
      }
      outcome.exit_code
    }
  }
}
