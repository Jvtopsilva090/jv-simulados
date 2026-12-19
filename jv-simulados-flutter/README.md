# J.V. Simulados para Android

## Atualização 0.5.40 (build 46)

Em Simulado, a busca integrada combina questões elegíveis locais e da Quest API. A consulta pode consumir créditos. Em falhas da API, o app usa as questões locais disponíveis. Erros e marcações locais alimentam a revisão. A chave permanece no armazenamento seguro do aparelho.

Versão Android v0.5.27 (build 33), em Flutter. O plano, as questões autorais e os simulados locais funcionam offline e ficam em SQLite no próprio aparelho. Os dados do celular e do PC são independentes nesta versão.

Inclui painel com data e contagem regressiva atualizadas pelo calendário, simulados com cronômetro persistente, correção comentada, histórico, revisão espaçada, banco de questões e cronograma editável. As 30 questões iniciais são **autorais demonstrativas**, não oficiais. Questões novas ficam pendentes até a conferência do gabarito.

O painel soma o tempo dos simulados locais entregues e o tempo agregado das sessões online aos minutos registrados manualmente no cronograma. A meta diária configurável acompanha o estudo do dia (blocos do cronograma e simulados concluídos). A revisão inclui erros e questões marcadas, inclusive marcações recuperadas dos simulados já concluídos. O simulado por disciplina mostra a quantidade local elegível; filtros de dificuldade usam o nível cadastrado no banco local ou informado pela API. É possível marcar questões locais verificadas como favoritas e filtrá-las no banco. Na revisão e na correção, o botão de vídeo abre uma busca no YouTube pela disciplina e assunto; a escolha e a qualidade da aula cabem ao estudante. Questões autorais podem ter explicação e link HTTPS do YouTube.

O APK local usa o nome `dist\Simulados-v0.5.27.apk`. A versão é 0.5.27 (build 33), para Android 7.0 ou superior. Ele usa a mesma identidade e assinatura de desenvolvimento da versão anterior para permitir atualização sem apagar o banco local. Para gerar novamente nesta máquina, execute `build-android.cmd`. O script limita o Gradle a 2 GB e dois workers, seleciona o JDK com compilador, grava `dist\android-build.log` e copia o APK para `dist` quando concluir com sucesso. A assinatura de produção ainda não foi configurada.

Para instalar no celular, transfira o APK para o aparelho, abra-o e confirme a instalação pelo Android. Nesta máquina não havia aparelho conectado via ADB, então a interface e a persistência ainda precisam ser conferidas em um dispositivo real.

Na tela **Quest API**, digite a chave da sua conta no celular. Ela é guardada pelo armazenamento seguro do Android e não faz parte do APK. O aplicativo mostra a cota e uma estimativa de créditos antes de qualquer busca paga. Filtros e cota não cobram créditos; a busca com gabarito só acontece após tocar em **Buscar questões agora**. As questões recebidas são exibidas apenas em memória, em um treino temporário; não são gravadas no banco local nem no histórico, nesta implementação. Questões com anexo ou fórmula incompatível são ignoradas. A busca requer internet, assinatura ativa e créditos disponíveis.

**Questões do meu plano** usa a semana atual do cronograma para escolher uma matéria oficial correspondente, uma banca disponível e o assunto exato quando existir. O app mostra a estimativa antes de consumir créditos. Se não houver correspondência oficial, avisa e deixa a seleção manual. O progresso online é protegido no dispositivo durante o simulado e exige autenticação para recuperação. O simulado online em andamento pode ser recuperado com conexão e chave válida. Questões autorais permanecem offline.

O backup automático do Android preserva o banco local e exclui apenas o arquivo de preferências da chave protegida, que precisa ser digitada novamente após restaurar em outro aparelho. O app ainda não sincroniza com o desktop. A tela discursiva permite autoavaliação de estudo, sem gerar nota oficial. Uma publicação em loja exigirá chave de assinatura definitiva e plano de migração da assinatura de desenvolvimento.

Na tela Banco, exporte ou restaure um backup SQLite. A restauração guarda uma cópia anterior nos dados do app e valida o esquema. A opção de recuperar a última cópia permite voltar aos estudos anteriores. A chave da Quest API permanece no armazenamento seguro do aparelho. Os backups Windows e Android usam esquemas diferentes.

O simulado online consulta todas as bancas da matéria selecionada e pagina até 70 questões. O modo semanal exige correspondência do assunto. Na tela inicial, ajuste a data da prova para atualizar a contagem regressiva. A correção online permite filtrar erros e abrir buscas de aulas por assunto durante a sessão.
