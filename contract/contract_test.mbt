///|
let copy_function : String =
  #|{"name":"demo_copy","implementation":"demo_copy_impl","returns":"status","params":[
  #|  {"name":"input","type":"bytes","direction":"in","ownership":"borrowed"},
  #|  {"name":"output","type":"bytes","direction":"out","ownership":"owned","release":"demo_release"}
  #|]}

///|
let release_function : String =
  #|{"name":"demo_release","implementation":"demo_release_impl","returns":"void","params":[
  #|  {"name":"buffer","type":"bytes","direction":"in","ownership":"consumed"}
  #|]}

///|
let version_function : String =
  #|{"name":"demo_version","implementation":"demo_version_impl","returns":"i32","params":[]}

///|
fn manifest_text(
  functions : String,
  statuses~ : String = "\"ok\":0,\"invalid_argument\":1,\"failed\":2",
) -> String {
  let text =
    $|{"schema":1,"library":"demo","threading":"serialized","statuses":{\{statuses}},"functions":[\{functions}]}
  text
}

///|
test "baseline is stable and excludes private symbols" {
  let previous = @contract.parse_manifest(
    manifest_text("\{release_function},\{copy_function}"),
  )
  let snapshot = previous.baseline()
  let baseline = @contract.parse_baseline(snapshot)
  let reordered = @contract.parse_manifest(
    manifest_text(
      "\{copy_function},\{release_function}",
      statuses="\"failed\":2,\"invalid_argument\":1,\"ok\":0",
    ),
  )
  assert_eq(baseline.baseline(), snapshot)
  assert_eq(reordered.baseline(), snapshot)
  assert_false(snapshot.contains("implementation"))
  assert_eq(baseline.functions[0].name, "demo_copy")

  let revised = copy_function
    .replace(old="demo_copy_impl", new="demo_copy_v2_impl")
    .replace(old="\"input\"", new="\"source\"")
  let current = @contract.parse_manifest(
    manifest_text(
      "\{version_function},\{release_function},\{revised}",
      statuses="\"ok\":0,\"invalid_argument\":1,\"failed\":2,\"busy\":3",
    ),
  )
  assert_true(@contract.compare(baseline, current).is_empty())
}

///|
test "compatibility checks locate export, signature, release and status changes" {
  let previous = @contract.parse_manifest(
    manifest_text("\{version_function},\{copy_function},\{release_function}"),
  )
  let changed_copy = copy_function
    .replace_all(old="bytes", new="utf8")
    .replace_all(old="demo_release", new="demo_release_utf8")
  let changed_release = release_function
    .replace(old="bytes", new="utf8")
    .replace_all(old="demo_release", new="demo_release_utf8")
  let current = @contract.parse_manifest(
    manifest_text(
      "\{changed_copy},\{release_function},\{changed_release}",
      statuses="\"ok\":0,\"invalid_argument\":1,\"failed\":3",
    ),
  )
  assert_eq(@contract.compare(previous, current), [
    "status failed changed value from 2 to 3", "demo_copy parameter 1 (input) type changed from bytes to utf8",
    "demo_copy parameter 2 (output) type changed from bytes to utf8", "demo_copy parameter 2 (output) release changed from demo_release to demo_release_utf8",
    "removed export demo_version",
  ])
}

///|
test "manifest rejects invalid generated names and release contracts" {
  let collision = copy_function.replace(old="\"output\"", new="\"input_len\"")
  assert_eq(
    manifest_error(manifest_text("\{collision},\{release_function}")),
    "demo_copy has duplicate parameter or generated length name input_len",
  )
  let keyword = copy_function.replace(old="\"input\"", new="\"return\"")
  assert_eq(
    manifest_error(manifest_text("\{keyword},\{release_function}")),
    "demo_copy.return uses a reserved name",
  )
  let bad_release = release_function.replace(old="bytes", new="utf8")
  assert_eq(
    manifest_error(manifest_text("\{copy_function},\{bad_release}")),
    "demo_copy.output.release requires a void function consuming one bytes input",
  )
  let bad_symbol = copy_function.replace(
    old="demo_copy_impl",
    new="demo_release",
  )
  assert_eq(
    manifest_error(manifest_text("\{bad_symbol},\{release_function}")),
    "symbol demo_release is used more than once",
  )
  assert_eq(
    manifest_error(manifest_text("").replace(old="demo", new="lpt9")),
    "library lpt9 is a reserved Windows filename",
  )
  let keyword_symbol = manifest_text(version_function)
    .replace_all(old="demo", new="static")
    .replace(old="static_version", new="static_cast")
  assert_eq(
    manifest_error(keyword_symbol),
    "function name static_cast uses a reserved C or C++ name",
  )
}

///|
test "manifest rejects duplicate JSON fields and non-integer status values" {
  let duplicate = manifest_text(
    "",
    statuses="\"ok\":0,\"ok\":0,\"invalid_argument\":1",
  )
  assert_true(manifest_error(duplicate).contains("Duplicate key"))
  let rounded = manifest_text(
    "",
    statuses="\"ok\":0,\"invalid_argument\":1,\"failed\":2.0000000000000000001",
  )
  assert_eq(manifest_error(rounded), "statuses.failed must be a 32-bit integer")
  let unknown = manifest_text("").replace(
    old="\"schema\":1",
    new="\"schema\":1,\"unknown\":null",
  )
  assert_eq(manifest_error(unknown), "manifest.unknown is unknown")
}

///|
fn manifest_error(text : String) -> String raise Failure {
  try @contract.parse_manifest(text) catch {
    error => "\{error}"
  } noraise {
    _ => fail("expected invalid manifest")
  }
}
