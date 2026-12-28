"""Check the paired Android/Windows versions used for release tags."""
import argparse
import re
from pathlib import Path
from xml.etree import ElementTree

ROOT = Path(__file__).resolve().parents[1]


def versions(root=ROOT):
    yaml = (root / "jv-simulados-flutter/pubspec.yaml").read_text(encoding="utf-8")
    matches = re.findall(r"^version:\s*(\d+\.\d+\.\d+)\+(\d+)[ \t]*$", yaml, re.M)
    if len(matches) != 1:
        raise ValueError("Versão Android ausente, duplicada ou inválida")
    android, code = matches[0]
    if int(code) < 1:
        raise ValueError("Código de versão Android deve ser positivo")
    pom = ElementTree.parse(root / "jv-simulados/pom.xml").getroot()
    pc = pom.findtext("{http://maven.apache.org/POM/4.0.0}version")
    if not pc or not re.fullmatch(r"\d+\.\d+\.\d+", pc):
        raise ValueError("Versão Windows ausente ou inválida")
    return android, int(code), pc


def check_metadata(root=ROOT, tag=None):
    android, code, pc = versions(root)
    dart = (root / "jv-simulados-flutter/lib/app_update.dart").read_text(encoding="utf-8")
    java = (root / "jv-simulados/src/main/java/br/com/jvsimulados/service/AppUpdateService.java").read_text(encoding="utf-8")
    dart_versions = re.findall(r"^\s*const\s+androidAppVersion\s*=\s*'([^']+)'\s*;", dart, re.M)
    java_versions = re.findall(r'\b(?:public|private|protected)\s+static\s+final\s+String\s+VERSION\s*=\s*"([^"]+)"\s*;', java)
    if dart_versions != [android] or java_versions != [pc]:
        raise ValueError("As versões do verificador de atualizações devem corresponder aos projetos")
    expected = f"v{android}-pc{pc}"
    if tag and tag != expected:
        raise ValueError(f"Tag incompatível com os projetos; esperado {expected}")
    return android, code, pc, expected


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--tag")
    args = parser.parse_args()
    try:
        android, code, pc, expected = check_metadata(tag=args.tag)
    except (ValueError, OSError, ElementTree.ParseError) as error:
        parser.error(str(error))
    print(f"Android {android} ({code}); Windows {pc}; tag {expected}")


if __name__ == "__main__":
    main()
