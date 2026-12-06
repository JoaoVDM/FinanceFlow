# Referência da API

[README](../README.md) · [Demonstração executável](demonstracao.md) · [Instalação](guia-de-instalacao.md)

Referência de uso da implementação publicada, conferida nos controllers, DTOs e serviços. Os [contratos da Etapa 1](etapa-1/contratos-rest.md) são o planejamento histórico; em caso de diferença, esta referência descreve o comportamento entregue. A especificação detalhada de schemas é gerada pela aplicação.

## Convenções

- Base local: `https://localhost:5443`; prefixo de negócio **`/api/v1`**.
- JSON camelCase, `Content-Type: application/json`; erros em `application/problem+json`.
- Somente cadastro/login são anônimos entre as rotas de negócio. Demais rotas exigem `Authorization: Bearer <TOKEN>` válido e não revogado.
- Proprietário vem da identidade autenticada. Não envie `userId`, flags internas ou saldo calculado nos DTOs.
- UUIDs identificam recursos próprios; alheio/inexistente tem resposta 404 indistinguível.
- Datas financeiras `YYYY-MM-DD`, sem futuro conforme **America/Sao_Paulo**; instantes técnicos são UTC.
- Dinheiro é número JSON decimal, ponto decimal, sem separador de milhar. `10.001` é inválido; `10.000` representa centavos exatos. Não há arredondamento silencioso.
- Amount de lançamento/transferência: **maior que zero até 999999999999.99**. Saldo inicial admite o mesmo limite positivo/negativo e zero. Saldos/totais agregados podem exceder o limite individual, quando representáveis; overflow não retorna sucesso parcial.
- Toda resposta sob `/api`, inclusive erros, recebe `Cache-Control: no-store`.

## Identidade e perfil

Rotas abaixo já incluem `/api/v1`.

| Método | Rota | Entrada | Sucesso |
|---|---|---|---|
| POST | `/api/v1/auth/register` | `displayName`, `email`, `password` | 201, perfil e Location |
| POST | `/api/v1/auth/login` | `email`, `password` | 200, `accessToken`, `tokenType`, `expiresIn` |
| POST | `/api/v1/auth/logout` | Sem corpo; Bearer | 204, revogação global |
| GET | `/api/v1/users/me` | Bearer | 200, perfil próprio |
| PATCH | `/api/v1/users/me` | `displayName` | 204 |
| POST | `/api/v1/users/me/change-password` | `currentPassword`, `newPassword` | 204, tokens anteriores revogados |
| DELETE | `/api/v1/users/me` | JSON com `currentPassword` | 204, desativação lógica e revogação |

Nome até 100 caracteres; e-mail válido até 256; senha **12–128 caracteres**, sem truncamento. Perfil contém `id`, `displayName`, `email`, sem hash de senha. JWT HS256 expira em 900 segundos (15 minutos); não há refresh token. Logout, troca de senha e desativação invalidam validações futuras dos tokens anteriores, não cancelam retroativamente operações já autenticadas.

DELETE de perfil **exige corpo**, diferente dos DELETEs financeiros. Não há `If-Match` ou `Idempotency-Key` no perfil. Login inválido/bloqueado/inativo retorna 401 genérico. Cadastro duplicado retorna 409 e tem risco de inferência de e-mail documentado. [Limites de identidade](etapa-8/seguranca-e-operacao.md).

## Contas

| Método | Rota | Entrada/finalidade | Sucesso |
|---|---|---|---|
| POST | `/api/v1/accounts` | `name`, `type`, `currency`, `openingBalance`, `openingDate`; Idempotency-Key | 201 + Location + ETag |
| GET | `/api/v1/accounts` | Lista própria, filtros abaixo | 200, página |
| GET | `/api/v1/accounts/{id}` | Conta própria | 200 + ETag |
| PUT | `/api/v1/accounts/{id}` | `name`, `type`; If-Match | 204 + ETag novo |
| PATCH | `/api/v1/accounts/{id}` | `isActive`; If-Match | 204 + ETag novo |

`type`: `checking`, `savings`, `cash`, `other`; `currency`: somente `BRL`. Nome obrigatório até 100. Abertura não futura; saldo inicial, moeda e data de abertura são imutáveis. Desativar uma conta com saldo diferente de zero preserva patrimônio/histórico. Não existe DELETE de conta financeira.

## Categorias

| Método | Rota | Entrada/finalidade | Sucesso |
|---|---|---|---|
| POST | `/api/v1/categories` | `name`, `kind` | 201 + Location + ETag |
| GET | `/api/v1/categories` | Lista própria | 200, página |
| GET | `/api/v1/categories/{id}` | Categoria própria | 200 + ETag |
| PUT | `/api/v1/categories/{id}` | `name`; If-Match | 204 + ETag novo |
| PATCH | `/api/v1/categories/{id}` | `isActive`; If-Match | 204 + ETag novo |

