# J.V. Simulados — TCE-GO 2027

## Atualização 0.1.44

Em Simulados, a fonte integrada combina questões locais elegíveis e questões da Quest API. A busca online pode consumir créditos. Erros e marcações locais entram na revisão espaçada.

Aplicativo desktop offline para Windows, em Java 21, JavaFX, HTML, CSS, JavaScript e SQLite. A interface HTML é renderizada pelo WebView dentro da janela JavaFX; não há navegador externo nem servidor local.

## Executar

Para uso diário no Windows, abra o atalho **JVSimulados** criado pelo instalador, que aponta para `%LOCALAPPDATA%\JVSimuladosApp\JVSimulados.exe`. A versão instalada é 0.1.31; o Java necessário acompanha o pacote. A data, a contagem regressiva e a semana atual mudam na virada do dia ou ao voltar à janela.

O instalador Windows 0.1.31 está em `Downloads/JVSimulados-0.1.31.exe` nesta máquina. Ele instala o programa em `%LOCALAPPDATA%\JVSimuladosApp` e oferece atalhos na área de trabalho e no menu Iniciar. O banco pessoal fica separado, em `%LOCALAPPDATA%\JVSimulados\jv-simulados.db`. Preserve esse arquivo ao atualizar; ele contém histórico e configuração protegida da Quest API. Antes da instalação 0.1.31, foi feita uma cópia do banco e conferida a integridade.

Na v0.1.31, a revisão mostra as questões pendentes, inclusive as marcadas em simulados concluídos. O banco local permite marcar favoritas e filtrá-las sem revelar o gabarito. A meta diária de 10 a 480 minutos pode ser ajustada no painel e usa simulados locais e online concluídos e blocos do cronograma de hoje. Há busca de aulas por disciplina e assunto no YouTube e campo opcional para explicação e vídeo nas questões autorais. A Quest API tem o atalho “questões do meu plano” e a opção de iniciar simulado online por disciplina. A estimativa de créditos aparece antes da busca. O simulado online em andamento é protegido para recuperação no mesmo usuário Windows, após autenticação na Quest API. O histórico guarda os totais da sessão concluída.

Para executar pelo código-fonte, são necessários JDK 21 e Maven 3.9 no `PATH`.

```powershell
Set-Location 'jv-simulados'
.\executar.ps1
```

Na primeira execução, o programa cria o banco em `%LOCALAPPDATA%\JVSimulados\jv-simulados.db` e cadastra 30 questões **autorais demonstrativas**. Nenhuma questão é atribuída à FCC ou ao TCE-GO. A aplicação funciona sem API Key e sem internet após o download inicial das dependências Maven.

## Compilar e testar

```powershell
.\compilar.ps1
```

O script executa `mvn clean test package`. Para gerar uma nova versão portátil, use `./empacotar.ps1 -PackageLabel <nova-versao>` com Maven e `jpackage` do JDK 21. Para criar outro instalador a partir da versão portátil, use `./gerar-instalador.ps1 -AppVersion <nova-versao> -ImageLabel <pasta-da-versao-portatil>` com WiX Toolset 3 instalado. Os scripts recusam sobrescrever pacotes existentes.

## Recursos implementados

