import unittest
import tempfile
from pathlib import Path

from check_release import versions


class ReleaseVersionsTest(unittest.TestCase):
    def test_project_versions(self):
        android, code, pc = versions()
        self.assertRegex(android, r"^\d+\.\d+\.\d+$")
        self.assertRegex(pc, r"^\d+\.\d+\.\d+$")
        self.assertGreater(code, 0)

    def test_rejects_missing_android_version(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            app = root / "jv-simulados-flutter"
            app.mkdir()
            (app / "pubspec.yaml").write_text("version: invalid", encoding="utf-8")
            with self.assertRaises(ValueError):
                versions(root)


if __name__ == "__main__":
    unittest.main()
