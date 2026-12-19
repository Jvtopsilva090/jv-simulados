"""Check the paired Android/Windows versions used for release tags."""
import argparse
import re
from pathlib import Path
from xml.etree import ElementTree

ROOT = Path(__file__).resolve().parents[1]


def versions(root=ROOT):
    yaml = (root / "jv-simulados-flutter/pubspec.yaml").read_text(encoding="utf-8")
    match = re.search(r"^version:\s*(\d+\.\d+\.\d+)\+(\d+)\s*$", yaml, re.M)
    if not match:
        raise ValueError("Versão Android ausente ou inválida")
    pom = ElementTree.parse(root / "jv-simulados/pom.xml").getroot()
    pc = pom.findtext("{http://maven.apache.org/POM/4.0.0}version")
    if not pc or not re.fullmatch(r"\d+\.\d+\.\d+", pc):
        raise ValueError("Versão Windows ausente ou inválida")
    return match.group(1), int(match.group(2)), pc


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--tag")
    args = parser.parse_args()
    android, code, pc = versions()
    dart = (ROOT / "jv-simulados-flutter/lib/app_update.dart").read_text(encoding="utf-8")
    java = (ROOT / "jv-simulados/src/main/java/br/com/jvsimulados/service/AppUpdateService.java").read_text(encoding="utf-8")
    if f"androidAppVersion = '{android}'" not in dart or f'VERSION = "{pc}"' not in java:
        parser.error("As versões do verificador de atualizações devem corresponder aos projetos")
    expected = f"v{android}-pc{pc}"
    if args.tag and args.tag != expected:
        parser.error(f"Tag incompatível com os projetos; esperado {expected}")
    print(f"Android {android} ({code}); Windows {pc}; tag {expected}")


if __name__ == "__main__":
    main()
