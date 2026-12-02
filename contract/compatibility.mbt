///|
pub fn Manifest::baseline(self : Manifest) -> String {
  let statuses : Map[String, Json] = Map([])
  for name in sorted_statuses(self) {
    statuses[name] = @json.to_json(self.statuses[name])
  }
  let functions = sorted_functions(self).map(fn(function) {
    Json::object({
      "name": Json::string(function.name),
      "returns": Json::string(function.returns),
      "params": Json::array(function.params.map(parameter_json)),
    })
  })
  Json::object({
    "schema": @json.to_json(1),
    "library": Json::string(self.library),
    "threading": Json::string(self.threading),
    "statuses": Json::object(statuses),
    "functions": Json::array(functions),
  }).stringify(indent=2) +
  "\n"
}

///|
fn parameter_json(parameter : Parameter) -> Json {
  let fields : Map[String, Json] = {
    "name": Json::string(parameter.name),
    "type": Json::string(parameter.kind),
    "direction": Json::string(parameter.direction),
  }
  if parameter.ownership is Some(ownership) {
    fields["ownership"] = Json::string(ownership)
  }
  if parameter.release is Some(release) {
    fields["release"] = Json::string(release)
  }
  Json::object(fields)
}

///|
pub fn compare(previous : Manifest, current : Manifest) -> Array[String] {
  let differences = []
  compare_text(differences, "library name", previous.library, current.library)
  compare_text(differences, "threading", previous.threading, current.threading)
  for name in sorted_statuses(previous) {
    let old = previous.statuses[name]
    match current.statuses.get(name) {
      Some(value) if value != old =>
        differences.push("status \{name} changed value from \{old} to \{value}")
      None => differences.push("removed status \{name} (\{old})")
      Some(_) => ()
    }
  }
  let current_functions : Map[String, Function] = Map([])
  for function in current.functions {
    current_functions[function.name] = function
  }
  for function in sorted_functions(previous) {
    match current_functions.get(function.name) {
      Some(next) => compare_function(differences, function, next)
      None => differences.push("removed export \{function.name}")
    }
  }
  differences
}

///|
fn compare_function(
  differences : Array[String],
  old : Function,
  next : Function,
) -> Unit {
  let name = old.name
  compare_text(differences, "\{name} return type", old.returns, next.returns)
  let old_count = old.params.length()
  let next_count = next.params.length()
  if old_count != next_count {
    differences.push(
      "\{name} parameter count changed from \{old_count} to \{next_count}",
    )
  }
  for index in 0..<old_count.min(next_count) {
    let old_parameter = old.params[index]
    let next_parameter = next.params[index]
    let position = index + 1
    let path = "\{name} parameter \{position} (\{old_parameter.name})"
    compare_text(
      differences,
      "\{path} type",
      old_parameter.kind,
      next_parameter.kind,
    )
    compare_text(
      differences,
      "\{path} direction",
      old_parameter.direction,
      next_parameter.direction,
    )
    compare_text(
      differences,
      "\{path} ownership",
      old_parameter.ownership.unwrap_or("none"),
      next_parameter.ownership.unwrap_or("none"),
    )
    compare_text(
      differences,
      "\{path} release",
      old_parameter.release.unwrap_or("none"),
      next_parameter.release.unwrap_or("none"),
    )
  }
}

///|
fn compare_text(
  differences : Array[String],
  field : String,
  old : String,
  next : String,
) -> Unit {
  if old != next {
    differences.push("\{field} changed from \{old} to \{next}")
  }
}

///|
fn sorted_statuses(manifest : Manifest) -> Array[String] {
  let names = manifest.statuses.keys().to_array()
  names.sort()
  names
}

///|
fn sorted_functions(manifest : Manifest) -> Array[Function] {
  let functions = manifest.functions.copy()
  functions.sort_by_key(fn(function) { function.name })
  functions
}
