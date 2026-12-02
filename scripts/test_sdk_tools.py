from contextlib import redirect_stderr
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import patch

import sdk


class NativeToolTests(unittest.TestCase):
    def test_moon_artifact_path_is_utf8_with_localized_compiler_output(self):
        reported = str(Path("路径") / "adapter.a")
        artifact = Path(os.fsdecode(reported.encode("utf-8")))
        diagnostic = "正在创建库 adapter.lib".encode("gbk")
        payload = diagnostic + b"\n" + json.dumps(
            {"$message_type": "artifact", "path": reported}, ensure_ascii=False,
        ).encode("utf-8")
        real_run = subprocess.run

        def mock_moon(_command, **kwargs):
            kwargs["encoding"] = kwargs.get("encoding") or "ascii"
            return real_run([
                sys.executable, "-c", f"import sys; sys.stdout.buffer.write({payload!r})",
            ], **kwargs)

        log = io.StringIO()
        with patch.object(sdk.subprocess, "run", side_effect=mock_moon), redirect_stderr(log):
            self.assertEqual(sdk.moon_artifact("moon", Path.cwd(), Path("target")), artifact)
        self.assertIn("adapter.lib", log.getvalue())

    def test_linux_linker_keeps_commas_in_export_map_path(self):
        generated = Path("path, with comma")
        with patch.object(sdk, "WINDOWS", False), patch.object(sdk, "run") as command:
            sdk.link_sdk(Path("package.a"), generated, generated, "demo", "cc")
        arguments = command.call_args.args
        linker_argument = arguments.index("-Xlinker") + 1
        self.assertEqual(arguments[linker_argument], f"--version-script={generated / 'sdk.map'}")

    def verify_pe(self, rows):
        output = "  1 ordinal base\r\n    ordinal hint RVA      name\r\n" + "\r\n".join(rows)
        with patch.object(sdk, "WINDOWS", True), patch.object(sdk, "tool", return_value="dumpbin"):
            with patch.object(sdk, "run", return_value=subprocess.CompletedProcess([], 0, stdout=output)):
                sdk.verify_exports(Path("demo.dll"), {"demo_direct"})

    def test_dumpbin_accepts_exact_direct_exports(self):
        self.verify_pe(["          1    0 00001000 demo_direct"])

    def test_dumpbin_detects_named_forwarders_without_an_rva(self):
        for name in ("demo_direct", "unlisted"):
            with self.subTest(name=name):
                rows = ["          1    0 00001000 demo_direct"] if name == "unlisted" else []
                rows.append(f"          2    1          {name} (forwarded to kernel32.CloseHandle)")
                with self.assertRaisesRegex(ValueError, f"forwarded exports.*{name}"):
                    self.verify_pe(rows)

    def test_dumpbin_detects_unnamed_extra_exports(self):
        with self.assertRaisesRegex(ValueError, "extra exports.*NONAME"):
            self.verify_pe([
                "          1    0 00001000 demo_direct",
                "          2      00001500 [NONAME]",
            ])


if __name__ == "__main__":
    unittest.main()
