///|
test "status names cannot shadow C integer macros" {
  let conflicting_names = [
    ("int32", "max", "INT32_MAX"),
    ("int", "least32_max", "INT_LEAST32_MAX"),
    ("int_least32", "max", "INT_LEAST32_MAX"),
    ("uint_fast16", "max", "UINT_FAST16_MAX"),
    ("int64", "c", "INT64_C"),
    ("uintmax", "width", "UINTMAX_WIDTH"),
    ("ptrdiff", "min", "PTRDIFF_MIN"),
    ("sig_atomic", "max", "SIG_ATOMIC_MAX"),
    ("size", "max", "SIZE_MAX"),
  ]
  for entry in conflicting_names {
    let (library, status, macro_name) = entry
    let source = manifest_text(
      "",
      statuses="\"ok\":0,\"invalid_argument\":1,\"\{status}\":2",
    ).replace(old="\"demo\"", new="\"\{library}\"")
    assert_eq(
      manifest_error(source),
      "statuses.\{status} would redefine the C macro \{macro_name}",
    )
  }
}

///|
test "similar status names remain available" {
  let available = [
    ("int32", "maximum"),
    ("uint_fast16", "min"),
    ("int8", "min_value"),
    ("ptrdiff", "c"),
    ("sdk", "max"),
  ]
  for entry in available {
    let (library, status) = entry
    let source = manifest_text(
      "",
      statuses="\"ok\":0,\"invalid_argument\":1,\"\{status}\":2",
    ).replace(old="\"demo\"", new="\"\{library}\"")
    let manifest = @contract.parse_manifest(source)
    assert_eq(manifest.statuses.get(status), Some(2))
  }
}
