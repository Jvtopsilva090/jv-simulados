"""Render release notes from verified package filenames and version tags."""
import argparse
import re
from pathlib import Path
from urllib.parse import quote

REPOSITORY = "Jvtopsilva090/jv-simulados"


def render(tag, assets, status, notes, repository=REPOSITORY):
    match = re.fullmatch(r"v(\d+\.\d+\.\d+)-pc(\d+\.\d+\.\d+)", tag)
    if not match or status not in ("Estável", "Beta / pré-release", "Rascunho"):
        raise ValueError("Tag ou estado inválido")
    android, windows = match.groups()
    android_names = [a for a in assets if a == f"Simulados-v{android}.apk"]
    windows_names = [a for a in assets if a in (f"JVSimulados-{windows}.exe", f"JVSimulados-v{windows}.exe")]
    if len(android_names) != 1 or len(windows_names) != 1:
        raise ValueError("APK ou instalador esperado ausente ou ambíguo")
    base = f"https://github.com/{repository}/releases/download/{quote(tag, safe='')}"
    def link(name):
        return f"{base}/{quote(name, safe='')}"
    packages = [windows_names[0], android_names[0]]
    support = [a for a in assets if a not in packages]
    lines = [f"## J.V. Simulados — Windows {windows} / Android {android}", "",
             f"**Status:** {status}", "", "## Baixar", "",
             f"- [Windows · Instalador (.exe)]({link(packages[0])})",
             f"- [Android · Aplicativo (.apk)]({link(packages[1])})", "", "## Arquivos de apoio", ""]
    lines.extend(f"- [{a}]({link(a)})" for a in sorted(support))
    if not support:
        lines.append("Nenhum arquivo de apoio publicado nesta versão.")
    lines.extend(["", notes.strip(), "", "## Como atualizar", "",
                  "1. Faça uma cópia de segurança dos dados locais nas configurações, quando disponível.",
                  "2. Baixe o arquivo da sua plataforma e confira o SHA-256, se publicado.",
                  "3. Execute o instalador no Windows ou abra o APK no Android. Atualize sobre a instalação existente para preservar os dados.",
                  "4. Abra o app e confira histórico e preferências. No Android, a assinatura precisa corresponder à instalação anterior. Evite desinstalar sem backup.", ""])
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--tag", required=True)
    parser.add_argument("--assets-dir", type=Path, required=True)
    parser.add_argument("--status", required=True)
    parser.add_argument("--notes", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    assets = [p.name for p in args.assets_dir.iterdir() if p.is_file()]
    args.output.write_text(render(args.tag, assets, args.status, args.notes.read_text(encoding="utf-8")), encoding="utf-8")


if __name__ == "__main__":
    main()
