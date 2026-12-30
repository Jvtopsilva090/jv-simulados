## Beta Android 0.5.62 / Windows 0.1.65 — Supabase dedicado

- URL e chave publicável do projeto dedicado configuradas nos clientes.
- Auth health e settings reais responderam HTTP 200. Email habilitado, Google desabilitado, cadastro público habilitado no serviço. O app não oferece cadastro.
- RLS, isolamento e limites testados em PostgreSQL local. Nenhuma migração ou função foi implantada no Supabase.
- 80 testes Flutter, 51 Maven e 6 testes de backend passaram. APK e instalador compilados. Certificado Android compatível com a beta anterior.
- Login real, e-mail, Google e testes físicos permanecem pendentes. Nenhuma conta criada ou cobrança ativada.

## Beta Android 0.5.61 / Windows 0.1.64 — login e correções pendentes

- Preservação de IDs e respostas de sessões Quest pendentes, sem enunciados externos. Retentativa consulta gabaritos oficiais. Sessões antigas sem metadados não podem ser reconstruídas.
- Conta beta opcional com configuração de URL/chave publicável, autenticação, renovação de sessão e recuperação. Sessão protegida no dispositivo.
- 79 testes Flutter, 50 Maven e 6 testes de backend simulado passaram. Flutter analyze e sintaxe JS verificados.
- APK e instalador Windows compilados; certificado Android igual ao da beta anterior.
- Painel Supabase inacessível pela ferramenta de navegador nesta execução. Projeto dedicado, capacidade, Google OAuth, envio de e-mail e login real continuam sem verificação. Nenhuma alteração em produção.
- Próximo passo: confirmar projeto dedicado, configurar Auth e redirecionamentos, testar em ambiente autorizado e validar nos dispositivos reais.

## Beta 0.5.60 / 0.1.63 — Quest API

- Flutter analyze e 74 testes Flutter passaram. Maven e testes JS passaram.
- Instalador Windows e APK compilados. APK verificado com certificado debug anterior.
- Testes simulados, sem consumir créditos reais. Validação após 03/01 e em dispositivos reais pendente.
- Correção pendente mantém sessão aberta; conteúdo externo não é salvo no rascunho.

## Beta Android 0.5.59 / Windows 0.1.62 — revisão

- Revisão integrada ao histórico de sessões Quest, com abertura por sessão.
- Teste de persistência de erros e marcações em banco temporário após reabertura.
- Flutter analyze/test, Maven test e verificação de sintaxe JavaScript executados.
- APK assinado com o certificado de debug compatível com a beta anterior; instalador Windows gerado.
- Capturas de widgets Flutter com dados de demonstração. Teste físico no POCO e Windows do trabalho pendente.
- Nenhuma chamada real à Quest ou Gemini. Detalhes antigos dependem de snapshot autorizado e assinatura válida.

## Android 0.5.58 — interface mobile

- Melhorias na navegação, campos de geração e estudo discursivo.
- 71 testes Flutter passaram, incluindo 12 combinações 360/390/412 dp, fontes 1,3 e 2,0 e temas claro/escuro.
- APK 0.5.58 compilado e verificado com certificado igual ao da beta anterior. Windows 0.1.61 reutilizado sem alterações.
- Capturas produzidas por teste de widget usando banco temporário de demonstração.
- Windows não compartilha estes componentes Flutter. Teste físico no POCO pendente.
- Integrações e bloqueio de envio Quest preservados.

## Beta 0.5.57 / Windows 0.1.61 — privacidade

- Política de origem fail-closed para revisão externa. Quest e importações permanecem disponíveis para revisão local/oficial.
- Termos consultados: https://quest.api.br/termos e https://aistudio.google.com/docs/terms#data-use-unpaid .
- A licença específica para processamento de questões Quest por terceiros segue pendente. Consentimento individual não substitui licença.
- Flutter analyze e 58 testes Flutter passaram. Maven passou com 48 testes, Node validou sintaxe e 7 testes Python passaram.
- APK 0.5.57 compilado e verificado com apksigner. Certificado igual ao APK 0.5.56. Windows 0.1.61 empacotado com jpackage.
- Testes automatizados usam dados sintéticos e transporte simulado. Nenhuma API real foi acionada.
- Pendência: validar instalação e atualização em aparelhos reais após distribuição.

## Beta Android 0.5.56 / Windows 0.1.60

- Corrigida associação entre resumo e detalhes de sessões Quest no Windows. A versão anterior comparava um identificador temporal em formatos diferentes. Resumos sem detalhes preservados não podem ser reconstruídos.
- Troca de chave preserva os registros protegidos. Cabeçalho X-API-Key confirmado na documentação Quest API.
- Finalização discursiva mantém a tentativa e oferece avaliação Gemini opcional. Revisão objetiva individual e em lotes reutiliza explicações protegidas.
- Flutter analyze e 57 testes passaram. Maven executou 47 testes com sucesso. Node e 7 testes Python passaram.
- Gemini e Quest API reais não foram acionados. Testes físicos no Windows e Android permanecem pendentes.

## Ciclo Android 0.5.50 / Windows 0.1.54

- Resultados online e revisão recente integrados ao histórico. Sessões antigas que gravaram somente o resumo não permitem recuperar as perguntas.
- Atualizador baixa a release estável do GitHub e verifica SHA-256 antes de abrir o instalador.
- Quest API exige assinatura válida para consultar as correções protegidas. Explicações usam o texto fornecido pela fonte quando disponível. Na ausência dele, o app informa o gabarito e a limitação.
- Pendências: teste de instalação/atualização em aparelho e Windows reais, publicação após validação e confirmação de assinatura Android compatível.

# J.V. Simulados — estado do desenvolvimento

## Android 0.5.45 / Windows 0.1.49

