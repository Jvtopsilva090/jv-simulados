# Beta privada comercial

## Base preservada

A referência é a release Android 0.5.45 / Windows 0.1.49, tag `v0.5.45-pc0.1.49`. Os pacotes beta 0.5.48 / 0.1.52 são experimentais e não substituem a release estável. O verificador de atualizações fica desativado nos pacotes beta para evitar troca pela versão estável. A branch inclui também a revisão visual do README. A beta usa telas e serviços adicionais. Os bancos SQLite, credenciais Quest, histórico, favoritos, configurações e treino offline existentes continuam no dispositivo. A área beta não migra nem sobrescreve esses dados. Na versão 0.5.61 / 0.1.64, os identificadores e caminhos da instalação atual são preservados para atualização no mesmo dispositivo. Faça backup dos estudos antes de atualizar.

## Fluxo existente da Quest API

Android guarda a chave individual em flutter_secure_storage. Windows usa DPAPI no perfil do usuário, na tabela settings do SQLite em %LOCALAPPDATA%/JVSimulados. O app consulta diretamente api.quest.api.br com X-API-Key, sem seguir redirecionamentos. O usuário pode manter essa integração em Quest API. Os filtros incluem banca, matéria, assunto, ano e dificuldade quando disponíveis. A busca solicita questões com gabarito e sem anulação ou anexos. O app confere /quota e /billing/pricing, limita páginas e calcula a estimativa pelo preço unitário e multiplicador de gabarito. A cobrança efetiva e a disponibilidade dependem do fornecedor e do plano.

## Arquitetura beta

O usuário convidado entra pelo Supabase Auth. O aplicativo envia o JWT individual à função beta-exam. A função valida a identidade no Auth, consulta permissões no banco privado e retorna apenas as questões da sessão. O banco reserva unidades de uso em transação com bloqueio da política global. A correção é calculada no servidor. Histórico e sessões são isolados por usuário. A política começa desativada e o cadastro público fica desabilitado na configuração local.

A implementação usa quatro questões autorais de demonstração. Não existe chamada à Quest API no servidor, cache de questões externas, pagamento, sincronização de dados locais ou chave compartilhada no cliente. A chave Quest futura deve ser cadastrada como segredo do servidor (por exemplo, QUEST_API_KEY no ambiente da Edge Function), após aprovação. O adaptador comercial exige autorização contratual e implementação posterior. O adaptador Quest reservado sempre recusa chamadas. A função usa a chave privilegiada fornecida pelo ambiente do servidor somente para RPCs restritas. Os clientes aceitam apenas a chave pública do projeto.

## Desenvolvimento local

Instale Supabase CLI e um runtime de containers compatível. Em uma máquina de desenvolvimento, execute `supabase start` e `supabase db reset` somente no projeto local descartável. O reset apaga o banco local desse projeto. Execute `supabase functions serve beta-exam`. Crie duas contas de teste pelo painel local e habilite somente seus UUIDs na tabela privada jv_beta.members. Ative jv_beta.policy no banco local. Consulte a seção de acesso abaixo. Não use outros projetos Supabase.

Sem containers, `npm --prefix beta-tests ci` e `npm --prefix beta-tests test` executam o servidor HTTP simulado em memória e testes SQL em PostgreSQL embarcado. Para abrir o simulador manualmente, execute `node beta-tests/mock-server.mjs`. Ele escuta apenas 127.0.0.1:54329, gera senha temporária e oferece alice@example.test e bob@example.test. Nenhuma conta externa é criada. O simulador não implementa Google OAuth e não substitui a validação do Supabase real. Os pacotes de demonstração conectados ao simulador usam login por e-mail e senha temporária.

## Clientes

Android: compile com `flutter build apk --debug --dart-define=JV_BETA_URL=http://127.0.0.1:54329 --dart-define=JV_BETA_PUBLIC_KEY=sb_publishable_local_mock`. Para telefone conectado via USB, use `adb reverse tcp:54329 tcp:54329`. Emulador pode usar 10.0.2.2. HTTP é permitido somente no manifesto debug. Para servidor HTTPS autorizado, informe URL e chave publicável do projeto no build release. Abra Beta privada e entre com a conta convidada.

Windows: configure JV_BETA_URL e JV_BETA_PUBLIC_KEY no ambiente do processo antes de iniciar o aplicativo. Para o simulador use http://127.0.0.1:54329 e sb_publishable_local_mock. Nunca informe uma chave secret ou service_role. O login Google usa PKCE e retorno loopback no Windows. O navegador padrão recebe o pedido de autorização. A sessão individual é protegida por DPAPI no Windows e armazenamento seguro no Android. O cliente renova o token ao expirar. Em Conta beta, configure a URL HTTPS e a chave publicável do projeto dedicado. Nunca informe service_role ou sb_secret. A recuperação de senha e Google dependem da configuração de URLs de redirecionamento no Supabase. A conta beta permanece desativada no servidor até a configuração e autorização do projeto.

## Convites e desligamento

Para Google, configure o provedor Google no Auth do projeto dedicado com Client ID e segredo do Google Cloud apenas no servidor. No Google Cloud, registre a URL de callback HTTPS indicada pelo Supabase. No Supabase, permita br.com.jvsimulados.beta://login e o retorno loopback do Windows com porta dinâmica e caminho aleatório, usando a regra mais restrita permitida para 127.0.0.1 e /callback/<valor-aleatorio>. Confira as regras de glob na documentação antes de habilitar. O app usa PKCE. Cadastre previamente o usuário com e-mail verificado e teste a vinculação Google com cadastro público desativado. A conta precisa estar habilitada na tabela de membros. O fluxo Google requer validação real após a configuração.

