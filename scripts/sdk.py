"""Build native SDK artifacts and exercise them from independent hosts."""

import argparse
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parent.parent
WINDOWS = sys.platform == "win32"
RID = "win-x64" if WINDOWS else "linux-x64"
SDK_FILES = ("sdk.h", "Native.cs", "abi.json")
DUMPBIN_EXPORT_ROW = re.compile(
    r"\s*\d+\s+(?:[0-9A-Fa-f]+\s+)?(?:"
    r"(?P<forwarded>\S+)\s+\([^)]+\)|"
    r"[0-9A-Fa-f]{8}\s+(?P<direct>\S+)(?:\s+.*)?"
    r")\s*"
)


def tool(name, variable=None):
    request = os.environ.get(variable, name) if variable else name
    path = shutil.which(request)
    if path is None:
        raise ValueError(f"{request} is required; add it to PATH")
    return path


def run(*args, cwd=None, env=None, capture=False, check=True, encoding=None, errors=None):
    command = [str(arg) for arg in args]
    return subprocess.run(
        command, cwd=cwd, env=env, check=check, text=True, encoding=encoding, errors=errors,
        stdout=subprocess.PIPE if capture else None,
    )


def moon_artifact(moon, module, target, package=None, env=None):
    command = [
        moon, "build", "--target", "native", "--release", "--output-json",
        "--target-dir", target,
    ]
    if package:
        command.append(package)
    # Moon's JSON is UTF-8. Native compiler diagnostics can use a Windows code page.
    result = run(
        *command, cwd=module, env=env, capture=True, check=False, encoding="utf-8", errors="replace",
    )
    artifacts = []
    for line in result.stdout.splitlines():
        if line.startswith("{"):
            message = json.loads(line)
            if message.get("$message_type") == "artifact":
                # Moon reports UTF-8 paths even when Python uses another filesystem encoding.
                artifacts.append(Path(os.fsdecode(message["path"].encode("utf-8"))))
                continue
        print(line, file=sys.stderr)
    result.check_returncode()
    if len(artifacts) != 1:
        raise ValueError(f"{module}: expected one build artifact, found {len(artifacts)}; select a package")
    return artifacts[0]


def native_name(library):
    return f"{library}.dll" if WINDOWS else f"lib{library}.so"


def link_sdk(archive, generated, ready, library, cc):
    binary = ready / native_name(library)
    if WINDOWS:
        run(
            tool("powershell"), "-NoProfile", "-NonInteractive", "-ExecutionPolicy",
            "Bypass", "-File", ROOT / "scripts/link.ps1", "-Library", library,
            "-Archive", archive, "-Generated", generated, "-Output", ready,
        )
    else:
        run(
            cc, "-std=c11", "-Wall", "-Wextra", "-Werror", "-O2", "-shared", "-fPIC", "-pthread", "-Wl,-z,defs",
            "-Xlinker", f"--version-script={generated / 'sdk.map'}", f"-Wl,-soname,{binary.name}",
            generated / "sdk.c", archive, "-lm", "-ldl", "-o", binary,
        )
    return binary


def verify_exports(binary, expected):
    if WINDOWS:
        output = run(tool("dumpbin"), "/nologo", "/exports", binary, capture=True).stdout
        found, forwarded = set(), set()
        for line in output.splitlines():
            match = DUMPBIN_EXPORT_ROW.fullmatch(line)
            if match is None:
                continue
            if name := match["forwarded"]:
                forwarded.add(name)
            else:
                found.add(match["direct"])
        if forwarded:
            raise ValueError(f"{binary.name}: unexpected forwarded exports {sorted(forwarded)}")
    else:
        output = run(tool("nm"), "-D", "--defined-only", "-j", binary, capture=True).stdout
        found = set(output.splitlines())
    if expected != found:
        raise ValueError(
            f"{binary.name}: missing exports {sorted(expected - found)}, extra exports {sorted(found - expected)}"
        )


def build_archive(moon, module, target, package, cc):
    env = os.environ.copy()
    suffix = ".lib" if WINDOWS else ".a"
    if not WINDOWS:
        # An explicit compiler rebuilds the MoonBit runtime instead of using its non-PIC object.
        env["MOON_CC"] = cc
        env["MOON_CC_WRAPPER"] = str(ROOT / "scripts/pic-cc.sh")
        env["MOONBIT_NEW_NATIVE"] = "0"
    archive = moon_artifact(moon, module, target, package, env)
    if archive.suffix != suffix:
        raise ValueError(f"{archive}: select a MoonBit foreign_library package")
    return archive