- Dashboard com data e contagem regressiva para 17/01/2027, atualizadas automaticamente pelo calendário, e dados reais do banco demonstrativo.
- Banco de questões local consultável por disciplina, sem revelar o gabarito.
- Simulados de 15 a 180 minutos, quantidades predefinidas ou personalizadas, e filtro por disciplina.
- Uma questão por vez, alternativas, navegação, grade de números, marcação para revisão e progresso.
- Resposta salva imediatamente em SQLite; recuperação da sessão e do prazo após reiniciar.
- Encerramento com confirmação; prazo esgotado encerra automaticamente; respostas não podem ser alteradas após entrega.
- Temas escuro e claro. O escuro é o padrão.
- Correção após a entrega, com acertos, erros, brancos, questões anuladas, percentual e tempo utilizado.
- Gabarito e resposta escolhida por questão, visíveis apenas após a entrega.
- Aproveitamento por disciplina e pontuação ponderada de treino (gerais peso 1; específicas peso 2).
- Histórico de simulados, evolução semanal, disciplinas fortes e fracas e indicadores do dia e da semana.
- Migrações SQLite v2 e v3 para preservar tentativas da Fase 1 e registrar gabarito e peso por simulado.
- Importação de CSV e JSON com prévia editável, validação estrutural, detecção de duplicatas e revisão humana do gabarito antes de liberar questões para simulados.
- Integração opcional com Quest API V2: filtros oficiais, consulta de cota, estimativa de custo e consulta temporária paginada de questões com gabarito. A chave fica protegida pelo Windows para o usuário atual.
- Animações leves na navegação, nos cartões e nas ações, respeitando a preferência do sistema por movimento reduzido.
- Ícone próprio na janela, na interface e no atalho `J.V. Simulados` da área de trabalho.
- Migração SQLite v4 para alternativas dinâmicas, origem e estado de revisão, preservando tentativas anteriores.
- Cronograma local de 11 semanas, entre 02/11/2026 e 16/01/2027, com dois blocos por dia, assuntos editáveis e registro de minutos estudados.
- Simulado da semana que seleciona questões pela combinação exata de disciplina e assunto do cronograma e informa os blocos sem questões.
- Simulados normais com preferência obrigatória por questões inéditas; repetição apenas quando marcada. Modo separado para refazer erros.
- Revisão espaçada de questões erradas após 1, 7 e 30 dias, com lista de revisões no prazo e assuntos de maior dificuldade.
- Estudos de caso discursivos autorais, com rascunho salvo, cronômetro persistido, contagem de palavras, pesos configuráveis para a rubrica, autoavaliação e exportação TXT.
- Migração SQLite v5 para cronograma, revisões e estudos discursivos.
- Cadastro e edição de questões autorais no banco local. A edição é bloqueada quando a questão já foi usada em um simulado, para preservar o histórico; o gabarito precisa ser conferido antes do uso.
- Filtro de dificuldade de 1 a 5 e distribuição proporcional por disciplina para simulados normais e da semana. Questões sem dificuldade cadastrada entram somente na opção “Todas”.
- Exportação do histórico de resultados em CSV e PDF, sem sobrescrever arquivos existentes.
- Exportação de estudos discursivos em TXT ou PDF.
- Aplicativo Windows portátil com o ícone próprio e Java incluído. Ao detectar uma janela do FiveM, a abertura escolhe outro monitor quando disponível.

O executável do instalador ainda não possui assinatura digital; o Windows pode mostrar uma confirmação de procedência ao abri-lo. A pontuação ponderada é uma **estimativa de treino**, não uma nota oficial. Os comentários das questões demonstrativas são autorais e não são atribuídos a fontes oficiais. A autoavaliação discursiva é uma rubrica de estudo, não uma nota oficial.

## Banco de questões

Os arquivos de exemplo estão em `samples/exemplo_questoes.csv` e `samples/exemplo_questoes.json`. Use a aba **Importar CSV/JSON** para escolher um arquivo de até 5 MB e 1000 registros. Confira ou edite cada enunciado, alternativa e gabarito antes de adicionar. Questões novas entram como **pendentes**; na aba **Conferir gabaritos**, leia a questão completa e aprove, corrija a resposta ou rejeite. Apenas questões aprovadas entram nos simulados. A validação automática confere formato e consistência, mas não consegue garantir que a resposta esteja semanticamente correta.

Na aba **Questões autorais**, cadastre disciplina, assunto, enunciado, 2 a 10 alternativas, dificuldade opcional e o gabarito proposto. Revise e aprove a questão na aba **Conferir gabaritos**. Questões autorais já usadas em simulados não podem ser editadas.

