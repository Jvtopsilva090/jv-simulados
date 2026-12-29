## Android 0.5.62 / Windows 0.1.65 — beta

- Configuração pública do Supabase dedicado integrada.
- Estado do provedor Google consultado antes de oferecer login.
- Estudo local continua disponível sem conta.

## Android 0.5.61 / Windows 0.1.64 — beta

- Recuperação de correções Quest pendentes com metadados mínimos.
- Conta beta opcional com sessão individual protegida, login, recuperação e configuração do projeto dedicado.
- Nenhum serviço pago ou integração comercial ativado.

## Android 0.5.60 / Windows 0.1.63 — Quest API

- Filtros compatíveis com as rotas novas e antigas.
- Gabaritos consultados por ID na correção; custo incluído na estimativa.
- Removido filtro tem_anexos. Consulte docs/QUEST-API-2027-01.md.

## Android 0.5.59 / Windows 0.1.62 — beta de revisão

- A revisão mostra sessões Quest individualmente, com acesso direto à correção protegida.
- No Android, separa revisões locais de hoje e futuras e permite refazer antes do prazo.
- O filtro de erros distingue respostas em branco de erros e preserva questões marcadas.
- Sessões antigas sem detalhes recuperáveis mantêm o resumo e informam a limitação.

## Android 0.5.58 — beta de interface

- Barra superior compacta e menu de ações com rótulos acessíveis.
- Navegação com cores de seleção legíveis nos temas claro e escuro.
- Campos discursivos espaçados, enunciado integral e edição expansível.
- Autoavaliação com escala visível e pesos em seção expansível.

## Android 0.5.57 / Windows 0.1.61 — beta

- Bloqueia envio de questões Quest e importadas sem autorização de origem para IA externa, inclusive em lote e no histórico.
- Mantém revisão oficial, resultados e estudo offline. IA continua opcional para conteúdo autoral identificado.
- Restringe avaliação discursiva externa a origens reconhecidas e diferencia erros de conexão e autorização Quest.
- A assinatura Quest e a autorização do usuário não concedem licença para enviar questões a terceiros.

## Android 0.5.56 / Windows 0.1.60 — beta

- Finalização discursiva abre o resultado salvo, com avaliação Gemini opcional, critérios, nota estimada e resposta-modelo.
- Histórico Quest associa detalhes ao resumo quando há correspondência inequívoca e preserva sessões na troca de chave.
- Revisão objetiva permite explicações individuais e em lotes de até dez, com consentimento e reutilização local.
- Explicações de IA preservam o gabarito e sinalizam possíveis divergências. Sessões antigas sem detalhes permanecem como resumo.

## Android 0.5.52 / Windows 0.1.56

- Gabarito comentado local para confiabilidade e requisitos não funcionais. Questões desconhecidas indicam ausência de justificativa.

## Android 0.5.51 / Windows 0.1.55 — desenvolvimento

Pesquisa de aulas por conceitos, seleção paginada no Windows e filtro de dificuldade verificado. Testes com API simulada.

## Android 0.5.50 / Windows 0.1.54 — resultados e atualizações

- Correções recentes de simulados integrados em armazenamento protegido, com consulta condicionada à cota válida da Quest API.
- Resultados online passam a compor estatísticas e relatórios. Sessões antigas sem detalhes continuam disponíveis como resumo.
- Downloads de atualizações no aplicativo com verificação de tamanho e SHA-256, seguidos de instalação pelo sistema.
- Notificações acessíveis e relatórios CSV/PDF no Android e Windows.

## Android 0.5.49 / Windows 0.1.53 — prévia de plano pessoal

- Calendário da prova, seleção de meta diária e plano pessoal com distribuição semanal.
- Busca de matérias na Quest API, entrada manual e importação de lista de assuntos.
- Preservação do cronograma anterior e progresso local. Chaves permanecem no armazenamento seguro do dispositivo.

# Changelog — J.V. Simulados

## Android 0.5.54 e Windows 0.1.58

- Corrigida a busca de pré-releases com canal beta explícito e opção estável independente.
- Verificação consulta o catálogo público novamente, valida o arquivo da plataforma e informa falhas de acesso.


## Android 0.5.45 e Windows 0.1.49

- Atualizadas as bibliotecas Jackson e jsoup para versões com correções de segurança.
- Adicionado teste de resistência a injeção SQL no catálogo local.

## Android 0.5.44 e Windows 0.1.48

- Atualizações públicas sem token GitHub.
- Créditos, versão, termos e licenças disponíveis no aplicativo.
- Link para criação de chave individual no site da Quest API.
- Conteúdo externo fica na memória da sessão. Histórico local de pontuação é preservado.
- Revisão de segurança, documentação pública e planejamento comercial.

