///|
fn validate(manifest : Manifest, baseline~ : Bool) -> Unit raise ManifestError {
  let library = manifest.library
  check_identifier(library, "library")
  if library == "moonbit" || library.has_prefix("moonbit_") {
    raise InvalidManifest("library uses the MoonBit runtime namespace")
  }
  if is_windows_device(library) {
    raise InvalidManifest("library \{library} is a reserved Windows filename")
  }
  if manifest.threading != "serialized" {
    raise InvalidManifest("threading must be serialized")
  }
  validate_statuses(manifest.statuses, library)
  let by_name : Map[String, Function] = Map([])
  let symbols : Map[String, Bool] = Map([])
  for function in manifest.functions {
    validate_symbol(function.name, library, "function name")
    add_symbol(symbols, function.name)
    if !baseline {
      validate_symbol(function.implementation, library, "implementation symbol")
      add_symbol(symbols, function.implementation)
    }
    validate_signature(function, library)
    by_name[function.name] = function
  }
  for function in manifest.functions {
    validate_releases(function, by_name)
  }
}

///|
fn validate_statuses(
  statuses : Map[String, Int32],
  library : String,
) -> Unit raise ManifestError {
  if statuses.get("ok") != Some(0) ||
    statuses.get("invalid_argument") != Some(1) {
    raise InvalidManifest(
      "statuses must define ok = 0 and invalid_argument = 1",
    )
  }
  let by_value : Map[Int32, String] = Map([])
  for name, value in statuses {
    check_identifier(name, "statuses.\{name}")
    let macro_name = "\{library}_\{name}"
    if is_c_stdint_macro(macro_name) {
      raise InvalidManifest(
        "statuses.\{name} would redefine the C macro \{macro_name.to_upper()}",
      )
    }
    if value < 0 {
      raise InvalidManifest("statuses.\{name} must be nonnegative")
    }
    if by_value.get(value) is Some(previous) {
      raise InvalidManifest(
        "statuses.\{name} and statuses.\{previous} both use \{value}",
      )
    }
    by_value[value] = name
  }
}

///|
fn is_c_stdint_macro(name : String) -> Bool {
  match name.split("_").collect() {
    [
      "int8"
      | "int16"
      | "int32"
      | "int64"
      | "intmax",
      "min"
      | "max"
      | "width"
      | "c",
    ]
    | [
      "uint8"
      | "uint16"
      | "uint32"
      | "uint64"
      | "uintmax",
      "max"
      | "width"
      | "c",
    ]
    | ["intptr" | "ptrdiff" | "wchar" | "wint", "min" | "max" | "width"]
    | ["uintptr" | "size", "max" | "width"]
    | ["sig", "atomic", "min" | "max" | "width"] => true
    [
      "int",
      "least8"
      | "least16"
      | "least32"
      | "least64"
      | "fast8"
      | "fast16"
      | "fast32"
      | "fast64",
      "min"
      | "max"
      | "width",
    ]
    | [
      "uint",
      "least8"
      | "least16"
      | "least32"
      | "least64"
      | "fast8"
      | "fast16"
      | "fast32"
      | "fast64",
      "max"
      | "width",
    ] => true
    _ => false
  }
}

///|
fn validate_symbol(
  symbol : String,
  library : String,
  label : String,
) -> Unit raise ManifestError {
  check_identifier(symbol, label)
  if !symbol.has_prefix("\{library}_") {
    raise InvalidManifest("\{label} \{symbol} must start with \{library}_")
  }
  if is_sdk_typedef(symbol, library) {
    raise InvalidManifest("\{label} \{symbol} collides with an SDK type")
  }
  if is_reserved_parameter(symbol) || is_reserved_cpp_symbol(symbol) {
    raise InvalidManifest("\{label} \{symbol} uses a reserved C or C++ name")
  }
}

///|
fn validate_signature(
  function : Function,
  library : String,
) -> Unit raise ManifestError {
  let returns = function.returns
  if returns != "status" && returns != "void" && !is_scalar(returns) {
    raise InvalidManifest("\{function.name} has unknown return type \{returns}")
  }
  let parameters : Map[String, Bool] = Map([])
  for parameter in function.params {
    let path = "\{function.name}.\{parameter.name}"
    check_identifier(parameter.name, path)
    if is_reserved_parameter(parameter.name) ||
      is_sdk_typedef(parameter.name, library) {
      raise InvalidManifest("\{path} uses a reserved name")
    }
    add_parameter(parameters, parameter.name, function.name)
    if is_span(parameter.kind) {
      add_parameter(parameters, "\{parameter.name}_len", function.name)
    }
    validate_parameter(parameter, path)
    if returns == "status" {
      if parameter.ownership == Some("consumed") {
        raise InvalidManifest(
          "\{path} can be consumed only by a void release function",
        )
      }
    } else if !(parameter.direction == "in" && is_scalar(parameter.kind)) &&
      !is_release(function) {
      raise InvalidManifest("\{path} requires a status return type")
    }
  }
}