Um administrador cria o usuário no Supabase Auth e adiciona seu UUID a jv_beta.members com enabled=true e plan free_test ou paid_test. A política jv_beta.policy controla enabled, daily_user_units, daily_paid_units e daily_global_units. As unidades são questões simuladas por dia UTC. Desative um membro ou a política para bloquear novas operações. As tabelas privadas não são expostas diretamente aos clientes. Não habilite cadastro público ou convites reais nesta etapa.

## Licença e custos

Antes de conectar a Quest API, confirme por escrito com o fornecedor a licença comercial, plataformas, contas, limites, armazenamento, expiração e regras de redistribuição. O plano Basic não comprova autorização para revenda. Um futuro cache deve ficar em esquema privado, ter expiração e limpeza agendada e impedir uso após o fim da licença. Nenhum cache foi ativado. O orçamento de créditos reais deve reservar o custo máximo antes de cada chamada e reconciliar o consumo com o fornecedor, inclusive falhas e concorrência.

Exemplo hipotético, sem cobrança implementada. Se um simulado custa R$ 0,50, 20 simulados custam R$ 10. Com preço de R$ 19,90 e taxa hipotética de loja de 15%, restam R$ 16,92 antes dos custos e impostos, ou R$ 6,92 após esses simulados. Com compra única de R$ 19,90 o mesmo saldo inicial precisa cobrir todo o uso futuro. Uma assinatura pode renovar a cota mensalmente. Substitua valores pelas tarifas reais da Quest, loja, tributos, suporte e infraestrutura antes de decidir.

Na consulta anterior, o painel mostrava JVConect e gestao_ouro_prata_app no Free. Nenhum dos dois foi alterado. A alternativa gratuita imediata é Supabase local ou o simulador HTTP. Uma alternativa hospedada exigiria projeto dedicado e nova integração, por exemplo Firebase Auth e Firestore, com avaliação de cotas antes de ativar. Supabase Free oferece até dois projetos gratuitos ativos conforme a documentação consultada. Não foi verificada a ocupação da sua conta. Se JV Connect e Gestão de Ouro ocuparem as vagas, use desenvolvimento local. O Pro começa em US$ 25/mês e projetos adicionais podem ter custo. Consulte https://supabase.com/pricing antes de contratar. Nenhum plano foi alterado.

## Google Play

- [ ] Definir projeto Supabase dedicado e política de privacidade pública.
- [ ] Configurar assinatura de distribuição e Play App Signing, guardar a chave de upload com segurança.
- [ ] Gerar AAB assinado, conferir versão, SDK alvo e permissões.
- [ ] Implementar e validar exclusão de conta e dados remotos com caminho público de solicitação.
- [ ] Preencher segurança de dados, classificação etária e informações da loja.
- [ ] Executar teste fechado com participantes autorizados, validar instalação e atualização no POCO.
- [ ] Confirmar licença e aprovar publicação manualmente.

## iPhone e Safari

A pasta ios ainda não existe. O código Flutter e os pacotes precisam de avaliação no alvo iOS. Gere o scaffold em uma cópia de trabalho com Flutter no macOS, confira suporte de SQLite, secure storage, file picker e links, configure Xcode, bundle ID, certificados e provisioning. TestFlight exige conta Apple Developer e assinatura. Uma versão web responsiva pode validar login e simulado no Safari com menor custo inicial, mas exige implementação própria para armazenamento offline e não substitui a validação nativa.

## Linux

Reaproveitar a base Java/JavaFX quando viável, remover dependências específicas de Windows apenas no novo alvo, substituir DPAPI por armazenamento seguro compatível, conferir caminhos e SQLite, gerar pacote Linux e testar em uma distribuição real. A beta Linux permanece fora desta entrega.

## Alternativa Firebase

Firebase Spark oferece login social e cota gratuita do Firestore. Cloud Functions implantadas exigem Blaze, com cobrança habilitada e possíveis custos. Uma alternativa hospedada sem cartão precisaria de backend confiável separado para proteger a chave Quest e controlar cotas. Nenhuma conta Firebase foi criada. Consulte https://firebase.google.com/docs/projects/billing/firebase-pricing-plans e https://firebase.google.com/docs/functions/.


## Projeto dedicado e verificação de 29/12/2026

Projeto jv-simulados, referência kcpejfuprqksqliijhot, em São Paulo. A URL e a chave publicável de cliente foram configuradas nos aplicativos. Chaves secretas e credenciais de gerenciamento não são utilizadas pelos clientes.

Os endpoints públicos Auth health e settings responderam HTTP 200. A configuração retornou email habilitado, Google desabilitado, confirmação de e-mail habilitada e cadastro público habilitado no serviço. O aplicativo não oferece cadastro público. Recomenda-se revisar a opção de cadastro no painel antes de abrir a beta a convidados. Nenhuma configuração remota foi alterada nesta etapa.

O esquema jv_beta usa RLS, revoga acesso direto aos clientes e limita RPCs ao papel de servidor. Os testes locais de PostgreSQL verificam isolamento entre duas contas e limites. A migração e a Edge Function não foram implantadas neste projeto. O login real, a entrega de e-mail e o OAuth Google não foram exercitados. Para Google, configure o provedor no Supabase e no Google Cloud e os redirecionamentos específicos, conforme a documentação oficial. A URL de retorno Android é br.com.jvsimulados.beta://login e o Windows usa loopback com porta dinâmica. Confirme a allowlist e o retorno no ambiente de teste. Não coloque o client secret nos aplicativos.
