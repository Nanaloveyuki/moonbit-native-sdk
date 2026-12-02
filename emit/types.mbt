///|
fn is_span(kind : String) -> Bool {
  kind == "bytes" || kind == "utf8"
}

///|
fn c_scalar(kind : String) -> String {
  match kind {
    "i32" | "status" => "int32_t"
    "u32" => "uint32_t"
    "i64" => "int64_t"
    "u64" => "uint64_t"
    "f32" => "float"
    "f64" => "double"
    "void" => "void"
    _ => abort("unknown C scalar type")
  }
}

///|
fn cs_scalar(kind : String) -> String {
  match kind {
    "i32" | "status" => "int"
    "u32" => "uint"
    "i64" => "long"
    "u64" => "ulong"
    "f32" => "float"
    "f64" => "double"
    "void" => "void"
    _ => abort("unknown C# scalar type")
  }
}

///|
fn argument_name(parameter : @contract.Parameter) -> String {
  "_mbsdk_arg_" + parameter.name
}

///|
fn c_args(library : String, f : @contract.Function, internal~ : Bool) -> String {
  let args = []
  for p in f.params {
    let name = argument_name(p)
    let out = p.direction == "out"
    let kind = if internal && (out || is_span(p.kind) || p.kind == "handle") {
      "void *"
    } else if p.kind == "handle" {
      library + (if out { "_handle *" } else { "_handle" })
    } else if is_span(p.kind) {
      let element = if p.kind == "bytes" { "uint8_t" } else { "char" }
      if out {
        element + " **"
      } else if p.ownership == Some("borrowed") {
        "const " + element + " *"
      } else {
        element + " *"
      }
    } else {
      c_scalar(p.kind) + (if out { " *" } else { "" })
    }
    args.push("\{kind} \{name}")
    if is_span(p.kind) {
      let len_type = if !out {
        "uint64_t"
      } else if internal {
        "void *"
      } else {
        "uint64_t *"
      }
      args.push("\{len_type} \{name}_len")
    }
  }
  if args.is_empty() {
    "void"
  } else {
    args.join(", ")
  }
}

///|
fn cs_args(f : @contract.Function) -> String {
  let args = []
  for p in f.params {
    let base = if p.kind == "handle" {
      "void*"
    } else if is_span(p.kind) {
      "byte*"
    } else {
      cs_scalar(p.kind)
    }
    let out = p.direction == "out"
    let kind = base + (if out { "*" } else { "" })
    args.push("\{kind} @\{p.name}")
    if is_span(p.kind) {
      args.push((if out { "ulong*" } else { "ulong" }) + " @\{p.name}_len")
    }
  }
  args.join(", ")
}
