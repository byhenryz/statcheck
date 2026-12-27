///|
#borrow(path, ok_out)
extern "c" fn read_file_ffi(path : Bytes, ok_out : @ref.Ref[Int32]) -> Bytes = "statcheck_read_file"

///|
#borrow(data)
extern "c" fn write_stdout_ffi(data : Bytes) -> Int32 = "statcheck_write_stdout"

///|
#borrow(data)
extern "c" fn write_stderr_ffi(data : Bytes) -> Int32 = "statcheck_write_stderr"

///|
extern "c" fn exit_ffi(code : Int32) -> Unit = "statcheck_exit"

///|
fn read_utf8_file(path : String) -> Result[String, String] {
  let ok = @ref.Ref(0)
  let bytes = read_file_ffi(@utf8.encode(path), ok)
  if ok.val == 0 {
    return Err("failed to read file '\{path}'")
  }
  let text = @utf8.decode(bytes) catch {
    _ => return Err("file '\{path}' is not valid UTF-8")
  }
  Ok(text)
}

///|
fn write_stdout(text : String) -> Result[Unit, String] {
  if write_stdout_ffi(@utf8.encode(text)) == 0 {
    Err("failed to write report to stdout")
  } else {
    Ok(())
  }
}

///|
fn write_stderr(text : String) -> Unit {
  write_stderr_ffi(@utf8.encode(text)) |> ignore
}
