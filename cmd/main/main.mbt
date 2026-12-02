///|
fn generate(input : String, output : String) -> Unit raise {
  let manifest = @contract.parse_manifest(@fs.read_file_to_string(input)[:])
  let files = [
    ("sdk.h", @emit.header(manifest)),
    ("sdk.c", @emit.wrapper(manifest)),
    ("Native.cs", @emit.pinvoke(manifest)),
    ("sdk.map", @emit.elf_exports(manifest)),
    ("sdk.def", @emit.windows_exports(manifest)),
    ("abi.json", manifest.baseline()),
  ]
  for file in files {
    let (name, content) = file
    @fs.write_string_to_file(output + "/" + name, content)
  }
}

///|
fn check(baseline : String, candidate : String) -> Bool raise {
  let old = @contract.parse_baseline(@fs.read_file_to_string(baseline)[:])
  let next = @contract.parse_manifest(@fs.read_file_to_string(candidate)[:])
  let differences = @contract.compare(old, next)
  for difference in differences {
    println(difference)
  }
  if differences.is_empty() {
    println("ABI compatible")
  }
  differences.is_empty()
}

///|
fn main {
  try {
    match @env.args()[:] {
      [_, "generate", input, output] =>
        generate(input.to_string(), output.to_string())
      [_, "check", baseline, candidate] =>
        if !check(baseline.to_string(), candidate.to_string()) {
          @env.exit(1)
        }
      _ => {
        println("Usage: native-sdk generate INTERFACE OUTPUT_DIR")
        println("       native-sdk check BASELINE INTERFACE")
        @env.exit(2)
      }
    }
  } catch {
    error => {
      println("native-sdk: \{error}")
      @env.exit(2)
    }
  }
}