Na aba **Quest API**, configure sua chave por uma janela nativa, carregue filtros oficiais, consulte a cota e faça uma busca. Filtros e cota não cobram créditos de questões; a busca pode consumir créditos conforme o preço vigente exibido pela API. O aplicativo consulta cota e preço antes de buscar e limita a página aos créditos disponíveis. As questões recebidas são exibidas apenas temporariamente: a aplicação mantém o conteúdo em memória durante a sessão, conforme sua política de armazenamento, por isso elas não entram nos simulados offline. Recursos com imagem ou fórmula não suportada são ignorados. A integração depende de internet, chave válida e créditos na conta. Houve consultas autenticadas limitadas em ciclo anterior; o comportamento no aparelho Android ainda requer validação física. Consulte a [documentação oficial da Quest API](https://quest.api.br/docs).

O atalho da área de trabalho inicia o executável portátil. O ícone original está em `assets/jv-simulados.png`; a versão Windows está em `assets/jv-simulados.ico`.

## Cronograma, revisão e discursivas

No **Cronograma de Estudos**, selecione uma das 11 semanas, edite a disciplina e o assunto de cada bloco e registre os minutos estudados. O **Simulado da Semana** considera somente questões locais revisadas cujo assunto e disciplina correspondam exatamente ao bloco. A tela informa quando não há questões suficientes; ajuste os assuntos ou a quantidade antes de iniciar. Nas configurações de simulado, marque **Incluir questões já respondidas** para repetir questões do conjunto. Os simulados normais deixam de repetir até esgotar as questões inéditas elegíveis.

Em **Revisão de Erros**, respostas incorretas entram no ciclo de 1 dia. Ao acertar no modo **Refazer meus erros**, a próxima revisão passa para 7 dias, depois 30 dias; um novo erro reinicia o ciclo. O modo de revisão prioriza questões vencidas e depois aquelas com mais erros. As respostas de simulados antigos foram consideradas sem apagar o histórico. Questões em branco não entram automaticamente nesse ciclo.

Em **Estudos Discursivos**, escolha um enunciado autoral e a duração. A resposta é salva automaticamente após uma breve pausa na digitação e ao sair do campo; também há botão de salvar. O prazo permanece no banco ao fechar a janela. Após finalizar, a resposta fica bloqueada para edição e pode receber pontuações de autoavaliação de 0 a 5 por critério. Os pesos dos quatro critérios são configuráveis e salvos localmente. **Exportar TXT** e **Exportar PDF** criam arquivos escolhidos pelo usuário; arquivos existentes não são sobrescritos.

## Organização

- `src/main/java/br/com/jvsimulados/data`: banco e migrações v1–v5.
- `src/main/java/br/com/jvsimulados/domain`: modelos.
- `src/main/java/br/com/jvsimulados/service`: regras e persistência do simulado.
- `src/main/java/br/com/jvsimulados/ui`: janela JavaFX e ponte de dados segura para a interface.
- `src/main/resources/app`: HTML, CSS e JavaScript.
- `src/main/resources/demo-questions.txt` e `demo-explanations.txt`: banco autoral demonstrativo com explicações revisadas.
- `src/test`: testes de persistência, recuperação, prazo, correção, importação e conversão da API.

## Fase 1 — validação

Estrutura Maven compilada com Java 21. Testes JUnit cobrem migração e carga inicial, persistência de resposta e marcação, recuperação do prazo, ocultação do gabarito na ponte de interface, bloqueio após entrega e bloqueio após o prazo. A interface foi aberta no Windows 11; um simulado de 30 questões foi iniciado, respondido, recuperado após reiniciar e entregue por confirmação nativa.

## Fase 2 — validação

Testes JUnit cobrem acertos, erros, brancos, pesos 1 e 2, questões anuladas, gabarito congelado na criação do simulado, proteção do gabarito antes da entrega, estatísticas locais e encerramento automático de uma sessão expirada. A versão nova foi aberta no Windows 11 sobre o banco da Fase 1, com histórico e correção da tentativa anterior preservados.

## Fase 3 — validação

Os testes JUnit cobrem leitura de CSV e JSON, rejeição de formatos inválidos, conversão de questões da Quest API e conferência dos 30 gabaritos demonstrativos. A janela foi aberta no Windows com o banco existente migrado para v4; a prévia do CSV de exemplo foi conferida na interface. A chamada pública de preços da Quest API respondeu, mas ainda falta validar uma busca autenticada com uma chave real. As tentativas de demonstração existentes continuam preservadas. A limpeza dos simulados feitos para uso real será realizada somente quando o aplicativo estiver completo, conforme solicitado.

## Fase 4 — validação

Testes JUnit em bancos temporários cobrem as 11 semanas, seleção do simulado por assunto exato, edição persistida do cronograma, ciclos de revisão 1/7/30 dias, bloqueio de repetição no simulado normal e persistência, finalização e autoavaliação de estudos discursivos. A versão atual foi aberta no Windows sobre o banco existente, migrado para v5, mantendo os 2 simulados anteriores. As telas novas foram inspecionadas no segundo monitor, separadas do FiveM. A instância de teste foi fechada após a inspeção. Nenhum estudo discursivo de teste foi criado no banco pessoal; os fluxos de escrita foram exercitados somente em bancos temporários. Uma cópia pré-migração com SHA-256 idêntico ao original foi guardada na pasta local de dados.

## Fase 5 — validação

Os 18 testes em bancos temporários passaram: edição autoral antes de uso e bloqueio após uso, filtro de dificuldade, amostragem proporcional, exportação CSV/PDF, PDF discursivo longo e proteção contra sobrescrita. O executável portátil foi aberto sem Maven no segundo monitor; as telas de questões autorais, configuração de simulado, estudos discursivos e histórico foram conferidas visualmente. A busca autenticada da Quest API continua sem ensaio para não consumir créditos da conta. Ao concluir o pacote, as duas tentativas de demonstração e a revisão derivada delas foram zeradas em transação; questões, configurações, cronograma e estudos discursivos foram preservados. Uma cópia verificada anterior à limpeza está em `%LOCALAPPDATA%\JVSimulados\jv-simulados-antes-zerar-testes-20261101-223913.db`. O painel foi reaberto com zero simulados e 30 questões inéditas.

## Fase 6 — instalador Windows

Com o WiX Toolset disponível, `jpackage` gerou `dist\installer-v0.1.1\JVSimulados-0.1.1.exe` a partir do aplicativo portátil r1. O arquivo tem 125.244.416 bytes e SHA-256 `CA34A024C21B5F8D30E355D8AADC6C37A489EAC22A2305A7C0B9B63930C4708D`. O atalho local abriu o app no segundo monitor enquanto o FiveM ocupava o primeiro; o painel mostrou 73 dias até 17/01/2027 em 05/11/2026, zero simulados e 30 questões disponíveis. A instalação propriamente dita não foi executada durante o FiveM; por isso, o comportamento do assistente de instalação e dos atalhos criados por ele ainda precisa ser verificado quando o jogo não estiver em uso.

## Fase 7 — instalação e separação dos dados

Após a instalação da versão 0.1.1, foi constatado que o programa e o banco pessoal estavam na mesma pasta. O banco foi copiado com a API de backup do SQLite para `%LOCALAPPDATA%\JVSimuladosBackups\antes-da-correcao-do-instalador-20261105-065758.db`; a cópia passou no `PRAGMA integrity_check` e na comparação de contagens. O instalador 0.1.2 foi gerado com diretório próprio `JVSimuladosApp` e SHA-256 `2DBFDB049488A869519BD1B4677961CBFAE1F1513FCD8B1120986F604C2FFD61`. A atualização do MSI incorporado terminou com código 0 e registrou `Installation completed successfully`. O Windows informou a versão 0.1.2 e o novo caminho; o executável antigo foi removido, o atalho do instalador passou a apontar para o novo caminho e o banco preservou 30 questões, 132 blocos, configurações e zero simulados. A versão instalada foi aberta e conferida na segunda tela, com o FiveM na primeira. A interface do instalador EXE não foi testada; o MSI incorporado foi instalado sem interface para não cobrir o jogo.

Em Configurações, exporte e restaure backups SQLite dos estudos. A cópia exportada exclui a credencial. A restauração preserva a chave local e guarda uma cópia anterior na pasta de dados. Backups Android e Windows usam esquemas diferentes.

O simulado automático consulta todas as bancas da matéria, aplica dificuldade e pagina até 70 questões. A data da prova é configurável no painel. A correção online permite filtrar erros e buscar aulas por assunto.