`kind`: `income` ou `expense`, imutável. Nome normalizado deve ser único por usuário e kind, inclusive entre inativas; conflito retorna 409. Nome obrigatório, até 100 caracteres após normalização. Sem `Idempotency-Key` na criação e sem DELETE. Renomear altera o nome exibido nos relatórios históricos; não há versionamento temporal de nomes.

## Receitas e despesas

| Método | Rota | Entrada/finalidade | Sucesso |
|---|---|---|---|
| POST | `/api/v1/transactions` | `accountId`, `categoryId`, `kind`, `amount`, `occurredOn`, `description` opcional; Idempotency-Key | 201 + Location + ETag |
| GET | `/api/v1/transactions` | Lista sem excluídas logicamente | 200, página |
| GET | `/api/v1/transactions/{id}` | Lançamento próprio válido | 200 + ETag |
| PUT | `/api/v1/transactions/{id}` | Mesmo conjunto de campos da criação; If-Match | 204 + ETag novo |
| DELETE | `/api/v1/transactions/{id}` | Sem corpo; If-Match | 204 + ETag novo, exclusão lógica |

Categoria é obrigatória, própria e do mesmo kind. Na criação, conta/categoria devem estar ativas. Data não anterior à abertura da conta, sem futuro; descrição até 500 caracteres. Trocar valor/conta/data exige conta ativa; regras de reassociação e histórico inativo são preservadas. Exclusão retira o lançamento de saldos/listas/relatórios, sem DELETE físico. Edição e retroativos afetam períodos passados.

## Transferências

| Método | Rota | Entrada/finalidade | Sucesso |
|---|---|---|---|
| POST | `/api/v1/transfers` | `sourceAccountId`, `destinationAccountId`, `amount`, `occurredOn`, `description` opcional; Idempotency-Key | 201 + Location + ETag |
| GET | `/api/v1/transfers` | Lista sem canceladas | 200, página |
| GET | `/api/v1/transfers/{id}` | Transferência própria válida | 200 + ETag |
| DELETE | `/api/v1/transfers/{id}` | Sem corpo; If-Match | 204 + ETag novo, cancelamento lógico |

Contas próprias, distintas, ativas na criação e compatíveis com a data de abertura; descrição até 500 caracteres. Cancelamento é permitido mesmo com conta inativa e retira os dois efeitos financeiros. Não há PUT/PATCH de transferência: corrija cancelando e criando outra com nova chave. Operação cancelada deixa de ser consultável como válida; repetição do DELETE não repete o efeito. Não há categoria nem receita/despesa derivada persistida.

## Paginação, filtros e ordenação

Listas de contas, categorias, transações e transferências usam:

```json
{"items": [], "page": 1, "pageSize": 20, "totalCount": 0, "totalPages": 0}
```

`page` padrão 1; `pageSize` padrão 20, máximo 100. Filtros são aplicados antes da contagem. Página além do fim mantém metadados e retorna itens vazios; deslocamentos extremos são tratados sem overflow. Inativas são incluídas por padrão. `direction`: `asc` ou `desc`.

| GET | Filtros além de page/pageSize | sort aceito | Padrão |
|---|---|---|---|
| `/api/v1/accounts` | `isActive`, `type` | `name`, `id` | name asc |
| `/api/v1/categories` | `isActive`, `kind` | `name`, `id` | name asc |
| `/api/v1/transactions` | `accountId`, `categoryId`, `kind`, `from`, `to`, `minAmount`, `maxAmount` | `occurredOn`, `amount`, `id` | occurredOn desc |
| `/api/v1/transfers` | `accountId`, `from`, `to` | `occurredOn`, `amount`, `id` | occurredOn desc |

Ordenação por name/occurredOn/amount tem desempate por ID; a direção e detalhes estão nos contratos gerados. Transferências incluem a conta filtrada como **origem ou destino**, uma linha por operação. Datas de listagens são opcionais/inclusivas e não recebem o limite de 366 datas dos relatórios. Limites monetários de filtro respeitam centavos exatos e `minAmount <= maxAmount`.

Categorias, movimentos, extratos e relatórios rejeitam queries desconhecidas/duplicadas/vazias conforme seus validadores. **A listagem de contas mantém o binding publicado, sem a mesma whitelist estrita de queries dos relatórios**; não se promete uniformidade inexistente. Valores conhecidos inválidos continuam rejeitados. Consulte a [matriz por endpoint](etapa-7/analise-de-consultas-e-indices.md).

## Saldos e extratos

| Método | Rota | Query | Sucesso |
|---|---|---|---|
| GET | `/api/v1/accounts/{id}/balance` | `asOf` opcional, padrão hoje financeiro | 200: `accountId`, `currency`, `asOf`, `balance` |
| GET | `/api/v1/accounts/{id}/statement` | `from`, `to` obrigatórios; `page`, `pageSize` opcionais | 200: saldos, totais e itens paginados |

Extrato exige datas exatas, ordenadas, não futuras e até **366 datas inclusivas**. Ordenação fixa: occurredOn desc, operationId asc, operationType asc. Movimentos: `income`, `expense`, `transferIn`, `transferOut`, com Amount assinado, operação original, categoria quando aplicável e contraparte nas transferências. Não existe lançamento fictício de abertura/cancelamento.