def check_output_directory(output, artifacts, library):
    if output == output.parent or output.name == ".." or output.is_symlink():
        raise ValueError(f"{output}: choose a dedicated SDK output directory")
    if not output.exists():
        return
    if not output.is_dir():
        raise ValueError(f"{output}: SDK output must be a directory")
    entries = {item.name: item for item in output.iterdir()}
    if not entries:
        return
    identity = entries.get("abi.json")
    if not identity or any(item.is_symlink() or not item.is_file() for item in entries.values()):
        raise ValueError(f"{output}: existing output is not a dedicated SDK directory")
    try:
        previous = json.loads(identity.read_text(encoding="utf-8"))
    except (OSError, ValueError) as error:
        raise ValueError(f"{output}: cannot read existing SDK identity") from error
    if not isinstance(previous, dict) or previous.get("library") != library:
        raise ValueError(f"{output}: existing SDK belongs to another library; choose a separate output directory")
    unexpected = entries.keys() - set(artifacts)
    if unexpected:
        raise ValueError(f"{output}: contains files outside this SDK: {', '.join(sorted(unexpected))}")


def install_sdk_files(source, output, artifacts, library):
    if output == output.parent or output.name == "..":
        raise ValueError(f"{output}: choose a dedicated SDK output directory")
    output.parent.mkdir(parents=True, exist_ok=True)
    transaction = output.with_name(f".{output.name}.sdk-publish")
    try:
        transaction.mkdir()
    except FileExistsError as error:
        raise ValueError(f"{output}: publication in progress or interrupted at {transaction}") from error
    preserve_backup = False
    try:
        check_output_directory(output, artifacts, library)
        candidate = transaction / "candidate"
        candidate.mkdir()
        for name in artifacts:
            shutil.copy2(source / name, candidate / name)

        previous = transaction / "previous"
        try:
            if output.exists():
                output.rename(previous)
            candidate.rename(output)
        finally:
            if previous.exists() and candidate.exists():
                preserve_backup = True
                try:
                    if output.exists() or output.is_symlink():
                        raise OSError("output was recreated during publication")
                    previous.rename(output)
                except OSError as error:
                    raise OSError(f"{output}: could not restore previous SDK; backup retained at {previous}") from error
                preserve_backup = False
    finally:
        if not preserve_backup:
            shutil.rmtree(transaction)


def prepare_sdk(generator, manifest, generated, baseline=None):
    if baseline:
        run(generator, "check", baseline, manifest)
    generated.mkdir()
    run(generator, "generate", manifest, generated)
    abi = json.loads((generated / "abi.json").read_text(encoding="utf-8"))
    if not abi["functions"]:
        raise ValueError("an SDK must export at least one function")
    return abi


def publish(generated, abi, archive, output, cc):
    library = abi["library"]
    exports = {function["name"] for function in abi["functions"]}
    binary = link_sdk(archive, generated, generated, library, cc)
    verify_exports(binary, exports)
    artifacts = (*SDK_FILES, binary.name)
    if WINDOWS:
        artifacts += (f"{library}.lib",)
    install_sdk_files(generated, output, artifacts, library)
    print(f"{library} ({RID}) -> {output}", flush=True)
    return library


def compile_hosts(example_dir, sdk, library, work, cc, dotnet):
    work.mkdir()
    host = work / ("host.exe" if WINDOWS else "host")
    if WINDOWS:
        run(
            cc, "/nologo", "/W4", "/WX", "/std:c11", "/utf-8", f"/I{sdk}", f"/Fe{host}", f"/Fo{work / 'host.obj'}",
            example_dir / "host.c", sdk / f"{library}.lib", cwd=work,
        )
    else:
        run(
            cc, "-std=c11", "-Wall", "-Wextra", "-Werror", "-I", sdk, example_dir / "host.c",
            "-L", sdk, f"-l{library}", "-Wl,-rpath,$ORIGIN", "-o", host, cwd=work,
        )
    shutil.copy2(example_dir / "Program.cs", work / "Program.cs")
    shutil.copy2(sdk / "Native.cs", work / "Native.cs")
    project = work / "Host.csproj"
    project.write_text(
        '<Project Sdk="Microsoft.NET.Sdk">\n'
        "  <PropertyGroup>\n"
        "    <OutputType>Exe</OutputType>\n"
        "    <TargetFramework>net8.0</TargetFramework>\n"
        "    <RollForward>Major</RollForward>\n"
        "    <AllowUnsafeBlocks>true</AllowUnsafeBlocks>\n"
        "    <UseAppHost>false</UseAppHost>\n"
        "  </PropertyGroup>\n"
        "</Project>\n",
        encoding="utf-8",
    )
    managed = work / "managed"
    run(dotnet, "build", project, "--nologo", "--output", managed, cwd=work)
    return host, managed / "Host.dll"


