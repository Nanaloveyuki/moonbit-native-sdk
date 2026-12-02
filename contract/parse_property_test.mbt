///|
test "generated status tokens respect the integer grammar and Int32 boundary" {
  @quickcheck.check(
    (sample : (UInt32, UInt32)) => {
      let (width, offset) = sample
      let value = 2 + (width % 100000U).reinterpret_as_int()
      let delta = (offset % 19U).reinterpret_as_int() - 9
      let around_limit = 2147483647L + delta.to_int64()
      let expected_limit = if delta <= 0 {
        Some(2147483647 + delta)
      } else {
        None
      }
      let candidates = [
        ("\{value}", Some(value)),
        ("\{around_limit}", expected_limit),
        ("-\{value}", None),
        ("\{value}.0000000000000000001", None),
        ("\{value}e+0", None),
        ("\{value}E-0", None),
        ("0\{value}", None),
        ("+\{value}", None),
        ("\"\{value}\"", None),
      ]
      candidates.all(entry => parsed_status_matches(entry.0, entry.1))
    },
    seed=6112604,
    count=128,
    max_size=8,
    max_shrinks=85,
  )
}

///|
test "generated duplicate keys are rejected after decoding JSON escapes" {
  @quickcheck.check(
    fn(suffix : UInt32) raise {
      let ordinary = "\"fault\{suffix}\""
      let escaped = "\"\\u0066ault\{suffix}\""
      let required = "\"ok\":0,\"invalid_argument\":1"
      let single = manifest_text("", statuses="\{required},\{escaped}:42")
      let valid = @contract.parse_manifest(single)
      let duplicated = manifest_text(
        "",
        statuses="\{required},\{ordinary}:42,\{escaped}:43",
      )
      let diagnostic = manifest_error(duplicated)
      valid.statuses.get("fault\{suffix}") == Some(42) &&
      diagnostic.contains("Duplicate key") &&
      diagnostic.contains("fault\{suffix}")
    },
    seed=6112605,
    count=80,
    max_size=8,
    max_shrinks=65,
  )
}

///|
fn parsed_status_matches(token : String, expected : Int32?) -> Bool {
  let source = manifest_text(
    "",
    statuses="\"ok\":0,\"invalid_argument\":1,\"failed\":\{token}",
  )
  try @contract.parse_manifest(source) catch {
    _ => expected is None
  } noraise {
    manifest =>
      expected is Some(_) && manifest.statuses.get("failed") == expected
  }
}
