# Quest API — atualização de 03/01/2027

Fontes consultadas em 29/12/2026

- https://quest.api.br/docs/atualizacao
- https://quest.api.br/docs/endpoints/questoes
- https://quest.api.br/docs/endpoints/provas
- https://quest.api.br/docs/endpoints/filtros
- https://quest.api.br/docs/consumo

O aplicativo usa questões V2, cursor after_id, páginas de até 20 e filtros de texto.
Remove tem_anexos e consulta gabaritos por ID na correção. A consulta de preço
e quota não exige baixar questões. A estimativa inclui enunciado e gabarito.
As rotas novas de filtros são tentadas primeiro, com retorno às antigas em 404.
Conteúdo com mídia não renderizável é ignorado. Não enviar questões Quest ao Gemini.

## Limitações e verificação em 03/01

Não há tela de provas completas neste fluxo de simulado. A rota de provas mudará
para paginação na data da atualização. Antes da data, a documentação informa que
parâmetros de paginação nessa rota podem retornar 422. A consulta de gabarito
integral da prova não deve ser usada para correção individual.

Os testes usam respostas simuladas. A disponibilidade e os formatos efetivos
após a virada precisam ser confirmados com o fornecedor. Não foram usados créditos
de uma conta real. O preço padrão muda novamente em 01/02/2027 e deve ser
consultado em /billing/pricing. Créditos adicionais novos têm validade de 30 dias.

Se a API estiver indisponível ou faltar autorização de respostas, a correção fica
pendente na sessão aberta. Evite fechar o aplicativo até concluir a correção.
Sessões externas não são gravadas no rascunho local. O histórico já concluído,
os estudos offline e as credenciais existentes são preservados.
