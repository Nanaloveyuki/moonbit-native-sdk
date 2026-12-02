from argparse import Namespace
import json
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch

import sdk


class BuildPreflightTests(unittest.TestCase):
    def setUp(self):
        self.options = Namespace(
            command="build", output=Path("sdk"), module=Path("example"),
            interface=Path("interface.json"), package=None, baseline=Path("baseline.json"),
        )
        for name, value in (
            ("parse_args", self.options), ("tool", "tool"), ("moon_artifact", Path("generator")),
        ):
            mocked = patch.object(sdk, name, return_value=value)
            mocked.start()
            self.addCleanup(mocked.stop)

    def test_incompatible_baseline_stops_before_module_build(self):
        failure = subprocess.CalledProcessError(1, "generator")
        with patch.object(sdk, "run", side_effect=failure) as generator:
            with patch.object(sdk, "build_archive") as build_archive:
                with self.assertRaises(subprocess.CalledProcessError):
                    sdk.main()
        generator.assert_called_once_with(
            Path("generator"), "check", self.options.baseline.resolve(), self.options.interface.resolve(),
        )
        build_archive.assert_not_called()

    def test_empty_interface_stops_before_module_build(self):
        self.options.baseline = None

        def write_empty_abi(_generator, _command, _manifest, generated):
            (generated / "abi.json").write_text(
                json.dumps({"library": "demo", "functions": []}), encoding="utf-8",
            )

        with patch.object(sdk, "run", side_effect=write_empty_abi):
            with patch.object(sdk, "build_archive") as build_archive:
                with self.assertRaisesRegex(ValueError, "must export at least one function"):
                    sdk.main()
        build_archive.assert_not_called()


if __name__ == "__main__":
    unittest.main()
