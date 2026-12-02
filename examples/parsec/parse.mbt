///|
#external
type ResultSlot

///|
enum AssignmentResult {
  Value(String, String)
  SyntaxError(Int32, Int32, Int32)
}

///|
let status_ok = 0

///|
let status_parse_failed = 2

///|
let status_invalid_utf8 = 3

///|
let status_wrong_result_kind = 4

///|
#owned(result)
extern "c" fn save_result(slot : ResultSlot, result : AssignmentResult) = "mbsdk_parsec_save_result"

///|
let assignment_parser : @parsec.Parser[Char, (String, String)] = {
  let quoted_body = @char.satisfy("quoted text", c => {
      c != '"' && c != '\r' && c != '\n'
    })
    .many()
    .map(chars => String::from_array(chars[:]))
  let quoted_text = @char.char('"').between(quoted_body, @char.char('"'))
  @char.spaces()
  .then_right(@char.identifier())
  .then_left(@char.spaces())
  .then_left(@char.symbol("="))
  .then(quoted_text)
  .then_left(@char.spaces())
}

///|
#export_name("mbsdk_parsec_parse_bytes")
pub fn parse_bytes(input : Bytes, output : ResultSlot) -> Int32 {
  let text = @utf8.decode(input[:]) catch { _ => return status_invalid_utf8 }
  match assignment_parser.parse_all(text.to_array()) {
    Ok((name, value)) => {
      save_result(output, Value(name, value))
      status_ok
    }
    Err(error) => {
      let offset = error.offset()
      let source = @lexer.Source::new(text)
      let position = source.position_at(offset).unwrap()
      save_result(
        output,
        SyntaxError(offset, position.line(), position.column()),
      )
      status_parse_failed
    }
  }
}

///|
#external
type ValueOutput

///|
#borrow(name, value)
extern "c" fn copy_value(
  output : ValueOutput,
  name : Bytes,
  value : Bytes,
) -> Int32 = "mbsdk_parsec_copy_value"

///|
#export_name("mbsdk_parsec_read_value")
pub fn read_value(result : AssignmentResult, output : ValueOutput) -> Int32 {
  match result {
    Value(name, value) =>
      copy_value(output, @utf8.encode(name[:]), @utf8.encode(value[:]))
    SyntaxError(_, _, _) => status_wrong_result_kind
  }
}

///|
#external
type ErrorOutput

///|
extern "c" fn write_error(
  output : ErrorOutput,
  offset : Int32,
  line : Int32,
  column : Int32,
) = "mbsdk_parsec_write_error"

///|
#export_name("mbsdk_parsec_read_error")
pub fn read_error(result : AssignmentResult, output : ErrorOutput) -> Int32 {
  match result {
    SyntaxError(offset, line, column) => {
      write_error(output, offset, line, column)
      status_ok
    }
    Value(_, _) => status_wrong_result_kind
  }
}
