import unittest
from render_release import render


class ReleaseNotesTest(unittest.TestCase):
    def test_existing_asset_names_and_links(self):
        text = render("v0.5.53-pc0.1.57", ["JVSimulados-0.1.57.exe", "Simulados-v0.5.53.apk", "SHA256SUMS.txt"], "Beta / pré-release", "## Novidades\nTeste")
        self.assertIn("/JVSimulados-0.1.57.exe)", text)
        self.assertIn("/Simulados-v0.5.53.apk)", text)
        self.assertLess(text.index("## Baixar"), text.index("## Arquivos de apoio"))

    def test_rejects_missing_or_ambiguous_packages(self):
        for assets in (["Simulados-v0.5.53.apk"], ["Simulados-v0.5.53.apk", "JVSimulados-0.1.57.exe", "JVSimulados-v0.1.57.exe"]):
            with self.assertRaises(ValueError):
                render("v0.5.53-pc0.1.57", assets, "Estável", "")

    def test_rejects_invalid_tag(self):
        with self.assertRaises(ValueError):
            render("latest", [], "Estável", "")


if __name__ == "__main__":
    unittest.main()
