# J.V. Simulados — PC e Android

Aplicativo de estudos para o TCE-GO 2027. O projeto Windows usa Java 21, JavaFX, HTML, CSS, JavaScript e SQLite. O Android usa Flutter e SQLite. Os dados de cada plataforma são independentes.

## Projetos

- [Windows](jv-simulados/README.md) — aplicativo desktop e scripts de empacotamento.
- [Android](jv-simulados-flutter/README.md) — aplicativo móvel e testes Flutter.
- [Publicação](RELEASE.md) — assinatura, versões e automação.
- [Estado do desenvolvimento](DEVELOPMENT_STATUS.md) e [alterações](CHANGELOG.md).

## Uso

Os pacotes compilados são distribuídos nas Releases quando o fluxo de publicação estiver configurado. Atualizações devem preservar o banco pessoal e usar a mesma assinatura Android. Configure a chave Quest API diretamente em cada dispositivo. A validação consulta a cota antes de guardar a nova chave.

Em **Simulado**, a opção integrada combina questões locais elegíveis e questões da Quest API para a disciplina selecionada. A busca online pode consumir créditos. Se a API falhar, o aplicativo pode usar as questões locais disponíveis. A revisão das questões locais erradas ou marcadas é registrada no dispositivo.

O banco inicial contém 30 questões autorais demonstrativas. Questões importadas precisam de revisão do gabarito. A busca online requer assinatura e créditos na Quest API; a tela informa o custo estimado. As últimas 10 correções online ficam protegidas no dispositivo por até 30 dias. A consulta exige conexão e autenticação válida na Quest API. Backups comuns excluem esse conteúdo e as chaves.

## Desenvolvimento

No Windows, instale JDK 21, Maven, WiX Toolset 3 e Flutter com Android SDK. Consulte os guias de cada projeto para os comandos de compilação.

```powershell
Set-Location jv-simulados
mvn -B test package
node --test src/test/js/online-exam.test.cjs
Set-Location ../jv-simulados-flutter
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

Não inclua bancos pessoais, chaves, arquivos de assinatura ou senhas no repositório. A assinatura local de desenvolvimento serve para testes. Confira a identidade da assinatura antes de atualizar instalações existentes.

Pacote opcional de questões licenciadas: [POSCOMP](POSCOMP.md).

Pacote complementar de computação e matemática: [MMLU](MMLU.md).