O extrato expõe `accountOpeningDate`, `accountOpeningBalance`, `openingBalance`, `accountOpeningContribution`, `income`, `expense`, `result`, `transferIn`, `transferOut`, `closingBalance`, além de escopo e paginação. Conciliação:

```text
closingBalance = openingBalance + accountOpeningContribution
               + income - expense + transferIn - transferOut
```

A contribuição explica saldo inicial de conta aberta dentro do período. Totais independem da página. Conta própria inativa continua consultável. Não há ETag em saldo/extrato agregado.

## Relatórios

| Método | Rota | Query |
|---|---|---|
| GET | `/api/v1/reports/summary` | `from`, `to` obrigatórios; `accountId` opcional |
| GET | `/api/v1/reports/by-category` | `from`, `to` obrigatórios; `accountId`, `kind` opcionais |

Período exato/inclusivo, até 366 datas, sem futuro; UUID não vazio. Queries desconhecidas, duplicadas (inclusive casing equivalente) ou vazias são rejeitadas. `kind` canônico `income`/`expense` é permitido somente em by-category; **summary rejeita kind**. Sem filtro de conta, considera todas as contas próprias. Conta própria inativa é válida; conta alheia/inexistente é 404. Não há sort, direction, paginação ou ETag nos relatórios.

Summary retorna exatamente seis campos:

```json
{"currency":"BRL","from":"2026-11-01","to":"2026-11-26","income":4500.00,"expense":500.00,"result":4000.00}
```

By-category retorna uma coleção de `{categoryId, name, kind, total}`, agrupada por identidade, com nome atual e total positivo. Ordem fixa no SQL: **kind asc, total desc, categoryId asc**. Categorias sem movimentos válidos não aparecem. Período vazio: summary com zeros e by-category `[]`.

Ambos excluem saldos iniciais, transferências e transações excluídas; incluem histórico de contas/categorias inativas. `result = income - expense`, diferente de patrimônio. Reconciliação entre chamadas independentes pressupõe dados estáveis; Snapshot não é compartilhado entre requisições.

## Idempotency-Key e versões

`Idempotency-Key` é obrigatório nos POSTs de **accounts, transactions e transfers**: um valor opaco de 1–128 caracteres ASCII visíveis, sem espaços. Gere um identificador aleatório por intenção de criação. Mesmo proprietário/operação/chave e payload normalizado igual reproduz status/corpo/Location/ETag originais; payload diferente retorna 409. O replay conserva o snapshot original mesmo após alteração/exclusão/cancelamento e não informa o estado atual do recurso.

GET individual devolve ETag forte com versão opaca; PUT/PATCH/DELETE financeiro exige **um If-Match forte** dessa versão. Ausente: 428; formato inválido: 400; versão antiga: 412. Não interprete RowVersion como data ou token de autenticação. Não sobrescreva automaticamente após 412; recarregue e revise a alteração.

```http
PUT /api/v1/categories/<CATEGORY_ID> HTTP/1.1
Authorization: Bearer <TOKEN>
Content-Type: application/json
If-Match: "<VERSION_FROM_ETAG>"

{"name":"Alimentação"}
```

Os placeholders acima devem ser substituídos; não são credenciais/IDs utilizáveis.

## Erros, limites e documentação interativa

| Status | Significado conforme a operação |
|---|---|
| 400 | Entrada inválida, JSON/corpo/precondição malformados ou `/api` por HTTP |
| 401 / 403 | Autenticação ausente/inválida/revogada ou acesso proibido; challenge usa WWW-Authenticate |
| 404 | Recurso alheio, inexistente ou não mais válido |
| 409 | Duplicidade de categoria/e-mail, idempotência conflitante ou referência inativa conforme operação |
| 412 / 428 | Versão divergente / If-Match obrigatório ausente |
| 413 | Corpo acima do limite de 16 KiB |
| 429 | Rate limiting, com Retry-After |
| 503 | Indisponibilidade conhecida classificada, sem retorno financeiro parcial |
| 500 | Falha inesperada, sem detalhes internos |

Problem Details inclui `status`, `title`, `instance`, `code`, `traceId`; validações podem incluir `errors`. Falha na leitura SQL do estado de autenticação permanece fail-closed com 401, não um mapeamento geral para 503. Limitadores são em memória por instância: cadastro 3/min/IP, login 5/min/IP, senha 5/15min/usuário e autenticadas 120/min/usuário; sem fila.

Development: [Swagger](https://localhost:5443/swagger/index.html) e [OpenAPI JSON](https://localhost:5443/openapi/v1.json). Fora de Development, ambos não são expostos. Health anônimo: `/health`, `/health/live` (processo) e `/health/ready` (SQL/schema/Snapshot/acessos), com 503 quando não pronto. Não use Swagger para compartilhar tokens ou exemplos pessoais.
