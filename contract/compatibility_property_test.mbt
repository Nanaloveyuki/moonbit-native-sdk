///|
test "generated extensions are compatible only in the forward direction" {
  @quickcheck.check(
    fn(sample : (UInt32, Array[(UInt32, UInt32)])) raise {
      let (salt, entries) = sample
      let library = "model\{salt}"
      let previous = @contract.parse_manifest(baseline_source(library, entries))
      let snapshot = previous.baseline()
      let baseline = @contract.parse_baseline(snapshot[:])
      let extra_export = abi_function(library, "version", "u32", [])
      let functions = previous.functions
        .rev()
        .map(fn(f) {
          {
            ..f,
            implementation: f.implementation + "_v2",
            params: f.params.map(p => { ..p, name: p.name + "_renamed", }),
          }
        })
      functions.push(extra_export)
      let statuses = previous.statuses.copy()
      statuses["added"] = 2147483646
      let candidate : @contract.Manifest = { ..previous, functions, statuses, }
      @contract.compare(baseline, candidate).is_empty() &&
      @contract.compare(candidate, baseline) ==
      [
        "removed status added (2147483646)",
        "removed export \{extra_export.name}",
      ]
    },
    seed=6112602,
    count=128,
    max_size=10,
    max_shrinks=80,
    counterexample_context=sample => {
      baseline_source("model\{sample.0}", sample.1)
    },
  )
}

///|
test "generated breaking edits identify the affected ABI fields" {
  @quickcheck.check(
    fn(sample : (UInt32, UInt32, UInt32)) raise {
      let (salt, scalar_choice, pointer_choice) = sample
      let library = "model\{salt}"
      let numeric_kinds = ["i32", "u32", "i64", "u64", "f32", "f64"]
      let choice = (scalar_choice % 6U).reinterpret_as_int()
      let scalar = numeric_kinds[choice]
      let other_scalar = numeric_kinds[(choice + 1) % 6]
      let pointer = generated_pointer_type(pointer_choice)
      let previous_release = abi_release(library, "release_first", pointer)
      let next_release = abi_release(library, "release_next", pointer)
      let old_code = 4 + (salt % 32764U).reinterpret_as_int()
      let measurement = abi_function(library, "measurement", scalar, [])
      let legacy = abi_function(library, "legacy", scalar, [])
      let inspect = abi_function(library, "inspect", "status", [
        abi_number("value", scalar, "in"),
        abi_number("matched", scalar, "out"),
        abi_output("buffer", pointer, previous_release.name),
        abi_output("receipt", pointer, previous_release.name),
      ])
      let before : @contract.Manifest = {
        library,
        threading: "serialized",
        statuses: {
          "ok": 0,
          "invalid_argument": 1,
          "lost": 2,
          "retry": old_code,
        },
        functions: [
          inspect, legacy, measurement, previous_release, next_release,
        ],
      }
      let revised_inspect : @contract.Function = {
        ..inspect,
        params: [
          abi_number("value", other_scalar, "out"),
          inspect.params[1],
          abi_output("buffer", pointer, next_release.name),
          abi_number("receipt", "i32", "out"),
          abi_number("flags", "u32", "in"),
        ],
      }
      let after : @contract.Manifest = {
        ..before,
        statuses: { "ok": 0, "invalid_argument": 1, "retry": old_code + 1 },
        functions: [
          revised_inspect,
          { ..measurement, returns: other_scalar, },
          next_release,
          previous_release,
        ],
      }
      let original = @contract.parse_baseline(before.baseline()[:])
      let revised = @contract.parse_baseline(after.baseline()[:])
      let prefix = inspect.name
      let expected = [
        "removed status lost (2)",
        "status retry changed value from \{old_code} to \{old_code + 1}",
        "removed export \{legacy.name}",
        "\{measurement.name} return type changed from \{scalar} to \{other_scalar}",
        "\{prefix} parameter count changed from 4 to 5",
        "\{prefix} parameter 1 (value) type changed from \{scalar} to \{other_scalar}",
        "\{prefix} parameter 1 (value) direction changed from in to out",
        "\{prefix} parameter 3 (buffer) release changed from \{previous_release.name} to \{next_release.name}",
        "\{prefix} parameter 4 (receipt) type changed from \{pointer} to i32",
        "\{prefix} parameter 4 (receipt) ownership changed from owned to none",
        "\{prefix} parameter 4 (receipt) release changed from \{previous_release.name} to none",
      ]
      let changes = @contract.compare(original, revised)
      changes.length() == expected.length() &&
      expected.all(change => changes.contains(change))
    },
    seed=6112603,
    count=96,
    max_size=8,
    max_shrinks=100,
    observe=sample => [@quickcheck.label(generated_pointer_type(sample.2))],
  )
}

///|
fn abi_function(
  library : String,
  name : String,
  returns : String,
  params : Array[@contract.Parameter],
) -> @contract.Function {
  {
    name: "\{library}_\{name}",
    implementation: "\{library}_\{name}_impl",
    returns,
    params,
  }
}

///|
fn abi_number(
  name : String,
  kind : String,
  direction : String,
) -> @contract.Parameter {
  { name, kind, direction, ownership: None, release: None, }
}

///|
fn abi_output(
  name : String,
  kind : String,
  release : String,
) -> @contract.Parameter {
  {
    name,
    kind,
    direction: "out",
    ownership: Some("owned"),
    release: Some(release),
  }
}

///|
fn abi_release(
  library : String,
  name : String,
  kind : String,
) -> @contract.Function {
  abi_function(library, name, "void", [
    {
      name: "value",
      kind,
      direction: "in",
      ownership: Some("consumed"),
      release: None,
    },
  ])
}
