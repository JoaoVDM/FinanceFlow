# Arquitetura

[README](../README.md) · [Referência da API](referencia-api.md) · [ADRs](etapa-1/README.md)

O FinanceFlow é um **monólito modular em camadas**, organizado por funcionalidades. Adota princípios de Clean Architecture para manter invariantes financeiras independentes de HTTP, Identity e persistência. Não usa microsserviços, barramento de mensagens ou CQRS completo.

## Fluxo de execução

As setas abaixo representam chamadas em execução, incluindo interfaces resolvidas pela injeção de dependências. Não representam referências entre assemblies.

```mermaid
flowchart LR
    Client["Cliente HTTPS"] --> Api["API: contratos e autenticação"]
    Api --> App["Application: casos de uso"]
    App --> Domain["Domain: invariantes"]
    App -. "portas específicas" .-> Infra["Infrastructure: implementações"]
    Infra --> SQL["SQL Server 2022"]
```

A API compõe os serviços em `Program.cs`/`DependencyInjection`. Os controllers financeiros chamam serviços da Application. Identidade usa contratos de usuários da Application implementados pela Infrastructure; não é colocada no Domain.

## Dependências de código

```mermaid
flowchart TB
    Api["FinanceFlow.Api"] --> App["FinanceFlow.Application"]
    Api --> Infra["FinanceFlow.Infrastructure"]
    Infra --> App
    Infra --> Domain["FinanceFlow.Domain"]
    App --> Domain
```

| Projeto | Responsabilidade | Referências de projeto |
|---|---|---|
| Domain | Contas, categorias, transações, transferências e invariantes | Nenhuma |
| Application | Casos de uso, usuário atual, relógio financeiro e contratos específicos | Domain |
| Infrastructure | EF Core, SQL Server, Identity, JWT e banco | Application e Domain |
| Api | HTTP, DTOs, autenticação, erros, OpenAPI e composição | Application e Infrastructure |

Referências verificadas nos `.csproj`. Domain não depende de EF Core, Identity ou ASP.NET Core. As interfaces de leitura/escrita são específicas; não existe repositório genérico nem exposição de `IQueryable` ao controller.

## Identidade e JWT

```mermaid
sequenceDiagram
    actor Client as Cliente
    participant Api as API
    participant Identity as Identity / UserAccounts
    participant SQL as SQL Server
    participant Issuer as AccessTokenIssuer
    Client->>Api: POST /api/v1/auth/register
    Api->>Identity: Validar cadastro
    Identity->>SQL: Persistir usuário e hash de senha
    Api-->>Client: 201 perfil
    Client->>Api: POST /api/v1/auth/login
    Api->>Identity: Validar credencial e estado atual
    Identity->>SQL: Ler estado sob coordenação transacional
    Identity->>Issuer: Emitir JWT com tokenVersion
    Api-->>Client: 200 accessToken
    Client->>Api: Requisição HTTPS com Bearer
    Api->>Api: Validar assinatura, algoritmo, issuer, audience e tempo
    Api->>SQL: Conferir IsActive e TokenVersion
    alt Estado válido
        Api-->>Client: Executar caso de uso autorizado
    else Token inválido, revogado ou estado indisponível
        Api-->>Client: 401 sem liberar acesso
    end
    Client->>Api: Logout, troca de senha ou desativação
    Api->>Identity: Alterar estado de segurança
    Identity->>SQL: Atualizar versão / atividade
    Api-->>Client: 204, tokens anteriores rejeitados nas próximas validações
```

JWT HS256 dura 15 minutos. Logout é global. Uma requisição já autenticada pode estar em andamento quando outra revoga o token. Identity mantém o hashing de senha; o projeto não implementa algoritmo próprio. [ADR-002](etapa-1/adr/002-autenticacao-e-autorizacao.md).

## Criação de transferência

