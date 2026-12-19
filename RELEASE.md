# Publicação de versões

O repositório público permite consultar a release mais recente sem token. O aplicativo abre a página de download e o usuário instala o pacote de sua plataforma. A publicação aguarda os testes e os dois pacotes.

## Recuperar uma versão

Na aba Releases do GitHub, baixe o APK ou instalador Windows da versão desejada. Cada versão estável tem uma tag pareada `v{Android}-pc{Windows}` que identifica o código exato. Para consultar o código sem alterar a branch principal, use `git switch --detach <tag>` em uma cópia do repositório. Confira o SHA-256 antes de instalar.

Antes de voltar a uma versão anterior, exporte um backup dos estudos. O Android pode impedir a instalação de um APK com versionCode menor. Evite desinstalar sem backup, pois isso apaga dados locais. Versões com migrações de banco mais novas podem exigir restauração de um backup compatível. Preserve a assinatura Android original para atualizações.

O fluxo `release.yml` cria o instalador Windows e o APK Android ao enviar uma tag no formato `v{versão Android}-pc{versão Windows}`. A publicação aguarda a conclusão dos dois builds. A execução manual gera artefatos para inspeção. A verificação de versões rejeita tags incompatíveis.

Para assinar o Android no GitHub, configure os seguintes secrets no repositório

- `JV_ANDROID_KEYSTORE_BASE64` com o arquivo JKS codificado em Base64
- `JV_ANDROID_STORE_PASSWORD`
- `JV_ANDROID_KEY_ALIAS`
- `JV_ANDROID_KEY_PASSWORD`

O Gradle também aceita `JV_ANDROID_KEYSTORE` com o caminho local do arquivo e as três variáveis de senha e alias. Sem essa configuração, o fluxo gera um APK debug com assinatura de desenvolvimento. No GitHub, essa assinatura pode ser diferente da usada no PC. O arquivo `android-signing.txt` identifica a modalidade. Configurações parciais de assinatura interrompem a publicação.

As versões instaladas até 0.5.7 usam a assinatura de desenvolvimento. Para atualizar essas instalações no mesmo aparelho, a assinatura deve coincidir com a original. Uma chave diferente exige outra estratégia de migração dos dados. Preserve a chave original em local seguro. Nunca envie o JKS, as senhas ou a chave da Quest API ao Git.

Antes de publicar, confira as versões em `pubspec.yaml` e `pom.xml`, os testes e a identidade do repositório. A tag identifica o conjunto das duas versões. O fluxo publica os pacotes e seus hashes na Release.

## Recuperação online

O progresso de um simulado Quest em andamento fica protegido pelo armazenamento seguro do Android ou DPAPI no Windows. A recuperação exige autenticação. A cópia é descartada ao finalizar, descartar ou trocar a chave. Sessões com mais de 30 dias são removidas na tentativa de recuperação. Backups Windows excluem o progresso Quest. As últimas 10 correções ficam protegidas por até 30 dias e exigem autenticação para consulta. Backups comuns excluem as correções. Consulte os [termos da Quest API](https://quest.api.br/termos).