## Android 0.5.43 e Windows 0.1.47

- Aviso de atualização ao iniciar ou retornar ao aplicativo, com consulta à última release estável completa.
- Botão para abrir a release e configuração local de acesso ao repositório privado.
- Tokens GitHub ficam protegidos no dispositivo e são excluídos dos backups Windows.

## Android 0.5.42 e Windows 0.1.46

- Filtros de disciplinas específicas e compostas usam correspondências explícitas no banco local e na Quest API.
- Redes e Sistemas Operacionais consulta ambas as matérias oficiais e exclui Matemática e Raciocínio Lógico.
- Simulado semanal compara disciplina e assunto com normalização de acentos.

## Android 0.5.41 e Windows 0.1.45

- Correções recuperadas preservam marcações para revisão e explicações locais.

## Android 0.5.40 e Windows 0.1.44

- Simulado integrado combina questões elegíveis do banco local com a Quest API na mesma sessão.
- Correção, marcação, cronômetro e busca de aulas permanecem no fluxo de Simulado.
- Erros e marcações das questões locais integradas entram na revisão espaçada.

## Android 0.5.39 e Windows 0.1.42

- Android mantém o diálogo de chave aberto após falha de validação. Mensagem HTTP 402 esclarece consulta de cota recusada.

## Android 0.5.38 e Windows 0.1.41

- Seleção e aprovação em lote de questões pendentes conferidas, com confirmação e transação.

## Android 0.5.37

- Dashboard contabiliza o simulado Quest em andamento, respeitando o prazo e a virada do dia.

## Android 0.5.36

- Dashboard inclui simulados online na contagem e distribui o tempo diário entre dias de calendário.

## Android 0.5.35 e Windows 0.1.40

- Proteção adicional ao trocar a chave Quest. Falhas de gravação preservam os dados anteriores.

## Windows 0.1.39

- Empacotamento usa uma pasta exclusiva e verifica que o launcher contém somente a versão atual do aplicativo.

## Android 0.5.34 e Windows 0.1.38

- Quest API rejeita mídia embutida em enunciados, alternativas e textos associados quando não pode exibi-la.

## Android 0.5.33 e Windows 0.1.37

- Disponibilidade por assunto visível na configuração do simulado semanal.
- Android considera dificuldade e questões já usadas na contagem.

## Android 0.5.32

- Edição de questões autorais ainda não utilizadas, com alternativas configuráveis e proteção do histórico.

## Android 0.5.31 e Windows 0.1.36

- Windows registra questões marcadas sem resposta na revisão imediata, com migração do banco.
- Android registra o prazo limite ao recuperar um simulado expirado.

## Android 0.5.30

- Validação de alternativas antes de salvar respostas e preservação de marcações na revisão.
- Referência de origem visível na conferência de questões importadas.

## Android 0.5.29 e Windows 0.1.35

- Pacotes opcionais MMLU com 1.563 questões traduzidas, pendentes de conferência.
- Paginação da revisão e do banco para listas grandes.
- Diagnóstico de falhas da Quest API distingue bloqueios de rede e assinatura.


## Android 0.5.28 e Windows 0.1.32

- Correções online recentes protegidas e revisáveis após autenticação.
- Cronômetro visível no simulado online Android e atribuição de origem no Windows.


## Android 0.5.27 e Windows 0.1.31

- Recuperação protegida de simulados online após autenticação.



## Android 0.5.26 e Windows 0.1.30

- Correção da apresentação das alternativas POSCOMP e preservação da origem.



## Android 0.5.25 e Windows 0.1.29

- Pacote opcional POSCOMP com 130 questões para conferência. Consulte POSCOMP.md.



## Android 0.5.23 e Windows 0.1.27

- Validação da chave Quest API antes de substituir a credencial local.


## Android 0.5.22 e Windows 0.1.26

- A busca automática retoma o cursor por matéria, assunto e dificuldade para reduzir repetições entre simulados.

## Android 0.5.21 e Windows 0.1.25

- O simulado online Android mostra uma questão por vez, com navegação, marcação e confirmação de entrega.

## Android 0.5.20 e Windows 0.1.24

- Simulados online paginam até 70 questões com os mesmos filtros, respeitando a cota. O padrão passa a ser 30 questões em 60 minutos.

## Android 0.5.19 e Windows 0.1.23

- A dificuldade escolhida no simulado também é enviada à Quest API. Os níveis locais continuam disponíveis sem conexão.

## Android 0.5.18 e Windows 0.1.22

- Simulados automáticos consultam todas as bancas para a matéria selecionada. A busca manual continua aceitando banca específica.

