///|
test "generated baselines preserve public contracts under reordering" {
  @quickcheck.check(
    fn(sample : (UInt32, Array[(UInt32, UInt32)])) raise {
      let (salt, records) = sample
      let library = "model\{salt}"
      let original = @contract.parse_manifest(baseline_source(library, records))
      let renamed = @contract.parse_manifest(
        baseline_source(library, records, reordered=true),
      )
      let output = original.baseline()
      let restored = @contract.parse_baseline(output[:])
      let exports = restored.functions
      if output != renamed.baseline() ||
        output != restored.baseline() ||
        restored.library != library ||
        restored.threading != "serialized" ||
        restored.statuses.length() != records.length() + 3 ||
        restored.statuses.get("extreme") != Some(2147483647) ||
        exports.length() != 2 * records.length() {
        return false
      }
      for index, record in records {
        let kind = generated_pointer_type(record.0)
        let release = "\{library}_release\{index}"
        let status_code = generated_status_code(index, record.1)
        if restored.statuses.get("fault\{index}") != Some(status_code) ||
          !exports.any(f => {
            generated_copy_matches(f, library, index, kind, release)
          }) ||
          !exports.any(f => generated_release_matches(f, release, kind)) {
          return false
        }
      }
      true
    },
    seed=6112601,
    count=160,
    max_size=13,
    max_shrinks=100,
    counterexample_context=sample => {
      baseline_source("model\{sample.0}", sample.1)
    },
    observe=sample => {
      [
        @quickcheck.classify(sample.1.is_empty(), "no exports"),
        @quickcheck.classify(sample.1.length() > 4, "more than eight exports"),
        @quickcheck.classify(sample.1.any(entry => entry.0 % 3U == 0U), "bytes"),
        @quickcheck.classify(sample.1.any(entry => entry.0 % 3U == 1U), "UTF-8"),
        @quickcheck.classify(
          sample.1.any(entry => entry.0 % 3U == 2U),
          "handles",
        ),
      ]
    },
  )
}

///|
fn baseline_source(
  library : String,
  records : Array[(UInt32, UInt32)],
  reordered~ : Bool = false,
) -> String {
  let statuses = [
    "\"ok\":0", "\"invalid_argument\":1", "\"extreme\":2147483647",
  ]
  let exports = []
  let implementation = if reordered { "later" } else { "first" }
  for index, record in records {
    let kind = generated_pointer_type(record.0)
    let copy = "\{library}_copy\{index}"
    let release = "\{library}_release\{index}"
    let code = generated_status_code(index, record.1)
    statuses.push("\"fault\{index}\":\{code}")
    exports.push(
      (
        $|{"name":"\{copy}","implementation":"\{copy}_\{implementation}","returns":"status","params":[
        $|{"name":"input","type":"\{kind}","direction":"in","ownership":"borrowed"},
        $|{"name":"output","type":"\{kind}","direction":"out","ownership":"owned","release":"\{release}"}
        $|]}
      ),
    )
    exports.push(
      (
        $|{"params":[{"name":"value","type":"\{kind}","direction":"in","ownership":"consumed"}],
        $|"returns":"void","name":"\{release}","implementation":"\{release}_\{implementation}"}
      ),
    )
  }
  let fields = if reordered {
    statuses.rev().join(",")
  } else {
    statuses.join(",")
  }
  let functions = if reordered {
    exports.rev().join(",")
  } else {
    exports.join(",")
  }
  (
    $|{"schema":1,"library":"\{library}","threading":"serialized","statuses":{\{fields}},"functions":[\{functions}]}
  )
}

///|
fn generated_pointer_type(choice : UInt32) -> String {
  match choice % 3U {
    0U => "bytes"
    1U => "utf8"
    _ => "handle"
  }
}

///|
fn generated_status_code(index : Int32, offset : UInt32) -> Int32 {
  2 + index * 1024 + (offset % 1024U).reinterpret_as_int()
}

///|
fn generated_copy_matches(
  function : @contract.Function,
  library : String,
  index : Int32,
  kind : String,
  release : String,
) -> Bool {
  function.name == "\{library}_copy\{index}" &&
  function.implementation == "" &&
  function.returns == "status" &&
  function.params
  is [
    {
      name: "input",
      kind: input_type,
      direction: "in",
      ownership: Some("borrowed"),
      release: None,
    },
    {
      name: "output",
      kind: output_type,
      direction: "out",
      ownership: Some("owned"),
      release: Some(target),
    },
  ] &&
  input_type == kind &&
  output_type == kind &&
  target == release
}

///|
fn generated_release_matches(
  function : @contract.Function,
  release : String,
  kind : String,
) -> Bool {
  function.name == release &&
  function.implementation == "" &&
  function.returns == "void" &&
  function.params
  is [
    {
      name: "value",
      kind: value_type,
      direction: "in",
      ownership: Some("consumed"),
      release: None,
    },
  ] &&
  value_type == kind
}
