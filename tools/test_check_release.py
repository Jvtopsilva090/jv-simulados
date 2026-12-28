import unittest
import tempfile
from pathlib import Path

from check_release import versions, check_metadata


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

    def test_current_tag_matches_all_version_sources(self):
        android, _, pc, tag = check_metadata()
        self.assertEqual(tag, f"v{android}-pc{pc}")
        self.assertEqual(check_metadata(tag=tag)[3], tag)
        with self.assertRaises(ValueError):
            check_metadata(tag=tag + "-wrong")

    def test_rejects_stale_updater_version(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            paths = {
                "jv-simulados-flutter/pubspec.yaml": "version: 1.2.3+4\n",
                "jv-simulados/pom.xml": '<project xmlns="http://maven.apache.org/POM/4.0.0"><version>2.3.4</version></project>',
                "jv-simulados-flutter/lib/app_update.dart": "const androidAppVersion = '1.2.2';\n",
                "jv-simulados/src/main/java/br/com/jvsimulados/service/AppUpdateService.java": 'public static final String VERSION = "2.3.4";\n',
            }
            for name, content in paths.items():
                path = root / name
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(content, encoding="utf-8")
            with self.assertRaises(ValueError):
                check_metadata(root)


if __name__ == "__main__":
    unittest.main()