- Corrigidos alertas de dependências com Jackson 2.21.10 e jsoup 1.23.2.
- Flutter analyze e 44 testes passaram. Maven 38 testes e JavaScript passaram, incluindo teste de injeção SQL.
- APK e instalador Windows compilados. Assinatura Android debug verificada.
- APK SHA-256 DE67F7D68985893B094C4A2E8E503F094C008FDBB906B865FCB73540724D09A5.
- Windows SHA-256 AB6AF2B9B365A75475AD65B5F4A723E4143CBE19D45F6C51D92499F826678121.
- Release prevista [v0.5.45-pc0.1.49](https://github.com/Jvtopsilva090/jv-simulados/releases/tag/v0.5.45-pc0.1.49).

## Android 0.5.44 / Windows 0.1.48

- Preparada publicação pública com atualizações sem token, créditos e termos nos aplicativos.
- Auditoria Gitleaks do histórico Git sem segredos detectados. Verificação de padrões em APKs e instaladores não encontrou credenciais conhecidas. Uma ocorrência em biblioteca Java correspondeu a uma configuração TLS.
- Testes locais Flutter, Android Lint, Maven e JavaScript executados. Assinatura Android verificada.
- A revisão de segurança inclui validação de entradas, escape da interface, restrição de navegação e bloqueio de redirecionamento nas requisições autenticadas. Testes de invasão externos abrangentes permanecem pendentes.
- Releases e histórico de código preservados. Monetização e contas remotas dependem de projeto e autorização contratual da Quest API.

## Android 0.5.43 / Windows 0.1.47

- Aviso de atualização integrado às duas plataformas. Consulta a última release estável com ambos os instaladores.
- Repositório privado exige token GitHub de leitura para consulta automática. Acesso protegido localmente.
- Flutter analyze, 44 testes, Android Lint, Maven e testes JavaScript passaram. APK e instalador Windows compilados. Assinatura APK verificada e compatível com 0.5.42.
- APK SHA-256 08062F2CDF18E7A3E50A04654554C325B2CF66E7743372506CD93D5667B15E22. Windows SHA-256 A77DD10FD9B445E4AD834202BC2C75A9211B737B81D772B63659CB95299763F1.
- Release [v0.5.43-pc0.1.47](https://github.com/Jvtopsilva090/jv-simulados/releases/tag/v0.5.43-pc0.1.47). Consulta com token do usuário e instalação no telefone ainda precisam de validação no dispositivo.

## Android 0.5.42 / Windows 0.1.46

- Corrigido o filtro de matérias específicas e compostas no banco local e na Quest API.
- Flutter analyze e 43 testes passaram. Maven e JavaScript passaram. APK e instalador compilados. Validação com a conta Quest do usuário pendente.
- APK SHA-256 041D3D55DC710C5A5BF00A1928E2267744137E1EB8021955D088F56F0A4AA8CB. Windows SHA-256 13CA755D4C12E02BFEF64881DC29F76B13E0DCA5933D78AE639D88CD3F32AB83.
- Release [v0.5.42-pc0.1.46](https://github.com/Jvtopsilva090/jv-simulados/releases/tag/v0.5.42-pc0.1.46).

## Android 0.5.41 / Windows 0.1.45

- Histórico integrado preserva marcações e explicações locais na correção.
- Flutter analyze e 40 testes passaram. Maven, JavaScript e Android Lint passaram. APK e instalador compilados e assinatura verificada.
- APK SHA-256 A7E7467111B53612CF9BA71A8092AC99485E79B665A52E58DC867A8D921B565C. Windows SHA-256 FFD45018691D8CBAD0B7A8EAFA1A05AAAC104DBDA2394BF5DC743411064488CC.
- Release [v0.5.41-pc0.1.45](https://github.com/Jvtopsilva090/jv-simulados/releases/tag/v0.5.41-pc0.1.45). Teste com a conta e o telefone do usuário pendente.

## Android 0.5.40 / Windows 0.1.44

- Simulado integrado combina questões locais elegíveis com a Quest API. Erros locais e marcações entram na revisão.
- Flutter analyze e 38 testes passaram. Maven e teste JavaScript passaram. APK e instalador Windows compilados. Assinatura de desenvolvimento do APK verificada.
- APK SHA-256 74C3EE70592430F9A46B098CD4644E1E87B0B288BDFB928935A3D32DBF2537B8. Windows SHA-256 74C9CEDB40ACD8D6156506343AC4934188CFE829C14CEFE278E8B491966864BD.
- Release [v0.5.40-pc0.1.44](https://github.com/Jvtopsilva090/jv-simulados/releases/tag/v0.5.40-pc0.1.44). Teste com a conta e o telefone do usuário pendente.

## Android 0.5.39 / Windows 0.1.42

- Corrigido o fluxo de validação da chave no Android para permitir nova tentativa no mesmo diálogo. O app preserva a chave anterior em caso de rejeição.
- HTTP 402 na consulta de cota é retornado pelo serviço. Verificar assinatura e créditos no painel Quest. A documentação de quota associa 402 à assinatura ausente ou vencida, enquanto a documentação de buscas também menciona cota esgotada.
- Flutter analyze, 37 testes, Android Lint e Maven passaram. APK e instalador Windows compilados. Validação com a conta do usuário pendente.
- APK SHA-256 C2AD1D4B8448B523634E8F6D10B11B35CA096F4B057EB51A317F00395575A015. Windows SHA-256 010F73532FF5760F53E350FB2B2FFFBC90385236B054054F22864D34F9152C4F.
- Instalação e abertura do APK 0.5.38 aprovadas em emuladores API 29 e 35 no GitHub Actions. Isso não valida o aparelho físico.

## Auditoria de instalação Android

- 43 APKs arquivados e o 0.5.38 passaram na verificação de assinatura e alinhamento de 16 KB. Os 42 APKs da Release de arquivo têm SHA-256 idêntico ao manifesto local.
- Todos os 43 arquivados compartilham identificador e certificado. O 0.5.38 inclui arm64-v8a, armeabi-v7a e x86_64 e exige Android 7 ou superior.
- O erro no aparelho permanece sem causa confirmada. Nenhum dispositivo foi detectado pelo ADB. Solicitar modelo, versão Android e código de falha do gerenciador de pacotes antes de atribuir uma causa.
- A rotina `tools/audit_apks.py` verifica estrutura ZIP, assinatura, alinhamento e hash sem instalar os arquivos.
- GitHub Actions da tag 0.5.38/0.1.41 concluiu com sucesso nas etapas de compilação e publicação.

## Android 0.5.38 / Windows 0.1.41

- Aprovação em lote de questões selecionadas após conferência humana. Gabaritos divergentes devem ser corrigidos individualmente.
- Flutter analyze, 37 testes, Android Lint, Maven e teste JavaScript passaram. APK assinado para desenvolvimento e instalador Windows compilados.
- Downloads/Simulados-v0.5.38.apk SHA-256 8FF9413DA72A5A4F36BB52403F9A13BAF26567427AF00086F0302B0A1791C89A.
- Downloads/JVSimulados-0.1.41.exe SHA-256 594682516AAF807FE9E0AD2790745FE4A436C17D960CB4B2783118738354A952.
- Instalação física e validação com nova chave Quest pendentes. A captura recebida mostrava APK 0.5.9; assinatura local comparada à atual e compatível.

## Android 0.5.37

- Tempo de simulado Quest em andamento incluído no dashboard.
- Flutter analyze e 36 testes passaram. APK compilado e assinatura de desenvolvimento verificada.
- Downloads/Simulados-v0.5.37.apk SHA-256 DBE1A55953F1C32CFDB164D724F02DA3E43DA8A6C6C0B8F383B93DD93BFF3D91.
- Android Lint passou após corrigir o escape de caminhos locais e executar novamente sem cache. Teste físico e chave Quest válida pendentes.

## Android 0.5.36

- Corrigida a contagem de simulados online no dashboard e a divisão de tempo na virada do dia.
- Banco migrado para versão 7 com preservação de sessões anteriores. Backup aceita a nova versão.
- Flutter analyze, 35 testes e Android Lint passaram. APK assinado para desenvolvimento e verificado.
- APK Downloads/Simulados-v0.5.36.apk SHA-256 E761862EBCDB608F21FDC668A5CCE17B98CBC3D5BFFD3F9A0EA5C257B0A1E35A.
- Windows permanece em 0.1.40. Teste físico e publicação remota pendentes.

## Android 0.5.35 / Windows 0.1.40

- Troca de chave Quest protegida contra falhas de gravação. No Windows, a troca e a limpeza de sessões antigas são transacionais.
- Flutter analyze, 33 testes Flutter, Android Lint, Maven e JavaScript passaram.
- APK Downloads/Simulados-v0.5.35.apk SHA-256 3263CF9BA26D6568EE93709ED2B6BB78485592132F656BA84971E964BE7992A9, assinatura de desenvolvimento verificada.
- Instalador Downloads/JVSimulados-0.1.40.exe SHA-256 7993FBAAF173E94CBAEDDD66300EA71B0D11191B80BB85DDC33D1B34B966680D.
- Windows instalado após backup íntegro com chave presente. Quest autenticada ainda depende de uma chave válida.

## Windows 0.1.39

- Corrigida a reutilização da pasta de entrada do jpackage. O pacote novo contém um único JAR do aplicativo.
- Maven e JavaScript passaram. Instalador criado e instalado após backup íntegro com chave presente. Launcher aponta para 0.1.39.
- Instalador Downloads/JVSimulados-0.1.39.exe SHA-256 B896191706BE99D1274A9ADCCC977CF9801C8413BB59590B2B4B20BB38924728.
- Site Quest e documentação responderam HTTP 200 nesta máquina. /quota sem chave respondeu 401. A chave salva havia retornado 401 na consulta autenticada.

## Android 0.5.34 / Windows 0.1.38

- Validação de mídia embutida na Quest API adicionada às duas plataformas.
- Flutter analyze, 32 testes Flutter, Maven, JavaScript e Android Lint passaram.
- APK Downloads/Simulados-v0.5.34.apk SHA-256 DDB85E341F1D1F2C350D415F3209C4CF95DBA2C3F815675057CBA5C36D6EED87.
- Instalador Downloads/JVSimulados-0.1.38.exe SHA-256 E32EE7EA836057FE99BBDD479F328BEB977050875ABFB5A16C65C406CC0BE9D0.
- Consulta real de cota retornou HTTP 401 para a credencial Windows. A credencial foi preservada. É necessário atualizar a chave no painel Quest. Busca paga não realizada.
- Publicação remota e teste em celular físico seguem pendentes.

## Android 0.5.33 / Windows 0.1.37

- Simulado semanal mostra disponibilidade por assunto no Android e Windows. No PC, a lista detalhada é anterior aos filtros.
- Flutter analyze, 32 testes Flutter, Android Lint, Maven e JavaScript passaram.
- APK Downloads/Simulados-v0.5.33.apk SHA-256 467A752B5EF345AD4FDD81252A5EFD7E74467D0B028807C5162BEC4F22F7805D, assinatura de desenvolvimento verificada.
- Instalador Downloads/JVSimulados-0.1.37.exe SHA-256 373B576213E086032AA4797DE821B324E231746DC3B5400299DC9390266A121C.
- Windows instalado após backup íntegro com chave presente. Teste em celular físico e publicação remota continuam pendentes.

## Android 0.5.32 / Windows 0.1.36

- Android permite editar questões autorais antes de utilizá-las, com 2 a 10 alternativas. Edições retornam para conferência e duplicatas são rejeitadas.
- Flutter analyze, 31 testes Flutter e Android Lint passaram. APK assinado para desenvolvimento e verificado com apksigner.
- APK Downloads/Simulados-v0.5.32.apk SHA-256 E4E9B2AE19D301ED466C4B04FFB28A5318EA843FFC38743CF6E02E89EF85C18E.
- Windows permanece em 0.1.36. Workflows de publicação melhorados localmente, ainda sem execução remota.

## Automação de publicação

- Verificação local de versões e tags pareadas adicionada aos workflows. Tags incompatíveis interrompem o build.
- Gradle wrapper executável no Linux e finais de linha compatíveis configurados.
- Sem credenciais de assinatura, o workflow gera APK debug e identifica a modalidade. Configurações parciais falham.
- Dois testes Python e teste JavaScript passaram. Execução remota dos workflows e publicação ainda dependem do repositório correto.

## Android 0.5.31 / Windows 0.1.36

- Corrigida a revisão Windows de questões marcadas sem resposta. Migração SQLite preserva a fila existente.
- Android registra o horário limite ao recuperar um simulado expirado.
- Flutter analyze, 30 testes Flutter, 29 testes Maven e Android Lint passaram.
- APK Downloads/Simulados-v0.5.31.apk SHA-256 55FA42870746BA29EF07C85C2D3BBA76C140754E5885E11A72D25D904613FE2D, assinatura de desenvolvimento verificada.
- Instalador Downloads/JVSimulados-0.1.36.exe SHA-256 AC3D2A544C78C5D95208873B1CDA65F9D4B04B396E8A87737BC173DCF8FD3083.
- Windows instalado e aberto após backup íntegro. Banco migrado para versão 9, chave presente.
- Busca Quest autenticada, teste em celular físico e publicação GitHub continuam pendentes.

## Android 0.5.30 / Windows 0.1.35

- Android valida limites das alternativas e a associação da questão antes de salvar. Marcações em revisão são preservadas e a referência de origem aparece na conferência.
- Flutter analyze e 29 testes passaram. APK release compilado e verificado com apksigner, assinatura de desenvolvimento.
- Android Lint passou após corrigir o formato dos caminhos locais do SDK no Windows. Há avisos sobre ícones e recursos Android.
- APK Downloads/Simulados-v0.5.30.apk SHA-256 F992854B508777B398D498D9CB2A6E7C0A98EEE720051C3A2E4D7AEDB3E50DFE.
- Windows permanece em 0.1.35 sem alterações neste ciclo. A busca autenticada na Quest API, o teste em celular físico e a publicação no repositório correto continuam pendentes.

## Android 0.5.29 / Windows 0.1.35

- Dois pacotes MMLU opcionais com 1.563 questões traduzidas automaticamente. Revisão humana obrigatória. Consulte MMLU.md.
- Testes Flutter (29), Maven (28), JavaScript e Android Lint passaram. APK verificado com assinatura de desenvolvimento.
- Downloads/Simulados-v0.5.29.apk SHA-256 4B2E292CF88E7DECC967B3B911C0A7B0370C3D2392CB3681D33A2C90DE745079.
- Downloads/JVSimulados-0.1.35.exe SHA-256 BC954D870668233C48B71EDB8280E4E04DD8A7D3FCA02F29EA606B684E0BD39F.
- Windows instalado após backup íntegro com chave preservada.
- Consulta real /quota recebeu HTTP 403 de texto do Cloudflare, inclusive a página pública também recebeu 403 neste ambiente. Autenticação e busca real seguem sem validação. Sem teste em celular físico.
- O repositório privado provasapp contém outro projeto Spring de 2025. Nenhum remoto correspondente identificado. Publicação e execução de Actions seguem pendentes.

## Android 0.5.28 / Windows 0.1.32

- Histórico de erros online com até 10 correções protegidas por até 30 dias. Consulta exige autenticação Quest válida. Trocar ou remover a chave limpa as cópias protegidas.
- Cronômetro visível no simulado online Android e atribuição de fontes no Windows.
- Flutter analyze e 27 testes passaram, assim como Maven, JavaScript e Lint Android. APK verificado com apksigner, assinatura de desenvolvimento.
- APK Downloads/Simulados-v0.5.28.apk SHA-256 80542AFCAB6D9B388BACF4536B2CB83DCCAF7043DD1038D3CBB64AA17388CF99.
- Windows Downloads/JVSimulados-0.1.32.exe SHA-256 781059B06B6553A6A1C3A56FA1D2B2B15B9908D12B0EE5B1B5C8C2441680DEB5. Instalado após backup íntegro com chave presente.
- Testes em celular físico, busca autenticada real e publicação GitHub seguem pendentes. Nenhum repositório remoto do projeto foi identificado.


## Android 0.5.27 / Windows 0.1.31

- Simulados online em andamento preservam respostas e marcações em armazenamento protegido. A recuperação consulta a cota antes de exibir questões.
- Descartar, concluir ou trocar a chave remove o progresso protegido. Backups Windows excluem o rascunho.
- Flutter analyze e 26 testes, 25 testes Java, JavaScript e Lint do módulo Android passaram. Recuperação Android testada com API simulada.
- APK Downloads/Simulados-v0.5.27.apk SHA-256 C5DE2513EFC63407A25944CA49BD111952262E88FA15C89A7AB604608A7BF3FA.
- Windows Downloads/JVSimulados-0.1.31.exe SHA-256 0641B2C7A3AA1783781575911F4B888364476973BE9BFE59DA0ACC547914A621.
- Windows instalado após backup íntegro e verificação de presença da chave. Testes em celular físico e publicação GitHub pendentes.


## Android 0.5.26 / Windows 0.1.30

- Removidos marcadores duplicados das alternativas POSCOMP. Comentário de origem preservado na importação Windows e origem visível na revisão Android.
- Flutter analyze e 24 testes passaram, assim como Maven e JavaScript. APK assinado para desenvolvimento e verificado. Windows instalado após backup íntegro.
- APK Downloads/Simulados-v0.5.26.apk SHA-256 9E8CBE671CF7D7BB416F939F08FB188D1C40C392DBE50F44485E67B06261DD72.
- Windows Downloads/JVSimulados-0.1.30.exe SHA-256 AACCF783819E663544A7A36EB8BD0A8524F26F2F421D21503B2A01643D47B14F.
- Publicação remota, validação da API autenticada e teste em celular físico continuam pendentes.


## Android 0.5.25 / Windows 0.1.29

- Pacote opcional POSCOMP com 130 questões de texto, atribuição CC BY 4.0 e revisão individual antes do uso. Veja POSCOMP.md.
- Flutter analyze, 24 testes, Maven, JavaScript e Lint do módulo Android passaram. APK verificado e Windows instalado após backup íntegro com credencial preservada.
- APK Downloads/Simulados-v0.5.25.apk SHA-256 4F6E1739E51CEBFC4DF617A30B6B2F343F3EC003C2C1D3F2462D6654FF8EBD89.
- Windows Downloads/JVSimulados-0.1.29.exe SHA-256 AE6E693740537C3082ED7629F063462EBFC738A2CBFFEA4BE295028049B2B486.
- Assinatura Android de desenvolvimento. Teste em aparelho, autenticação Quest válida e publicação no GitHub seguem pendentes.


## Android 0.5.23 / Windows 0.1.27

- A nova chave Quest API é validada pela cota antes de substituir a credencial local. Falhas de autenticação ou rede preservam a chave anterior.
- Flutter analyze e 23 testes passaram. Android Lint do módulo app passou. Maven e testes JavaScript passaram. APK verificado com apksigner.
- O instalador Windows foi instalado após backup SQLite íntegro. A primeira tentativa falhou porque o aplicativo estava aberto; a segunda concluiu após o fechamento.
- APK em Downloads/Simulados-v0.5.23.apk, SHA-256 4E15C8649AD95C5604CDBAF31240A560898A057B4EFABF751BEB44806C84CDE1.
- Instalador em Downloads/JVSimulados-0.1.27.exe, SHA-256 0560C112CE5F3B34698A4270D58D543E1F76A5649E93523E000BADFE58E68C3D.
- APK com assinatura de desenvolvimento. Teste em aparelho físico pendente. A credencial anteriormente testada retornou HTTP 401. Integração autenticada com busca paga ainda pendente de chave válida.
- GitHub sem repositório do projeto identificado. Workflows preparados localmente, ainda sem execução remota ou Release publicada. Publicação requer identificar o repositório e configurar assinatura Android.


## Android 0.5.22 / Windows 0.1.26

- Cursores da Quest API são preservados por filtros para continuar buscas posteriores. Enunciados permanecem em memória.
- Flutter analyze e 21 testes passaram, incluindo retomada simulada. Maven e JavaScript passaram. APK verificado e Windows instalado após backup íntegro.
- APK `Downloads/Simulados-v0.5.22.apk` SHA-256 `408CB90771C15C2520BD752683DE9B9F86EDC4592657EA4969D7F9CAB383D1E7`.
- Windows `Downloads/JVSimulados-0.1.26.exe` SHA-256 `19E2706C04DF832C1FE24B443312EB513AB6120C57E1C517490AD57AD0215E6F`.

## Android 0.5.21 / Windows 0.1.25

- Navegação por questão, marcação e confirmação de entrega no simulado online Android.
- Flutter analyze e 21 testes passaram. Maven e JavaScript passaram. APK verificado. Windows instalado após backup íntegro.
- APK `Downloads/Simulados-v0.5.21.apk` SHA-256 `E7CC43EBC13EB1F5E5996F2F77B549189BFB47DE8505A1258C711948C73618A2`.
- Windows `Downloads/JVSimulados-0.1.25.exe` SHA-256 `595F954512B2DEC3CA477451D7A54962C8ACF7DB4E30B276B2F0A54F6588D401`.
- Pendem credencial Quest válida, dispositivo Android e repositório GitHub identificado.

## Android 0.5.20 / Windows 0.1.24

- Busca online paginada para até 70 questões. Padrão de treino de 30 questões em 60 minutos.
- Flutter analyze e 21 testes passaram, incluindo paginação simulada. Maven e teste JavaScript passaram.
- APK `Downloads/Simulados-v0.5.20.apk` SHA-256 `2CDDFD493E53CDC9BF817D643459B3F01A075FA9EE137DF2080116FB00D4E187`.
- Windows `Downloads/JVSimulados-0.1.24.exe` SHA-256 `C7237B51F2211253DC1FC3030564E9AE3EEB64014E2F14728A4676DFB9777169`.
- APK verificado e Windows instalado após backup íntegro. Integração autenticada ainda requer chave válida.

## Android 0.5.19 / Windows 0.1.23

- O filtro de dificuldade agora é aplicado também à busca online nas duas plataformas.
- Flutter analyze, 20 testes Flutter, Maven e teste JavaScript passaram. Os testes usam respostas simuladas para a API.
- APK `Downloads/Simulados-v0.5.19.apk` SHA-256 `D392847B038A769CBC9CC21A6011CB236CA03C060301530A0D0939F0A49E5708`.
- Windows `Downloads/JVSimulados-0.1.23.exe` SHA-256 `B7D70A1DB954813B79AA3482D045BCAD308078470AF3B81E67CEAC7563BE1B6F`.
- APK verificado e Windows instalado após backup íntegro.

## Android 0.5.18 / Windows 0.1.22

- Busca automática ampliada para todas as bancas, mantendo a disciplina e o assunto selecionados.
- Flutter analyze, 20 testes Flutter, Maven e teste JavaScript passaram. O teste automatizado confirma ausência do filtro de banca no simulado automático.
- APK `Downloads/Simulados-v0.5.18.apk` SHA-256 `7C3446B54E3FEAB376F3DE46C38D5F25698AD9CF4A24E0FB2E33536138C6D6BC`.
- Windows `Downloads/JVSimulados-0.1.22.exe` SHA-256 `F70AF1C92985158E4F431844246795DA13E9A7036E71417EB719E6DCFDC49111`.
- APK passou na verificação de assinatura. Windows instalado após backup íntegro. A autenticação real continua dependente de chave válida.

## Android 0.5.17 / Windows 0.1.21

- Correção online ganhou filtro de erros e questões em branco, com busca de aulas por assunto. O conteúdo permanece apenas na sessão.
- Flutter analyze e 20 testes passaram. Maven e teste JavaScript passaram, inclusive filtro da correção online. APK verificado por apksigner.
- APK em `Downloads/Simulados-v0.5.17.apk` SHA-256 `11FBBC6C1DDF18BCFC5FCC4C17EBF2C4ED56E42644F847109FD845911DEA4796`.
- Instalador em `Downloads/JVSimulados-0.1.21.exe` SHA-256 `0653427709F17FE6EE21561C594DE426E1167B85B56AF0E5295CB4E9E9DFA8CD`.
- Windows instalado após backup íntegro; banco e credencial preservados. Teste online real aguarda chave válida e teste Android aguarda dispositivo.

## Android 0.5.16 / Windows 0.1.20

- Data da prova configurável e persistida nas duas plataformas. O padrão permanece 17/01/2027.
- Flutter analyze e 20 testes passaram. Maven passou com 22 testes e o teste JavaScript passou. Lint do módulo Android passou após corrigir a configuração local de caminhos.
- APK e instalador gerados e copiados para Downloads. O APK passou na verificação de assinatura e usa a assinatura de desenvolvimento existente.
- APK `Downloads/Simulados-v0.5.16.apk` SHA-256 `3159CCF230EC4B2EC23BD3D8643E4722F846653D3339E555228AE16232DD6511`.
- Windows `Downloads/JVSimulados-0.1.20.exe` SHA-256 `3FC020E9B689CFA922FA733140CD6F6B3206B9AAB7A3B7715C0FF91AFA06F7AD`.
- Windows 0.1.20 instalado com código 0 e executável idêntico ao pacote. Janela aberta no monitor 2. Banco pessoal íntegro e credencial presente após instalação. Backup anterior à instalação em AppData Local, com sufixo `before-0.1.20-20261219-060829.db`.
- A autenticação real retornou 401 para a chave armazenada e para a chave fornecida anteriormente. Nenhuma questão foi solicitada. É necessária uma chave válida no painel Quest API.
- Pendentes o teste em celular, a identificação do repositório existente e a publicação da Release. O Lint agregado ainda apresenta erros no plugin de armazenamento seguro.
## Verificação de integração e Lint

- Lint do módulo Android `:app:lintRelease` passou com execução completa. A configuração local do Gradle foi corrigida para escapar os caminhos Windows.
- A consulta real de cota com a credencial protegida do PC retornou HTTP 401. A chave anteriormente fornecida também retornou 401. Nenhuma questão foi solicitada e nenhum crédito de questões foi consumido nesse teste.
- A documentação da Quest API confirma o cabeçalho X-API-Key e informa que HTTP 401 indica chave inválida ou revogada. É necessário gerar ou conferir uma chave válida no painel e salvá-la nas configurações de cada dispositivo.
- Os pacotes 0.5.15 e 0.1.19 tiveram seus hashes conferidos. Nenhum dispositivo Android estava conectado. O repositório GitHub do projeto ainda não foi identificado.


- Acrescentados testes de rejeição de bancos SQLite com esquema incompatível. Flutter repository_flow_test e os dois testes Java de BackupTest passaram. Dados e credencial do banco de teste permaneceram presentes.

## Android 0.5.15 / Windows 0.1.19

- Restauração verifica colunas do esquema antes de substituir dados.
- Testes Flutter e Java passaram. APK verificado e Windows instalado.
- SHA-256 Android `7397AACA2ADE4D7C6AFA779729C514D486398E9337022816C2A78C9F20F685F9`. Windows `DD83472E2960E63723C16BA289A437DF09E829FF11C644097BEBABA4CA3B59D1`.

## Android 0.5.14 / Windows 0.1.18

- Validação dos campos de disciplina e assunto nas questões recebidas da API. 20 testes Flutter e teste JavaScript passaram. Pacotes gerados e Windows instalado.
- SHA-256 Android `C745A90111E1A0F4B621810F6A62D4A4E09A0ED2B6D68B926BA345B4878E70BE`. Windows `0E0712D515221D769589E68E27956589569D188C703F8FDB972CAA4A76D8D137`.

## Android 0.5.13 / Windows 0.1.17

- O simulado semanal online exige correspondência dos assuntos do cronograma. Quando não encontra, oferece o banco local.
- Análise e 19 testes Flutter, testes Java e JavaScript passaram. APK verificado e instalador Windows gerado e instalado.
- SHA-256 Android `F9A48BC0487B76F9B67B0FCE71B2D112CC7527D187E0CDCB9BF64C238543A65E`. Windows `3DD46BDEA7DC3BF42889B5A4F3AE09181880573EA787813BB53728DBBD2006DB`.

## Android 0.5.12 / Windows 0.1.16

- A interface permite recuperar a última cópia anterior à restauração. Flutter e Maven passaram. APK verificado e Windows instalado.
- SHA-256 Android `4CDF434914709B52E9946D83C65DCB6DEFFD0DC805CD244CBD724962703CE435`. Windows `47AA8542C1B6C4F2E04341EB7E8D368A3990F01FBD5E5DC30E17E62AA345AEA7`.
- Lint agregado continua falhando no plugin flutter_secure_storage 11.2.0 com MissingPermission e NewApi. O módulo do aplicativo foi validado separadamente em ciclo anterior.

## Android 0.5.11 e Windows 0.1.15

- A restauração mantém uma cópia adicional do banco anterior na pasta de dados local.
- 19 testes Flutter e 21 Java passaram. APK assinado e verificado. Instalador Windows gerado e instalado.
- SHA-256 Android `5FF078F82C38D370129D2B4A8CB1DEDC658FAF70CF6797C4FAC5EEA1E7BAEEFD`. Windows `6550126235C6AB67A2ADADD46038C9E11D557BEA220D091A9F998ED70574B8C4`.

## Restauração Android 0.5.10 e Windows 0.1.14

- Implementada restauração de backups com verificação SQLite e recuperação do banco anterior em caso de falha. Android mantém a chave no armazenamento seguro. Windows preserva a credencial DPAPI local.
- Testes Flutter e Maven passaram. Restauração Android verificada com banco temporário. Windows compilado e instalado com backup prévio, integridade ok e chave presente.
- SHA-256 APK `704B12507379492F9F2E14D0EBAB925FBA93036A98B98DF9915BD4BE7D8FAA81`. Instalador `75B8871958272819BF126D6FD4FC9B07834C9A6F9699803E75B216F35B7DB682`.
- Validação física Android e publicação GitHub continuam pendentes.

## Backup Windows 0.1.13

- Exportação manual SQLite com remoção da credencial na cópia. Teste verificou integridade, histórico e ausência da chave na cópia, com a chave preservada na origem. Maven passou com 21 testes.
- Instalador gerado e instalado após backup verificado. Banco íntegro e chave DPAPI presente. SHA-256 `AF2C7EC155CC2B1DB0BED73E4B4A15A2059273713198806F03D3551D61715B7D`.
- Restauração pelo aplicativo ainda pendente nas duas plataformas.

## Android 0.5.9

- Exportação manual de snapshot SQLite pelo seletor de arquivos. O teste abriu a cópia e conferiu questões e meta diária. A chave protegida fica fora do banco exportado. Análise e 19 testes Flutter passaram.
- APK compilado e assinatura verificada. SHA-256 `3F790826FA1CDAA76484A668126DBB69E70BAD7EDDC377F83827A3FF90A1E2A7`. A restauração pelo app e a exportação em aparelho ainda precisam ser implementadas e validadas.

- Verificação adicional de regressão do tema e retorno ao banco local Android. Os 18 testes Flutter passaram, incluindo persistência da preferência e seleção da fonte local.

## Android 0.5.8 / Windows 0.1.12

- Melhorada a recuperação quando a busca online falha. No Android há opção de usar o banco local antes de iniciar; no Windows a seleção retorna ao banco local após falha.
- Flutter analyze, 17 testes Flutter, teste JavaScript e empacotamento Maven passaram. APK assinado e verificado. Windows instalado com backup, integridade SQLite ok e chave DPAPI presente.
- SHA-256 Android `1E0792C17F0B28F40D6E4AE3F7EA396CF9D95E3AA319CF9B211397851A473B8D`. Windows `DBEF147BF8EE1E3CFAA41637772FFEE9EA1AB83233138240A7F3C2DF8EB0CA77`.

## Distribuição

- Configuração Gradle aceita assinatura Android por variáveis de ambiente. O build local continua usando a assinatura existente quando nenhuma chave de distribuição é fornecida. O relatório Gradle de assinatura local passou.
- `.github/workflows/release.yml` prepara builds Windows e Android e publicação por tag. Ainda não foi executado no GitHub. Repositório correto e secrets de assinatura precisam ser configurados. Consulte `RELEASE.md`.

## Ciclo Android 0.5.7 / Windows 0.1.11

- Android ganhou seletor de tema claro e escuro com preferência no SQLite, incluindo as telas Quest API e discursiva. Análise Flutter e 17 testes passaram. APK `jv-simulados-flutter/dist/Simulados-v0.5.7.apk` assinado com a chave de desenvolvimento e verificado. SHA-256 `18D72C6C540E24D0B95BDA2D2DA44CB5134290F797BDE4551072634EA889D451`.
- Windows 0.1.11 instalado e aberto na segunda tela. Backup do banco anterior à instalação verificado. Integridade `ok` e configuração DPAPI presente após atualização. SHA-256 do instalador `53CCF1E579BF7F5DCF6616E2165FCD235F7CF3567F1A92A8E54E9F534C260BD0`.
- Teste visual do tema em aparelho, sincronização, ampliação do banco autorizado e publicação GitHub seguem pendentes.

## Ciclo 0.5.6 / 0.1.11

- Histórico de sessões online disponível no Android e Windows a partir dos totais já salvos.
- Flutter analyze e 17 testes passaram. Maven passou com 20 testes e o teste JavaScript passou. Lint Android do módulo app passou após nova tentativa com configuração de loopback. O Lint agregado ainda tem os erros do plugin registrados abaixo.
- APK compilado e assinatura verificada em `jv-simulados-flutter/dist/Simulados-v0.5.6.apk`. Instalador Windows compilado em `jv-simulados/dist/installer-v0.1.11/JVSimulados-0.1.11.exe`. Cópias verificadas em Downloads.
- As chaves existentes permanecem nos respectivos armazenamentos. Não houve instalação no celular neste ciclo.

## Escopo

Aplicativo para Windows (JavaFX) e Android (Flutter). Preservar bancos locais, históricos, configurações e chaves da Quest API. Nunca incluir credenciais no código, no APK ou no Git.

## Concluído antes deste ciclo

- Windows 0.1.7: simulado local e online, revisão, cronograma, discursiva, exportações e pacote instalável.
- Android 0.5.2+8: simulado local e online, banco, revisão, cronograma, discursiva e APK instalável.
- Chaves: Windows em banco local com proteção DPAPI; Android em `flutter_secure_storage`.

## Plano deste ciclo

1. Auditar os dois projetos, dependências, dados e fluxo de compilação.
2. Corrigir falhas verificadas e implementar recursos faltantes de forma incremental.
3. Executar testes, análise estática, Android Lint e compilar o APK; repetir após correções.
4. Atualizar versão, documentação, changelog e automação de build.
5. Publicar no repositório existente e anexar APK à Release quando o remoto correto estiver identificado.

## Achados e pendências

- O filtro de dificuldade e a contagem local elegível foram ligados à tela do Android neste ciclo.
- Favoritos locais foram implementados com tabela aditiva SQLite v5. A migração e persistência foram verificadas em banco temporário.
- O PC recebeu favoritos locais com migração SQLite v7, filtro no banco, meta diária em `settings` e resumo online sem conteúdo por migração SQLite v8. Versão 0.1.10 instalada; app aberto no monitor 2.
- O Android recebeu classificação de dificuldade no cadastro e meta diária em `app_settings` por migração SQLite v6. As versões 0.5.3 e 0.5.4 foram preservadas como checkpoints.
- Há 30 questões locais autorais demonstrativas. Não há fonte autorizada de cerca de mil questões com gabarito; conteúdo da Quest API permanece somente em memória segundo as restrições já implementadas.
- Pesquisa de fonte offline: o Inep publica provas e gabaritos do Enem em dados abertos, mas são de outro programa e não cobrem o plano de TI do TCE-GO. Repositórios públicos de concursos encontrados não trazem licença inequívoca para redistribuir mil itens com gabarito. Nenhum conteúdo de terceiros foi incluído sem essa confirmação. Referências: https://www.gov.br/inep/pt-br/acesso-a-informacao/dados-abertos/microdados/enem e https://github.com/TechConecta-Concursos/questoesProgramacaoConcursosTI.
- A assinatura Android atual usa a chave de debug existente, inclusive no build `release`. O certificado do APK 0.5.5 foi comparado ao das versões anteriores e coincide. Uma assinatura de produção exige uma chave segura e plano de migração para preservar a instalação atual.
- Não há dispositivo Android conectado para teste físico.
- As duas pastas do projeto e o diretório pai não têm `.git`. O repositório `provasapp` da conta GitHub contém outro projeto; aguarda identificação inequívoca do remoto existente antes de publicar.
- O Lint do módulo `:app` passou após corrigir a sintaxe de `android/local.properties` gerado nesta máquina. O Lint agregado falha em `flutter_secure_storage` 11.2.0: 5 erros no código do plugin (permissão biométrica e chamadas com API mínima anterior a 28). Não foi editado o cache do plugin nem alterada a forma de guardar a chave.
- Modo claro, estatísticas online completas e sincronização entre plataformas ainda não estão implementados no Android. Sessões online guardam apenas totais agregados em ambas as plataformas; não há correção histórica da Quest API. Interface e desempenho em aparelho real ainda não foram aferidos.

## Resultados de testes deste ciclo

- `flutter analyze --no-pub`: sem problemas.
- `flutter test --no-pub`: 16 testes aprovados, inclusive migração SQLite/favoritos/meta, filtro de dificuldade, disciplina e fluxo Quest API com cliente simulado.
- `mvn -B test package`: 20 testes aprovados e JAR 0.1.10 compilado após a alteração no PC. Houve uma primeira falha recuperável no teste de migração artificial; a migração foi tornada idempotente e o conjunto passou na repetição.
- `node --test src/test/js/online-exam.test.cjs`: 1 teste aprovado.
- `:app:lintRelease --rerun-tasks`: aprovado na versão 0.5.5 com avisos de ícone e recursos. `lintRelease` agregado: falhou nos erros do plugin citados acima.
- `flutter build apk --release`: APK 0.5.5+11 gerado. `apksigner verify`: código 0. `aapt`: pacote `br.com.jvsimulados.jv_simulados_flutter`, versão 0.5.5, código 11, minSdk 24. Assinatura de desenvolvimento igual à versão anterior.
- Pacote portátil e instalador Windows 0.1.10 gerados. Instalador terminou com código 0; executável instalado tem hash idêntico ao pacote 0.1.10. Banco pessoal e backup íntegros (`PRAGMA integrity_check=ok`); chave protegida presente antes e depois, sem ler seu valor. Janela confirmada no monitor secundário. FiveM não estava em execução na verificação.
- UI do PC inspecionada: favoritos e filtro funcionaram na versão 0.1.8; dashboard com meta diária apareceu na versão 0.1.9. Nenhuma questão foi marcada ou simulado criado no banco pessoal durante os testes.
- Sem teste em dispositivo, sem teste pago da Quest API neste ciclo e sem publicação GitHub.

## Artefatos

- Android atual: `jv-simulados-flutter\dist\Simulados-v0.5.5.apk` (cópia igual em `Downloads/Simulados-v0.5.5.apk`). SHA-256 `00DCB5339BD15731580739AE7A3D037C35EBDE9E4AB132FB2069D29E1CB7DCC0`.
- Android 0.5.3 e 0.5.4 preservados como checkpoints em `jv-simulados-flutter\dist`.
- Android anterior preservado: `jv-simulados-flutter\dist\JV-Simulados-Android-v0.5.2.apk`.
- Windows atual: `jv-simulados\dist\installer-v0.1.10\JVSimulados-0.1.10.exe` (cópia igual em `Downloads/JVSimulados-0.1.10.exe`). SHA-256 `95AE97941413B53235BDC70D8139C5762C8B2A82E0A03FD49D891474D53C2253`.
- Backup anterior à instalação Windows 0.1.10: `C:\Users\Administrator\AppData\Local\JVSimulados\jv-simulados-before-0.1.10-20261218-225759.db`.
- GitHub Release e link público: pendentes da identificação do repositório certo.

## Ciclo Android 0.5.52 / Windows 0.1.56

- Revisão Gemini opcional por solicitação, sem chave persistida ou envio automático. A API real não foi chamada. A revisão depende da chave individual, cota e licença.
- Explicações locais para conceitos reconhecidos e busca contextual de aulas. Conteúdo desconhecido indica ausência de justificativa.
- Flutter analyze e 48 testes passaram, testes Java/Maven e JavaScript executados. APK debug-assinado verificado com apksigner v2. Instalador Windows compilado.
- Artefatos locais em I:\CodexTools\jv-simulados-0.5.52-0.1.56. Teste físico Android e instalação Windows pendentes.
- Próximo passo: validar revisão com chave autorizada e confirmar instalação nos dispositivos.

## Ciclo 0.5.53 / 0.1.57

- Implementados banco IA separado, geração estruturada, correção didática e configuração individual de integrações.
- Flutter analyze e 50 testes passaram. Maven e JavaScript executados. Instaladores compilados.
- Gemini e Quest reais não foram chamados. Testes de instalação em dispositivo físico pendentes.
- Próximo passo: validar chave individual e qualidade das correções no dispositivo.

## QA Windows 0.1.65 — restauração de sessão

- Login real de uma conta sintética autorizada confirmado por operador na interface.
- Após fechamento e reabertura, o cliente chamou a restauração sobre o banco QA isolado e retornou apenas SESSION_RESTORED=true. Nenhum token ou identificador de usuário foi registrado.
- Janela QA reaberta com título J.V. Simulados e processo responsivo. A confirmação visual da tela Conta beta e do botão Sair cabe ao operador.
- O ambiente de execução exigiu a opção JVM jdk.net.unixdomain.tmpdir=C:\Windows\Temp para inicializar o cliente HTTP. O script local de abertura QA recebeu essa opção. A primeira tentativa do verificador sem ela falhou na inicialização do HttpClient.
- Cadastro público desabilitado confirmado pelo endpoint público settings. Google permanece desabilitado. Nenhuma conta ou e-mail foi criado nesta verificação.

### Confirmação de saída

- Operador confirmou login real, reabertura com sessão e retorno ao formulário após sair no Windows QA.
- Consulta somente à existência do registro QA confirmou SESSION_RECORD_PRESENT=false após sair.
- A cópia QA foi encerrada. Android mantém validação automatizada, sem teste físico de login.
- Cadastro público desabilitado no endpoint de configuração. Nenhum identificador ou credencial foi registrado.
