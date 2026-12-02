///|
fn scalar_function(index : Int32, variant : Byte) -> @contract.Function {
  let kinds = ["i32", "u32", "i64", "u64", "f32", "f64"]
  let kind = kinds[variant.to_int() % kinds.length()]
  {
    name: "demo_call_\{index}",
    implementation: "demo_private_\{index}",
    returns: "status",
    params: [
      { name: "source", kind, direction: "in", ownership: None, release: None, },
      {
        name: "destination",
        kind,
        direction: "out",
        ownership: None,
        release: None,
      },
    ],
  }
}

///|
fn artifacts(manifest : @contract.Manifest) -> Array[String] {
  [
    @emit.header(manifest),
    @emit.wrapper(manifest),
    @emit.pinvoke(manifest),
    @emit.elf_exports(manifest),
    @emit.windows_exports(manifest),
  ]
}

///|
test "function declaration order does not affect generated artifacts" {
  @qc.check(
    (variants : Array[Byte]) => {
      let functions = [scalar_function(0, 0), scalar_function(1, 5)]
      for index, variant in variants {
        functions.push(scalar_function(index + 2, variant))
      }
      let original : @contract.Manifest = {
        library: "demo",
        threading: "serialized",
        statuses: { "ok": 0, "invalid_argument": 1 },
        functions,
      }
      let reversed : @contract.Manifest = {
        ..original,
        functions: functions.rev(),
      }
      let before = functions.map(f => f.name)
      let equivalent = artifacts(original) == artifacts(reversed)
      equivalent && functions.map(f => f.name) == before
    },
    seed=3186172UL,
    count=128U,
    max_size=32U,
    max_shrinks=64U,
  )
}