///|
fn validate_parameter(
  parameter : Parameter,
  path : String,
) -> Unit raise ManifestError {
  if parameter.direction != "in" && parameter.direction != "out" {
    raise InvalidManifest("\{path}.direction must be in or out")
  }
  if is_scalar(parameter.kind) {
    if parameter.ownership is Some(_) || parameter.release is Some(_) {
      raise InvalidManifest(
        "\{path} is numeric and cannot declare ownership or release",
      )
    }
  } else if is_span(parameter.kind) || parameter.kind == "handle" {
    if parameter.direction == "out" {
      if parameter.ownership != Some("owned") || parameter.release is None {
        raise InvalidManifest(
          "\{path} requires owned output with a release function",
        )
      }
    } else if (
        parameter.ownership != Some("borrowed") &&
        parameter.ownership != Some("consumed")
      ) ||
      parameter.release is Some(_) {
      raise InvalidManifest(
        "\{path} requires borrowed or consumed input without a release field",
      )
    }
  } else {
    raise InvalidManifest("\{path} has unknown type \{parameter.kind}")
  }
}

///|
fn validate_releases(
  function : Function,
  by_name : Map[String, Function],
) -> Unit raise ManifestError {
  for parameter in function.params {
    if parameter.release is Some(release) {
      let path = "\{function.name}.\{parameter.name}"
      guard by_name.get(release) is Some(target) else {
        raise InvalidManifest(
          "\{path}.release refers to unknown function \{release}",
        )
      }
      guard is_release(target) && target.params[0].kind == parameter.kind else {
        raise InvalidManifest(
          "\{path}.release requires a void function consuming one \{parameter.kind} input",
        )
      }
    }
  }
}

///|
fn is_release(function : Function) -> Bool {
  function.returns == "void" &&
  function.params is [{ direction: "in", ownership: Some("consumed"), .. }]
}

///|
fn add_symbol(
  symbols : Map[String, Bool],
  symbol : String,
) -> Unit raise ManifestError {
  if symbols.get(symbol) is Some(_) {
    raise InvalidManifest("symbol \{symbol} is used more than once")
  }
  symbols[symbol] = true
}

///|
fn add_parameter(
  parameters : Map[String, Bool],
  name : String,
  function : String,
) -> Unit raise ManifestError {
  if parameters.get(name) is Some(_) {
    raise InvalidManifest(
      "\{function} has duplicate parameter or generated length name \{name}",
    )
  }
  parameters[name] = true
}

///|
fn check_identifier(name : String, path : String) -> Unit raise ManifestError {
  if !is_identifier(name) {
    raise InvalidManifest(
      "\{path} must be a lowercase ASCII identifier starting with a letter",
    )
  }
}

///|
fn is_identifier(name : String) -> Bool {
  if name.is_empty() || name.has_suffix("_") || name.contains("__") {
    return false
  }
  for index, char in name.iter2() {
    if !char.is_ascii_lowercase() &&
      (index == 0 || !(char.is_ascii_digit() || char == '_')) {
      return false
    }
  }
  true
}

///|
fn is_sdk_typedef(name : String, library : String) -> Bool {
  name == "\{library}_handle" || name == "\{library}_status"
}

///|
fn is_windows_device(name : String) -> Bool {
  match name {
    "con" | "prn" | "aux" | "nul" => true
    _ =>
      (name.has_prefix("com") || name.has_prefix("lpt")) &&
      name.length() == 4 &&
      name[3:].contains_any(chars="123456789")
  }
}

///|
fn is_reserved_cpp_symbol(name : String) -> Bool {
  match name {
    "and_eq"
    | "char8_t"
    | "char16_t"
    | "char32_t"
    | "co_await"
    | "co_return"
    | "co_yield"
    | "const_cast"
    | "dynamic_cast"
    | "not_eq"
    | "or_eq"
    | "reinterpret_cast"
    | "static_cast"
    | "wchar_t"
    | "xor_eq" => true
    _ => false
  }
}

///|
fn is_reserved_parameter(name : String) -> Bool {
  match name {
    "alignas"
    | "alignof"
    | "asm"
    | "auto"
    | "bool"
    | "break"
    | "case"
    | "char"
    | "const"
    | "constexpr"
    | "continue"
    | "default"
    | "do"
    | "double"
    | "else"
    | "enum"
    | "extern"
    | "false"
    | "float"
    | "for"
    | "goto"
    | "if"
    | "inline"
    | "int"
    | "long"
    | "nullptr"
    | "register"
    | "restrict"
    | "return"
    | "short"
    | "signed"
    | "sizeof"
    | "static"
    | "static_assert"
    | "struct"
    | "switch"
    | "thread_local"
    | "true"
    | "typedef"
    | "typeof"
    | "typeof_unqual"
    | "union"
    | "unsigned"
    | "void"
    | "volatile"
    | "while" => true
    "int8_t"
    | "uint8_t"
    | "int16_t"
    | "uint16_t"
    | "int32_t"
    | "uint32_t"
    | "int64_t"
    | "uint64_t"
    | "intptr_t"
    | "uintptr_t"
    | "intmax_t"
    | "uintmax_t"
    | "max_align_t"
    | "size_t"
    | "ptrdiff_t" => true
    _ => false
  }
}
