"""Run C and .NET hosts from a previous release against newly built SDKs."""

import argparse
import hashlib
import subprocess
import sys
import tempfile
from pathlib import Path
from zipfile import BadZipFile, ZipFile

import sdk


EXAMPLES = ("bytes", "image", "parsec")


def git(*args):
    return subprocess.check_output(["git", *args], cwd=sdk.ROOT)


def prepare_old_sdk(archive, example, directory):
    library = f"mbsdk_{example}"
    names = [*sdk.SDK_FILES, sdk.native_name(library)]
    if sdk.WINDOWS:
        names.append(f"{library}.lib")
    directory.mkdir()
    for name in names:
        entry = f"{example}/{name}"
        try:
            contents = archive.read(entry)
        except KeyError as error:
            raise ValueError(f"{archive.filename}: expected {entry} for {sdk.RID}") from error
        (directory / name).write_bytes(contents)
    return library


def verify_example(archive, ref, example, work, cc, dotnet):
    old = work / "released-sdk"
    library = prepare_old_sdk(archive, example, old)
    sources = work / "released-hosts"
    sources.mkdir()
    for name in ("host.c", "Program.cs"):
        (sources / name).write_bytes(git("show", f"{ref}:examples/{example}/{name}"))
    hosts = sdk.compile_hosts(sources, old, library, work / "hosts", cc, dotnet)
    compiled = [hashlib.sha256(host.read_bytes()).digest() for host in hosts]
    sdk.exercise_hosts(*hosts, old, library, dotnet)

    candidate = work / "candidate-sdk"
    module = sdk.ROOT / "examples" / example
    sdk.run(
        sys.executable, sdk.ROOT / "scripts/sdk.py", "build", "--module", module,
        "--interface", module / "interface.json", "--baseline", old / "abi.json",
        "--output", candidate,
    )
    sdk.exercise_hosts(*hosts, candidate, library, dotnet)
    if compiled != [hashlib.sha256(host.read_bytes()).digest() for host in hosts]:
        raise ValueError(f"{example}: an existing host binary changed during verification")
    print(f"{example}: original C and .NET hosts passed with both SDKs", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source-ref", required=True, help="Git tag or commit for the released host sources")
    parser.add_argument("--sdk-zip", type=Path, required=True, help="release SDK archive for the current platform")
    parser.add_argument("--example", choices=EXAMPLES, action="append")
    options = parser.parse_args()
    ref = git("rev-parse", "--verify", "--end-of-options", f"{options.source_ref}^{{commit}}").decode("ascii").strip()
    cc = sdk.tool("cl" if sdk.WINDOWS else "cc", None if sdk.WINDOWS else "MOON_CC")
    dotnet = sdk.tool("dotnet", "DOTNET")
    with ZipFile(options.sdk_zip) as archive, tempfile.TemporaryDirectory(prefix="moonbit-sdk-release-") as temp:
        for example in options.example or EXAMPLES:
            work = Path(temp) / example
            work.mkdir()
            verify_example(archive, ref, example, work, cc, dotnet)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, BadZipFile, subprocess.CalledProcessError) as error:
        print(f"native-sdk: {error}", file=sys.stderr)
        sys.exit(1)
