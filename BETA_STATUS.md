# Estado da beta privada

Base estável preservada · Android 0.5.45 / Windows 0.1.49.

Beta experimental · Android 0.5.47 (53) / Windows 0.1.51.

- Implementados clientes opcionais, função autenticada, migração privada, cotas por conta e globais e planos de teste.
- O provedor Quest comercial permanece desativado. Não foram utilizados tokens reais, serviços de produção ou pagamentos.
- Flutter analyze e 46 testes passaram. Maven e testes JavaScript passaram durante o empacotamento.
- Seis testes Node passaram, incluindo HTTP simulado e PostgreSQL embarcado. Deno check passou.
- APK, AAB e instalador Windows gerados. APK verificado com apksigner. A assinatura Android é de desenvolvimento.
- Supabase Auth/Edge em containers reais, POCO, interface Windows instalada e atualização em dispositivo ainda precisam de validação.
- Próximo passo: revisar licença Quest e configurar um projeto Supabase dedicado ou executar localmente. Consulte [BETA_COMMERCIAL.md](BETA_COMMERCIAL.md).
