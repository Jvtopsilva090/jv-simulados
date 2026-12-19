# Segurança

## Relatar uma vulnerabilidade

Informe o responsável pelo projeto por um canal privado disponível no [perfil GitHub](https://github.com/Jvtopsilva090). Evite publicar chaves, dados pessoais ou detalhes exploráveis em issues públicas.

## Proteção de dados

- Cada usuário configura sua própria chave Quest API no dispositivo. O Android usa armazenamento seguro e o Windows usa DPAPI.
- O verificador de versões consulta apenas a API pública do GitHub e dispensa autenticação.
- Os bancos de estudo são locais. Faça backup antes de trocar de dispositivo.
- Não envie chaves, bancos pessoais ou arquivos de assinatura ao GitHub.
- A integração Quest exige assinatura própria e está sujeita aos [termos do fornecedor](https://quest.api.br/termos). A revenda de conteúdo e o compartilhamento de credenciais são proibidos pelos termos publicados.

## Verificação

Execute os testes Flutter e Maven, os testes JavaScript e `python tools/audit_secrets.py`. A auditoria automatizada cobre padrões conhecidos de credenciais. Revisão manual e testes adicionais continuam necessários.
