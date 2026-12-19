# J.V. Simulados

Plataforma de estudos para concursos no Windows e Android, desenvolvida por **João Vitor Ferreira da Silva**.

[Baixar a versão mais recente](https://github.com/Jvtopsilva090/jv-simulados/releases/latest) · [Termos e licenças](TERMS.md) · [Segurança](SECURITY.md)

## Recursos

- Simulados por disciplina, assunto, dificuldade e tempo.
- Correção, revisão de erros, favoritos, histórico e estatísticas.
- Cronograma, metas de estudo e exercícios discursivos.
- Banco local com questões demonstrativas e pacotes opcionais.
- Integração individual com a Quest API, mediante assinatura e chave próprias.
- Avisos de atualização pelo GitHub, sem token de acesso.

## Instalação

Na [última release](https://github.com/Jvtopsilva090/jv-simulados/releases/latest), baixe o arquivo da sua plataforma.

| Plataforma | Pacote |
| --- | --- |
| Android | `Simulados-v{versão}.apk` |
| Windows | `JVSimulados-{versão}.exe` |

Confira o SHA-256 publicado junto ao instalador. Faça backup dos estudos antes de trocar de aparelho. Atualizações Android exigem a mesma assinatura do aplicativo instalado.

Para usar a Quest API, crie sua conta em [quest.api.br](https://quest.api.br/), gere uma chave no painel e informe-a em **Quest API → Configurar chave**. Cada pessoa utiliza sua própria conta. A integração depende da assinatura e dos créditos disponíveis.

## Arquitetura

| Componente | Tecnologias |
| --- | --- |
| Desktop | Java 21, JavaFX, HTML, CSS e JavaScript |
| Mobile | Flutter e Dart |
| Dados locais | SQLite |
| Automação | GitHub Actions, Maven e Gradle |

Os dados de estudo ficam em cada dispositivo. Questões da Quest API são consultadas durante a sessão e seguem as condições do fornecedor. Os aplicativos não incluem uma chave compartilhada.

## Desenvolvimento

Requisitos Windows Desktop · JDK 21, Maven e WiX Toolset 3 para gerar o instalador.

```powershell
Set-Location jv-simulados
mvn -B test package
node --test src/test/js/online-exam.test.cjs
```

Requisitos Android · Flutter e Android SDK.

```powershell
Set-Location jv-simulados-flutter
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

## Organização

- [Windows](jv-simulados/README.md)
- [Android](jv-simulados-flutter/README.md)
- [Publicação e recuperação](RELEASE.md)
- [Changelog](CHANGELOG.md)
- [Estado do desenvolvimento](DEVELOPMENT_STATUS.md)
- [Planejamento comercial](COMMERCIAL_ROADMAP.md)
- [MMLU](MMLU.md) e [POSCOMP](POSCOMP.md) · fontes e licenças

## Créditos

Projeto e desenvolvimento · João Vitor Ferreira da Silva. Conteúdos e bibliotecas de terceiros mantêm suas respectivas licenças. Consulte [termos de uso e atribuições](TERMS.md).
