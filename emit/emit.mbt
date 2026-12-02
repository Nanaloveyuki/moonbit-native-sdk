///|
fn status_name(library : String, status : String) -> String {
  (library + "_" + status).to_upper()
}

///|
fn statuses(manifest : @contract.Manifest) -> Array[(String, Int32)] {
  let entries = manifest.statuses.iter().collect()
  entries.sort_by((a, b) => a.1.compare(b.1))
  entries
}

///|
fn functions_by_name(
  manifest : @contract.Manifest,
) -> Array[@contract.Function] {
  let functions = manifest.functions.copy()
  functions.sort_by_key(function => function.name)
  functions
}

///|
pub fn header(manifest : @contract.Manifest) -> String {
  let out = StringBuilder()
  let lib = manifest.library
  let include_guard = "MOONBIT_SDK_HEADER_" + lib.to_upper() + "_INCLUDED"
  out.write_string(
    "#ifndef \{include_guard}\n#define \{include_guard}\n\n#include <stdint.h>\n\n" +
    "#ifdef __cplusplus\nextern \"C\" {\n#endif\n\n",
  )
  if manifest.functions.any(f => f.params.any(p => p.kind == "handle")) {
    out.write_string("typedef struct \{lib}_handle_state *\{lib}_handle;\n\n")
  }
  for entry in statuses(manifest) {
    let (name, code) = entry
    out.write_string("#define \{status_name(lib, name)} \{code}\n")
  }
  out.write_string("\n/* Calls are serialized within this library. */\n")
  for f in functions_by_name(manifest) {
    for p in f.params {
      match (p.ownership, p.release) {
        (Some("owned"), Some(release)) =>
          out.write_string("/* Release owned \{p.name} with \{release}. */\n")
        (Some("borrowed"), _) =>
          out.write_string(
            "/* \{p.name} is borrowed for the duration of the call. */\n",
          )
        (Some("consumed"), _) =>
          out.write_string(
            "/* Consumes \{p.name}. A null pointer is accepted. */\n",
          )
        _ => ()
      }
    }
    let args = c_args(lib, f, internal=false)
    out.write_string("\{c_scalar(f.returns)} \{f.name}(\{args});\n")
  }
  out.write_string("\n#ifdef __cplusplus\n}\n#endif\n\n#endif\n")
  out.to_string()
}

///|
fn write_wrapper(
  out : StringBuilder,
  library : String,
  f : @contract.Function,
) -> Unit {
  let args = c_args(library, f, internal=false)
  out.write_string("\n\{c_scalar(f.returns)} \{f.name}(\{args}) {\n")
  let checks = []
  let call_args = []
  for p in f.params {
    let arg = argument_name(p)
    let span = is_span(p.kind)
    let is_out = p.direction == "out"
    if is_out {
      if span || p.kind == "handle" {
        out.write_string("  if (\{arg} != NULL) *\{arg} = NULL;\n")
      } else {
        out.write_string("  if (\{arg} != NULL) *\{arg} = 0;\n")
      }
      checks.push("\{arg} == NULL")
      if span {
        out.write_string("  if (\{arg}_len != NULL) *\{arg}_len = 0;\n")
        checks.push("\{arg}_len == NULL")
      }
    } else if p.ownership == Some("consumed") {
      out.write_string("  if (\{arg} == NULL) return;\n")
    } else if span {
      checks.push("(\{arg} == NULL && \{arg}_len != 0)")
    } else if p.kind == "handle" {
      checks.push("\{arg} == NULL")
    }
    call_args.push(
      if !is_out && span && p.ownership == Some("borrowed") {
        "(void *)" + arg
      } else {
        arg
      },
    )
    if span {
      call_args.push(arg + "_len")
    }
  }
  if !checks.is_empty() {
    let invalid = status_name(library, "invalid_argument")
    out.write_string("  if (\{checks.join(" || ")}) return \{invalid};\n")
  }
  out.write_string("  mbsdk__enter();\n")
  let call = "\{f.implementation}(\{call_args.join(", ")})"
  if f.returns == "void" {
    out.write_string("  (void)\{call};\n  mbsdk__leave();\n")
  } else {
    out.write_string(
      "  \{c_scalar(f.returns)} _mbsdk_result = \{call};\n" +
      "  mbsdk__leave();\n  return _mbsdk_result;\n",
    )
  }
  out.write_string("}\n")
}

///|
pub fn wrapper(manifest : @contract.Manifest) -> String {
  if manifest.functions.is_empty() {
    return "#include \"sdk.h\"\n"
  }
  let out = StringBuilder()
  let prelude =
    #|#include "sdk.h"
    #|#include <stddef.h>
    #|
    #|#ifdef _WIN32
    #|#include <windows.h>
    #|static SRWLOCK mbsdk__lock = SRWLOCK_INIT;
    #|static void mbsdk__acquire(void) { AcquireSRWLockExclusive(&mbsdk__lock); }
    #|static void mbsdk__leave(void) { ReleaseSRWLockExclusive(&mbsdk__lock); }
    #|#else
    #|#include <pthread.h>
    #|static pthread_mutex_t mbsdk__lock = PTHREAD_MUTEX_INITIALIZER;
    #|static void mbsdk__acquire(void) { pthread_mutex_lock(&mbsdk__lock); }
    #|static void mbsdk__leave(void) { pthread_mutex_unlock(&mbsdk__lock); }
    #|#endif
    #|
    #|extern void moonbit_init(void);
    #|static void mbsdk__enter(void) {
    #|  static int initialized;
    #|  mbsdk__acquire();
    #|  if (!initialized) {
    #|    moonbit_init();
    #|    initialized = 1;
    #|  }
    #|}
    #|
  out.write_string(prelude + "\n\n")
  let library = manifest.library
  let functions = functions_by_name(manifest)
  for f in functions {
    let result = if f.returns == "void" {
      "int32_t"
    } else {
      c_scalar(f.returns)
    }
    let args = c_args(library, f, internal=true)
    out.write_string("extern \{result} \{f.implementation}(\{args});\n")
  }
  for f in functions {
    write_wrapper(out, library, f)
  }
  out.to_string()
}

///|
pub fn pinvoke(manifest : @contract.Manifest) -> String {
  let out = StringBuilder()
  let lib = manifest.library
  out.write_string(
    "using System.Runtime.InteropServices;\n\nnamespace @\{lib};\n\n" +
    "internal static unsafe class Native\n{\n",
  )
  for entry in statuses(manifest) {
    let (name, code) = entry
    out.write_string(
      "    internal const int \{status_name(lib, name)} = \{code};\n",
    )
  }
  for f in functions_by_name(manifest) {
    out.write_string(
      "\n    [DllImport(\"\{lib}\", ExactSpelling = true, CallingConvention = CallingConvention.Cdecl)]\n" +
      "    internal static extern \{cs_scalar(f.returns)} \{f.name}(\{cs_args(f)});\n",
    )
  }
  out.write_string("}\n")
  out.to_string()
}

///|
pub fn elf_exports(manifest : @contract.Manifest) -> String {
  if manifest.functions.is_empty() {
    return "{ local: *; };\n"
  }
  let functions = functions_by_name(manifest)
    .map(f => "    \{f.name};")
    .join("\n")
  "{\n  global:\n\{functions}\n  local: *;\n};\n"
}

///|
pub fn windows_exports(manifest : @contract.Manifest) -> String {
  let functions = functions_by_name(manifest)
    .map(f => "    \{f.name}")
    .join("\n")
  "EXPORTS\n\{functions}\n"
}
