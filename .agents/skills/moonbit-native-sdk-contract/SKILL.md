---
name: moonbit-native-sdk-contract
description: Change or review the MoonBit Native SDK interface schema, ABI compatibility rules, and generated C or .NET signatures. Use when editing an interface manifest, changing an exported function, or investigating a baseline difference.
---

# Change a Native SDK contract

Read the repository README interface format and the affected example's `interface.json`. Start from `contract/parse.mbt` and `contract/validate.mbt` for input rules, `contract/compatibility.mbt` for baseline comparisons, and `emit/` for C and .NET lowering.

Preserve existing callers when the requested release is compatible. Compare against the prior release's `abi.json` before accepting edits. Keep the previous baseline available until the check and old-host run both pass.

- Compare parameter order, ABI types, direction, ownership, release functions, and status values. Private implementation names and parameter names can change under the binary compatibility policy.
- Expand a span into a pointer and a fixed-width 64-bit byte length. Out spans use writable pointer and length slots. Check both C and P/Invoke declarations when the lowering changes.
- Use `#external` for raw adapter pointers. The native compiler lowers a MoonBit export returning `Unit` to `int32_t`. The generated public wrapper discards that value for a C `void` function.
- A non-null owned value requires its named release export in the same loaded SDK. A nonzero status can carry ownership when the provider documents it, as the parser example does for syntax errors.

Run `moon test --target native contract` for schema or compatibility changes. Property tests should construct valid interfaces before applying one named mutation, use a small independent expectation, and report their seed and minimized case. For generated ABI changes, run the affected native host examples and the release compatibility checks described in the repository README.