```mermaid
sequenceDiagram
    actor Client as Cliente
    participant Api as TransfersController
    participant App as TransfersService
    participant Store as TransferStore
    participant SQL as SQL Server
    Client->>Api: POST /api/v1/transfers + Bearer + Idempotency-Key
    Api->>App: DTO validado e identidade autenticada
    App->>App: Validar valor, data, IDs e comando canônico
    App->>Store: Transferência própria, chave e hash
    Store->>SQL: Procurar resposta idempotente do proprietário
    alt Chave existente
        Store-->>Api: Replay original ou conflito de payload
        Api-->>Client: 201 original ou 409
    else Nova chave
        Store->>SQL: BEGIN RepeatableRead
        Store->>SQL: Ler contas próprias em ordem e conferir atividade/abertura
        Store->>SQL: Persistir uma Transfer e resposta idempotente
        Store->>SQL: COMMIT
        Api-->>Client: 201 + Location + ETag
    end
```

A transferência é **um registro**, sem criar duas receitas/despesas. Os saldos e extratos projetam saída/entrada de sinais opostos. Colisões idempotentes concorrentes são resolvidas pelo índice único e recuperação da resposta vencedora; falhas não confirmam metade da operação. Não há coluna de saldo materializado. Cancelamento usa `DELETE` com `If-Match`, permanece lógico e retira os dois efeitos. [ADR-005](etapa-1/adr/005-transferencias.md) e [ADR-007](etapa-1/adr/007-concorrencia-e-idempotencia.md).

## Consistência das leituras

Filtros, agregações, ordenação e paginação são executados no SQL Server. Respostas multiquery de listagens, extratos e relatórios usam `SnapshotReadSession` para manter propriedade, contagem, itens e totais na mesma visão.

A sessão física permanece aberta até encerrar/descartar a transação e restaurar ReadCommitted. A limpeza independe do token cancelado e tem timeout limitado; falha de restauração invalida somente o pool correspondente. Não há RCSI global, fallback inconsistente ou `ClearAllPools`. O provisionamento administrativo habilita `ALLOW_SNAPSHOT_ISOLATION`; readiness verifica sua presença sem alterar o banco.

Snapshot vale **dentro de uma resposta**, não entre requisições ou páginas independentes. Saldos históricos refletem os registros atualmente válidos, incluindo retroativos, exclusões e cancelamentos. [ADR-004](etapa-1/adr/004-calculo-de-saldos.md).

## Infraestrutura Docker local

```mermaid
flowchart LR
    Client["Cliente: HTTPS localhost:5443"] --> Api["API não root: HTTPS 8443"]
    Cert["PFX/CRT locais"] -. "mount somente leitura" .-> Api
    subgraph Network["Rede Compose privada"]
        Api --> SQL["SQL Server 2022 Developer"]
        Provision["Ferramenta de provisionamento"] --> SQL
        Migrate["Ferramenta de migrations explícitas"] --> SQL
    end
    SQL --> Volume["Volume sql-data"]
    LocalSQL["Host: loopback 14333"] --> SQL
```

Provisionamento e migrations são serviços temporários do perfil `tools`, usando a mesma imagem da API e credenciais distintas. O processo normal da API usa apenas a identidade SQL restrita e **não migra no startup**. SQL e HTTPS são publicados somente no loopback do host. A rede Compose não equivale a uma infraestrutura de produção.

O Dockerfile é multi-stage: SDK no build, ASP.NET no runtime e usuário não root. As validações descartáveis usam identificadores próprios e não compartilham o volume do desenvolvimento. [Instalação](guia-de-instalacao.md) e [segurança operacional](etapa-8/seguranca-e-operacao.md).

## Decisões e limites

- Decimal e validação do token JSON antes de persistir evitam aceitar frações de centavo por arredondamento do banco.
- `RowVersion`/`If-Match` impede sobrescrita silenciosa; idempotência persistida trata repetição de criação. São garantias distintas.
- FKs compostas e consultas por proprietário reforçam a compatibilidade entre usuário, conta e categoria.
- Saldo calculado reduz divergência entre registros e acumuladores, com custo de leitura avaliado nas medições sintéticas.
- Sem cache distribuído, filas, integração bancária ou serviços externos. Otimizações futuras dependem de evidência.

Os diagramas descrevem a baseline publicada; a preparação documental da 8C não altera a arquitetura.
