import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import sdk


class PublishTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.source = self.root / "ready"
        self.output = self.root / "sdk"
        self.library = "demo"
        self.artifacts = self.write_sdk(self.source, self.library, "new")

    def write_sdk(self, path, library, build):
        path.mkdir()
        filenames = (*sdk.SDK_FILES, sdk.native_name(library))
        if sdk.WINDOWS:
            filenames += (f"{library}.lib",)
        for name in filenames:
            (path / name).write_text(build, encoding="utf-8")
        (path / "abi.json").write_text(json.dumps({"library": library}), encoding="utf-8")
        return filenames

    def snapshot(self, path):
        return {entry.name: entry.read_bytes() for entry in path.iterdir()}

    def publish(self):
        sdk.install_sdk_files(self.source, self.output, self.artifacts, self.library)

    def test_can_publish_twice_to_same_output(self):
        self.output.mkdir()
        self.publish()
        self.assertEqual(self.snapshot(self.output), self.snapshot(self.source))
        (self.source / "sdk.h").write_text("updated header", encoding="utf-8")
        self.publish()
        self.assertEqual(self.snapshot(self.output), self.snapshot(self.source))
        self.assertEqual(set(self.root.iterdir()), {self.source, self.output})

    def test_rejects_output_for_another_library(self):
        self.write_sdk(self.output, "other", "old")
        old = self.snapshot(self.output)
        with self.assertRaisesRegex(ValueError, "another library"):
            self.publish()
        self.assertEqual(self.snapshot(self.output), old)

    def test_preserves_unrelated_files(self):
        self.write_sdk(self.output, self.library, "old")
        (self.output / "host").write_text("user data", encoding="utf-8")
        old = self.snapshot(self.output)
        with self.assertRaisesRegex(ValueError, "outside this SDK"):
            self.publish()
        self.assertEqual(self.snapshot(self.output), old)

    def test_failed_copy_preserves_previous_sdk(self):
        self.write_sdk(self.output, self.library, "old")
        old = self.snapshot(self.output)
        (self.source / "Native.cs").unlink()
        with self.assertRaises(FileNotFoundError):
            self.publish()
        self.assertEqual(self.snapshot(self.output), old)
        self.assertEqual(set(self.root.iterdir()), {self.source, self.output})

    def test_failed_install_restores_previous_sdk(self):
        self.write_sdk(self.output, self.library, "old")
        old = self.snapshot(self.output)
        original_rename = Path.rename

        for failure in (OSError("injected rename failure"), KeyboardInterrupt()):
            with self.subTest(failure=type(failure).__name__):
                def rename(path, target):
                    if path.name == "candidate":
                        raise failure
                    return original_rename(path, target)

                with patch.object(type(self.output), "rename", rename):
                    with self.assertRaises(type(failure)):
                        self.publish()
                self.assertEqual(self.snapshot(self.output), old)
                self.assertEqual(set(self.root.iterdir()), {self.source, self.output})

    def test_existing_publication_lock_is_preserved(self):
        lock = self.output.with_name(f".{self.output.name}.sdk-publish")
        lock.mkdir()
        with self.assertRaisesRegex(ValueError, "publication in progress"):
            self.publish()
        self.assertTrue(lock.is_dir())
        self.assertFalse(self.output.exists())


if __name__ == "__main__":
    unittest.main()