def exercise_hosts(host, managed, sdk, library, dotnet):
    binary = sdk / native_name(library)
    for executable in (host, managed):
        shutil.copy2(binary, executable.parent / binary.name)
    run(host, cwd=host.parent)
    run(dotnet, managed, cwd=managed.parent)


def verify_upgrade(generator, source, archive, old, output, cc, hosts, dotnet):
    host, managed = hosts
    interface = json.loads(source.read_text(encoding="utf-8"))
    manifest = host.parent / "candidate.json"
    baseline = old / "abi.json"
    interface["functions"].append({
        "name": "mbsdk_bytes_version",
        "implementation": "mbsdk_bytes_version_impl",
        "returns": "u32",
        "params": [],
    })
    manifest.write_text(json.dumps(interface), encoding="utf-8")
    generated = host.parent / "generated-upgrade"
    abi = prepare_sdk(generator, manifest, generated, baseline)
    library = publish(generated, abi, archive, output, cc)
    exercise_hosts(host, managed, output, library, dotnet)
    print("Previous C and .NET binaries loaded the compatible SDK without rebuilding", flush=True)

    removed = {"mbsdk_bytes_version", "mbsdk_bytes_free"}
    interface["functions"] = [
        function for function in interface["functions"] if function["name"] not in removed
    ]
    transform = next(function for function in interface["functions"] if function["name"] == "mbsdk_bytes_transform")
    result_param = next(param for param in transform["params"] if param["name"] == "output")
    result_param.clear()
    result_param.update(name="output", type="i32", direction="out")
    manifest.write_text(json.dumps(interface), encoding="utf-8")
    check = run(generator, "check", baseline, manifest, capture=True, check=False)
    print(check.stdout, end="", flush=True)
    if (check.returncode != 1 or "removed export mbsdk_bytes_free" not in check.stdout
            or "mbsdk_bytes_transform parameter 2 (output) type changed from bytes to i32" not in check.stdout):
        raise ValueError("ABI checker did not identify the deleted export and changed signature")


def parse_args():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    build = commands.add_parser("build", help="compile and publish one SDK directory")
    build.add_argument("--module", type=Path, required=True)
    build.add_argument("--interface", type=Path, required=True)
    build.add_argument("--package", help="relative MoonBit package path, if the module has multiple artifacts")
    build.add_argument("--baseline", type=Path, help="previous abi.json to validate before publishing")
    build.add_argument("--output", type=Path, required=True)
    verify = commands.add_parser("verify", help="build and verify the repository examples and ABI upgrade")
    verify.add_argument("--example", choices=("bytes", "image", "parsec"), action="append")
    verify.add_argument("--output", type=Path, default=ROOT / "_build" / "sdk" / RID)
    return parser.parse_args()


def main():
    options = parse_args()
    if ((not WINDOWS and not sys.platform.startswith("linux"))
            or platform.machine().lower() not in ("amd64", "x86_64")):
        raise ValueError("the SDK builder supports Linux x64 and Windows x64")
    moon = tool("moon", "MOON")
    cc = tool("cl" if WINDOWS else "cc", None if WINDOWS else "MOON_CC")
    requested_output = options.output.absolute()
    output = requested_output.parent.resolve() / requested_output.name
    with tempfile.TemporaryDirectory(prefix="moonbit-sdk-build-") as temp:
        work = Path(temp).resolve()
        generator = moon_artifact(moon, ROOT, ROOT / "_build" / "sdk-tools" / RID, "cmd/main")
        if options.command == "build":
            manifest = options.interface.resolve()
            generated = work / "generated"
            baseline = options.baseline.resolve() if options.baseline else None
            abi = prepare_sdk(generator, manifest, generated, baseline)
            archive = build_archive(moon, options.module.resolve(), work / "archive", options.package, cc)
            publish(generated, abi, archive, output, cc)
            return

        dotnet = tool("dotnet", "DOTNET")
        for example in options.example or ("bytes", "image", "parsec"):
            source = ROOT / "examples" / example
            manifest = source / "interface.json"
            generated = work / f"{example}-generated"
            abi = prepare_sdk(generator, manifest, generated)
            archive = build_archive(moon, source, work / f"{example}-archive", None, cc)
            sdk = output / example
            library = publish(generated, abi, archive, sdk, cc)
            hosts = compile_hosts(source, sdk, library, work / f"{example}-hosts", cc, dotnet)
            exercise_hosts(*hosts, sdk, library, dotnet)
            print(f"{example}: independent C and .NET hosts passed", flush=True)
            if example == "bytes":
                verify_upgrade(
                    generator, manifest, archive, sdk, output / "bytes-v2",
                    cc, hosts, dotnet,
                )


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"native-sdk: {error}", file=sys.stderr)
        sys.exit(1)
