---
name: moonbit-native-sdk-verification
description: Build or troubleshoot MoonBit Native SDK verification on Linux x64 and Windows x64. Use when a foreign archive fails to link, a C or .NET host cannot load an SDK, or a release needs native export and compatibility evidence.
---

# Verify native SDKs

Run `python3 scripts/sdk.py verify` on Linux or `py -3 scripts/sdk.py verify` from an x64 Native Tools prompt on Windows. Use `--example bytes` to isolate archive, loader, and ownership failures before running the real-library examples. The repository README describes the prerequisites and output layout.

Separate the first failing stage by checking the archive, linked library, actual export table, and each host in that order.

- On Linux, preserve the compiler wrapper in `scripts/pic-cc.sh` when building a shared SDK. The default MoonBit archive can contain a runtime object with non-PIC relocations.
- On Windows, use the x64 MSVC environment and inspect the DLL with `dumpbin /exports`. MoonBit can emit COFF export directives from runtime objects. The linker script removes those from a private copy before applying the generated export allowlist.
- Check the native library next to the failing executable or managed assembly. In the upgrade test, both old hosts should keep their original binaries while their native library is replaced.
- Report the native compiler, MoonBit and managed runtime versions, the ABI input or release tag, and the first failing command. If a managed assembly was built on one OS and executed on another, record both platforms.

Use local builds and checks unless the user requests publishing, uploading, or changing a release.