## Android 0.5.17 e Windows 0.1.21

- A correção online permite filtrar erros e questões em branco e buscar aulas por assunto no YouTube enquanto a sessão está aberta.

## Android 0.5.16 e Windows 0.1.20

- Permite escolher e salvar a data da prova no dashboard. A contagem acompanha o calendário e mantém 17/01/2027 como valor inicial.
- O empacotamento Windows passa a obter a versão do Maven.

## Android 0.5.15 e Windows 0.1.19

- Validação do esquema antes de restaurar backups e testes de rejeição de arquivos incompatíveis.

## Android 0.5.10 e Windows 0.1.14

- Adiciona restauração de backups de estudo com validação e preservação da credencial local.

## Windows 0.1.13

- Adiciona exportação de backup SQLite sem a credencial da Quest API.

## Android 0.5.9

- Adiciona exportação manual do banco de estudos em SQLite.

## Android 0.5.8 e Windows 0.1.12

- Melhora a recuperação para o banco local quando a busca online falha.

## Android 0.5.7+13

- Adiciona seletor de tema claro e escuro com preferência salva localmente.

## Android 0.5.6+12 e Windows 0.1.11

- Exibe no histórico os resumos das sessões Quest API já registradas, com data, duração e acertos. O conteúdo das questões online permanece fora do banco local.

## Android 0.5.5+11 — ciclo atual

- Acrescenta filtro de dificuldade ao simulado local e mostra a quantidade elegível após os filtros de disciplina, semana, revisão e repetição.
- Acrescenta favoritos locais persistentes por migração aditiva do SQLite.
- Permite classificar questões autorais de 1 a 5 no cadastro e usar o nível no simulado local; teste cobre aprovação e filtro.
- Acrescenta meta diária ajustável com tempo de hoje, salva em `app_settings` por migração SQLite v6.
- Mantém a Quest API em modo automático somente quando o filtro de dificuldade está em “Todas”; questões online continuam temporárias em memória.
- Corrige o script de build para usar um JDK com compilador e padroniza o nome do APK.
- Prepara CI para testes Java, JavaScript e Flutter, análise estática, Android Lint e APK de teste.

## Android 0.5.4+10 e 0.5.3+9 — checkpoints anteriores

- Primeiro build com dificuldade local e favoritos; preservado em `dist` para comparação. A versão 0.5.4 fecha o cadastro de dificuldade.

## Windows 0.1.10 — ciclo atual

- Acrescenta favoritos locais persistentes com migração aditiva SQLite v7 e filtro na tela do banco.
- Acrescenta meta diária ajustável no painel, guardada em `settings` e calculada com simulados locais e blocos do dia.
- Registra só os totais e a duração de simulados online, sem conteúdo da Quest API, e soma esse tempo ao painel e à meta diária. Migração SQLite v8.
- Preserva simulados locais e online por matéria, revisão, cronograma, discursiva, exportações e interface com temas claro e escuro.
- Instalador e pacote portátil atualizados. O banco pessoal foi copiado antes da instalação e verificado após a migração; a chave protegida permaneceu cadastrada. Janela conferida no monitor 2.

## Windows 0.1.9, 0.1.8 e 0.1.7 — checkpoints anteriores

- Chave da Quest API protegida no perfil Windows; banco pessoal fora da pasta de instalação.

## Limites conhecidos

- Teste físico no Android e sincronização entre PC e celular pendentes.
- O banco local contém 30 questões autorais demonstrativas; ainda falta uma fonte autorizada para ampliação.
- Sessões online do PC e do Android guardam somente tempo e totais agregados, sem correção histórica das questões da API.
- Não há assinatura de produção nem remoto GitHub do projeto identificado; CI gera APK de teste, sem publicação automática.
- Revisão opcional por questão com Gemini, chave temporária e confirmação de envio.
- Gabarito comentado local e busca de aulas por conceitos quando disponíveis.
- Aviso de quantidade insuficiente no Android antes de iniciar.

## Android 0.5.53 / Windows 0.1.57

- Discursivas: geração opcional de exercícios autorais por IA, com disciplina, assunto, trecho autorizado, estilo, formato, quantidade e nível independentes.
- Banco de treino separado e revisão antes de salvar. Questões geradas não são oficiais.
- Correção didática Gemini com critérios de treino ou espelho fornecido, pontuação limitada por critério e feedback salvo separadamente.
- Integrações/APIs reúne chaves individuais Quest e Gemini. Gemini pode ser salvo em armazenamento seguro ou usado na sessão. Nenhum envio de questão ocorre no teste de conexão.
- Android preserva rascunho da tela discursiva. A API real depende de chave e autorização do usuário.
