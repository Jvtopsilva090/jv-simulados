> **Desenvolvimento 0.5.50 Android / 0.1.54 Windows.** O número da última release pública pode ser diferente. Consulte a seção Releases para baixar versões publicadas.

<div align="center">

<img src="README-banner.svg" alt="J.V. Simulados — plataforma de estudos para Android e Windows" width="100%">

<br><br>

[![Última versão](https://img.shields.io/github/v/release/Jvtopsilva090/jv-simulados?style=for-the-badge&label=Vers%C3%A3o&color=0d9488)](https://github.com/Jvtopsilva090/jv-simulados/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/Jvtopsilva090/jv-simulados/total?style=for-the-badge&label=Downloads&color=2563eb)](https://github.com/Jvtopsilva090/jv-simulados/releases)
[![Plataformas](https://img.shields.io/badge/Android%20%7C%20Windows-172b40?style=for-the-badge)](#instalação)
[![GitHub Actions](https://img.shields.io/github/actions/workflow/status/Jvtopsilva090/jv-simulados/validate.yml?style=for-the-badge&label=CI&color=16a34a)](https://github.com/Jvtopsilva090/jv-simulados/actions)

**Simulados · Revisão de erros · Estatísticas · Planejamento**

[⬇️ Baixar](#instalação) · [✨ Recursos](#recursos) · [🔑 Quest API](#quest-api) · [🛠️ Desenvolvimento](#desenvolvimento)

</div>

---

## Visão geral

O **J.V. Simulados** é uma plataforma de preparação para concursos com aplicativos para Android e Windows. Organize seus estudos, pratique por disciplina e acompanhe seus resultados em cada dispositivo.

## Recursos

| Área | O que você encontra |
| --- | --- |
| 📝 Simulados | Filtros por disciplina, assunto e dificuldade, com tempo configurável |
| 🎯 Correção | Respostas, explicações disponíveis e revisão de erros |
| 📊 Desempenho | Histórico, estatísticas e gráficos de evolução |
| 📅 Planejamento | Metas, cronograma e exercícios discursivos |
| ⭐ Banco local | Favoritos, questões locais e pacotes opcionais |
| 🌐 Quest API | Consulta online com conta e chave individuais |
| 🔔 Atualizações | Aviso de novas versões estáveis pelo GitHub |

## Instalação

Acesse a **[última release](https://github.com/Jvtopsilva090/jv-simulados/releases/latest)** e escolha seu pacote.

| Plataforma | Arquivo | Como instalar |
| --- | --- | --- |
| 🤖 Android | `Simulados-v{versão}.apk` | Baixe e abra o APK. Autorize a instalação pela origem se o Android solicitar. |
| 🖥️ Windows | `JVSimulados-{versão}.exe` | Baixe e execute o instalador. |

Os arquivos `.sha256` acompanham os instaladores para conferência de integridade. Faça backup dos estudos antes de trocar de dispositivo. Atualizações Android exigem a mesma assinatura do aplicativo instalado.

## Quest API

1. Acesse [quest.api.br](https://quest.api.br/) e crie sua conta.
2. Gere uma chave no painel da sua conta.
3. No aplicativo, abra **Quest API → Configurar chave** e informe a chave.

Cada pessoa usa sua própria conta. A disponibilidade depende do plano e dos créditos da Quest API. Não compartilhe sua chave.

## Arquitetura

| Componente | Tecnologias |
| --- | --- |
| Windows | Java 21, JavaFX, HTML, CSS e JavaScript |
| Android | Flutter e Dart |
| Armazenamento | SQLite |
| Automação | GitHub Actions, Maven e Gradle |

Os dados de estudo ficam em cada dispositivo. Questões da Quest API são consultadas durante a sessão e seguem as condições do fornecedor. Os aplicativos não incluem uma chave compartilhada.

## Desenvolvimento

**Windows** · JDK 21, Maven e WiX Toolset 3 para gerar o instalador.

```powershell
Set-Location jv-simulados
mvn -B test package
node --test src/test/js/online-exam.test.cjs
```

**Android** · Flutter e Android SDK.

```powershell
Set-Location jv-simulados-flutter
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

## Documentação

- [Windows](jv-simulados/README.md) · [Android](jv-simulados-flutter/README.md)
- [Publicação e recuperação](RELEASE.md) · [Changelog](CHANGELOG.md)
- [Estado do desenvolvimento](DEVELOPMENT_STATUS.md) · [Planejamento comercial](COMMERCIAL_ROADMAP.md)
- [Segurança](SECURITY.md) · [Termos e licenças](TERMS.md)
- [MMLU](MMLU.md) · [POSCOMP](POSCOMP.md) — fontes e atribuições

---

<div align="center">

**J.V. Simulados** · Projeto e desenvolvimento por **João Vitor Ferreira da Silva**

[Portfólio](https://jvtopsilva090.github.io/) · [Releases](https://github.com/Jvtopsilva090/jv-simulados/releases) · [Reportar um problema](https://github.com/Jvtopsilva090/jv-simulados/issues)

</div>


## Plano pessoal de estudos

No Dashboard, selecione a data da prova no calendário e ajuste a meta diária. Em **Colocar seu plano**, informe nome, segunda-feira inicial, duração, dias e minutos por dia. Adicione assuntos manualmente, busque matérias na Quest API com sua própria chave ou cole uma lista com uma linha por assunto, como `Redes: TCP/IP`. O cronograma distribui os assuntos em sequência pelos dias selecionados. Os minutos realizados são registrados em cada bloco.

O plano anterior continua no banco local. Em Cronograma, use a opção de consultar o plano anterior quando disponível. Alterar o plano pessoal pode mudar a distribuição dos blocos futuros e anteriores. O progresso é associado à data, matéria e assunto.

### Privacidade da chave

A Quest API usa a chave configurada no dispositivo. No Windows ela é protegida por DPAPI para o usuário Windows atual. No Android usa o armazenamento seguro do aplicativo e é excluída das regras de backup. Os instaladores não incluem uma chave compartilhada. Uma instalação sobre o mesmo perfil pode reutilizar a chave já salva. Em computadores e aparelhos compartilhados, use contas separadas e remova a chave nas configurações ao deixar de usar o app. O login comercial com Supabase continua sendo uma etapa separada.

### Atualizações dentro do aplicativo

Em Atualizações, verifique a versão estável. O aplicativo baixa o instalador da plataforma e confere o SHA-256 informado pelo GitHub. O sistema solicita confirmação para instalar. No Android, pode ser necessário permitir instalações desta fonte e repetir a operação. A assinatura do APK deve ser compatível com a instalação existente.

### Histórico Quest API

Ao finalizar, a correção recente é guardada no armazenamento protegido do usuário, limitada a 10 sessões e 30 dias. A consulta exige assinatura válida. O relatório PDF/CSV contém resumos e não exporta questões da API. Sessões antigas sem detalhes mantêm apenas o resumo. Sem comentário da fonte, a tela mostra o gabarito e indica que não há justificativa detalhada.

## Revisão opcional com Gemini

Na correção, selecione **Explicar com Gemini** e informe sua própria chave criada no
[Google AI Studio](https://aistudio.google.com/apikey). A chave é usada somente na
solicitação e não é salva. Cada envio exige confirmação e contém enunciado,
alternativas, gabarito e resposta. Confira a licença da questão antes de enviar.
O texto gerado pode conter erros e não altera o gabarito ou o histórico.

O nível gratuito tem limites e pode usar conteúdo para melhorar produtos do Google.
Consulte [preços](https://ai.google.dev/gemini-api/docs/pricing) e
[termos](https://ai.google.dev/gemini-api/terms). Os termos impõem restrições de idade
e região, inclusive exigência de serviços pagos para clientes no EEE, Suíça e Reino Unido.
Não habilitamos faturamento. A API pode cobrar se a chave do usuário pertencer a um
projeto com faturamento ativo. A aplicação não consegue verificar o plano da chave.
Não use dados pessoais ou conteúdo sem autorização. A opção de copiar para ChatGPT
abre uma revisão manual e não envia texto automaticamente. A API OpenAI tem
[faturamento separado](https://help.openai.com/en/articles/9039756-managing-billing-for-chatgpt-and-the-api-platform).
Sem IA, a correção mantém o comentário da fonte ou a explicação local disponível.

### Integrações e discursivas

Em Configurações → Integrações/APIs, configure sua própria chave Quest API ou Gemini.
Os sites oficiais são https://quest.api.br/ e https://aistudio.google.com/apikey.
O teste consulta a cota Quest ou os metadados do modelo Gemini. Ele não solicita questões.
O armazenamento opcional da chave Gemini usa DPAPI no Windows e armazenamento seguro
do Android. O acesso depende do usuário do sistema e do dispositivo.

Na tela Discursivas, selecione os campos de geração e autorize cada envio ao Gemini.
Revise os exercícios antes de salvar. Questões objetivas geradas ficam no banco de treino IA.
Para corrigir uma discursiva, finalize a resposta no Windows ou salve o estudo no Android
e abra a correção no histórico. Informe critérios que somem 100 e um espelho autorizado
quando disponível. A nota da IA é estimada e pode conter erros. Falhas não geram nota.
Confira limites, privacidade e custos em https://ai.google.dev/gemini-api/docs/pricing.
O nível gratuito pode usar conteúdo para melhorar produtos Google. Não há ativação de
faturamento pelo aplicativo. Use conteúdo autorizado e sem dados pessoais.
