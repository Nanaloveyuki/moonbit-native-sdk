///|
pub(all) struct Manifest {
  library : String
  threading : String
  statuses : Map[String, Int32]
  functions : Array[Function]
}

///|
pub(all) struct Function {
  name : String
  implementation : String
  returns : String
  params : Array[Parameter]
}

///|
pub(all) struct Parameter {
  name : String
  kind : String
  direction : String
  ownership : String?
  release : String?
}

///|
pub(all) suberror ManifestError {
  InvalidManifest(String)
}

///|
pub impl Show for ManifestError with fn output(self, logger) {
  let InvalidManifest(message) = self
  logger.write_string(message)
}

///|
fn is_scalar(kind : String) -> Bool {
  match kind {
    "i32" | "u32" | "i64" | "u64" | "f32" | "f64" => true
    _ => false
  }
}

///|
fn is_span(kind : String) -> Bool {
  kind == "bytes" || kind == "utf8"
}
