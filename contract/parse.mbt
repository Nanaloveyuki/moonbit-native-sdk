///|
pub fn parse_manifest(input : StringView) -> Manifest raise ManifestError {
  parse(input, baseline=false)
}

///|
pub fn parse_baseline(input : StringView) -> Manifest raise ManifestError {
  parse(input, baseline=true)
}

///|
fn parse(input : StringView, baseline~ : Bool) -> Manifest raise ManifestError {
  let root = @json.parse(
    input,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    error => raise InvalidManifest(error.to_string())
  }
  let fields = expect_object(root, "manifest")
  check_fields(
    fields,
    ["schema", "library", "threading", "statuses", "functions"],
    "manifest",
  )
  if expect_int(required(fields, "schema", "manifest"), "schema") != 1 {
    raise InvalidManifest("schema must be 1")
  }
  let library = read_string(fields, "library", "manifest")
  let threading = read_string(fields, "threading", "manifest")
  let statuses = parse_statuses(required(fields, "statuses", "manifest"))
  let functions : Array[Function] = []
  for
    index, value in expect_array(
      required(fields, "functions", "manifest"),
      "functions",
    ) {
    functions.push(parse_function(value, "functions[\{index}]", baseline~))
  }
  let manifest = { library, threading, statuses, functions, }
  validate(manifest, baseline~)
  manifest
}

///|
fn parse_statuses(value : Json) -> Map[String, Int32] raise ManifestError {
  let statuses : Map[String, Int32] = Map([])
  for name, value in expect_object(value, "statuses") {
    statuses[name] = expect_int(value, "statuses.\{name}")
  }
  statuses
}

///|
fn parse_function(
  value : Json,
  path : String,
  baseline~ : Bool,
) -> Function raise ManifestError {
  let fields = expect_object(value, path)
  if baseline {
    check_fields(fields, ["name", "returns", "params"], path)
  } else {
    check_fields(fields, ["name", "implementation", "returns", "params"], path)
  }
  let name = read_string(fields, "name", path)
  let implementation = if baseline {
    ""
  } else {
    read_string(fields, "implementation", path)
  }
  let returns = read_string(fields, "returns", path)
  let params : Array[Parameter] = []
  for
    index, value in expect_array(
      required(fields, "params", path),
      "\{path}.params",
    ) {
    params.push(parse_parameter(value, "\{path}.params[\{index}]"))
  }
  { name, implementation, returns, params, }
}

///|
fn parse_parameter(
  value : Json,
  path : String,
) -> Parameter raise ManifestError {
  let fields = expect_object(value, path)
  check_fields(
    fields,
    ["name", "type", "direction", "ownership", "release"],
    path,
  )
  {
    name: read_string(fields, "name", path),
    kind: read_string(fields, "type", path),
    direction: read_string(fields, "direction", path),
    ownership: optional_string(fields, "ownership", path),
    release: optional_string(fields, "release", path),
  }
}

///|
fn check_fields(
  fields : Map[String, Json],
  allowed : ArrayView[String],
  path : String,
) -> Unit raise ManifestError {
  for field in fields.keys() {
    if !allowed.contains(field) {
      raise InvalidManifest("\{path}.\{field} is unknown")
    }
  }
}

///|
fn required(
  fields : Map[String, Json],
  key : String,
  path : String,
) -> Json raise ManifestError {
  match fields.get(key) {
    Some(value) => value
    None => raise InvalidManifest("\{path}.\{key} is required")
  }
}

///|
fn read_string(
  fields : Map[String, Json],
  key : String,
  path : String,
) -> String raise ManifestError {
  expect_string(required(fields, key, path), "\{path}.\{key}")
}

///|
fn optional_string(
  fields : Map[String, Json],
  key : String,
  path : String,
) -> String? raise ManifestError {
  match fields.get(key) {
    Some(value) => Some(expect_string(value, "\{path}.\{key}"))
    None => None
  }
}

///|
fn expect_object(
  value : Json,
  path : String,
) -> Map[String, Json] raise ManifestError {
  match value {
    Object(fields) => fields
    _ => raise InvalidManifest("\{path} must be an object")
  }
}

///|
fn expect_array(value : Json, path : String) -> Array[Json] raise ManifestError {
  match value {
    Array(items) => items
    _ => raise InvalidManifest("\{path} must be an array")
  }
}

///|
fn expect_string(value : Json, path : String) -> String raise ManifestError {
  match value {
    String(string) => string
    _ => raise InvalidManifest("\{path} must be a string")
  }
}

///|
fn expect_int(value : Json, path : String) -> Int32 raise ManifestError {
  guard value is Number(_, repr=Some(token)) && !token.contains_any(chars=".eE") else {
    raise InvalidManifest("\{path} must be a 32-bit integer")
  }
  @json.from_json(value) catch {
    _ => raise InvalidManifest("\{path} must be a 32-bit integer")
  }
}
