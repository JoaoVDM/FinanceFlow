# FinanceFlow

[![Build and test](https://github.com/JoaoVDM/FinanceFlow/actions/workflows/build.yml/badge.svg)](https://github.com/JoaoVDM/FinanceFlow/actions/workflows/build.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

API REST para gestão financeira pessoal, desenvolvida como projeto de portfólio backend em **C# e .NET 10**. Registra contas, receitas, despesas e transferências, calcula saldos e explica os resultados por período e categoria.

O foco técnico é preservar precisão monetária, isolamento entre usuários e consistência financeira sob concorrência. **Projeto demonstrativo, exclusivamente com dados fictícios; sem aprovação para uso com dados financeiros reais ou operação pública.**

## Funcionalidades

- Cadastro, login JWT, perfil, alteração de senha, logout global e desativação do usuário.
- Contas e categorias próprias, com desativação que preserva o histórico.
- Receitas e despesas com filtros, paginação, edição e exclusão lógica.
- Transferências entre contas próprias, com criação idempotente e cancelamento lógico.
- Saldos por data e extratos reconciliados com quatro naturezas de movimento.
- Resumo financeiro e totais por categoria, com filtros de período e conta.
- Concorrência otimista por `RowVersion`/`If-Match` e leituras consistentes em Snapshot.

Somente **BRL**. Transferências e saldos iniciais não são receitas ou despesas. Retroativos válidos e exclusões recalculam os resultados históricos; não há histórico temporal completo das alterações.

## Tecnologias

| Área | Implementação |
|---|---|
| API | C#, .NET 10, ASP.NET Core, OpenAPI e Swagger UI |
| Persistência | EF Core 10, Microsoft.Data.SqlClient, SQL Server 2022 |
| Identidade | ASP.NET Core Identity e JWT Bearer HS256 |
| Testes | xUnit v3, Microsoft.Testing.Platform, WebApplicationFactory e Testcontainers.MsSql |
| Execução e CI | Docker, Docker Compose e GitHub Actions |

Versões fixadas em [global.json](global.json), [pacotes centrais](Directory.Packages.props), [Dockerfile](Dockerfile) e [Compose](compose.yaml). Veja as [versões verificadas e requisitos](docs/guia-de-instalacao.md#pré-requisitos).

## Arquitetura

Monólito modular organizado por funcionalidades e camadas, com princípios de **Clean Architecture**. As dependências de código apontam para as regras de negócio; controllers não acessam o DbContext.

```mermaid
flowchart LR
    Client["Cliente HTTPS"] --> Api["API"]
    Api --> Application["Application"]
    Application --> Domain["Domain"]
    Application -. "interfaces de leitura e escrita" .-> Infrastructure["Infrastructure"]
    Infrastructure --> SQL["SQL Server"]
```

O diagrama mostra o **fluxo de execução**. A Application referencia somente Domain; Infrastructure implementa suas interfaces. [Dependências reais e demais diagramas](docs/arquitetura.md).

```text
src/
  FinanceFlow.Api/             HTTP, autenticação, erros e composição
  FinanceFlow.Application/     Casos de uso e contratos específicos
  FinanceFlow.Domain/          Entidades e invariantes financeiras
  FinanceFlow.Infrastructure/  Identity, JWT, EF Core e SQL Server
tests/                        Domain, Application e Integration
tools/FinanceFlow.QueryAnalysis/
scripts/                      Configuração e validações operacionais
docs/                         Guias, ADRs e evidências por entrega
```

## Instalação e execução

O caminho local validado usa **Windows PowerShell 5.1 e Docker Desktop com Linux containers**. O inicializador cria segredos e certificado próprios; não instala confiança no Windows.

```powershell
git clone https://github.com/JoaoVDM/FinanceFlow.git
Set-Location FinanceFlow
& .\scripts\Initialize-LocalEnvironment.ps1
docker compose up -d --wait sqlserver
docker compose build api
docker compose --profile tools run --rm provision
docker compose --profile tools run --rm migrations
docker compose --profile tools run --rm provision
docker compose up -d --no-build --wait api
```

Execute em **instalação nova**, com portas 5443/14333 livres. O inicializador recusa sobrescrever `.env`/PFX. Migrations e provisionamento são explícitos; não acontecem no startup normal da API. Consulte o [guia completo](docs/guia-de-instalacao.md) antes de configurar um ambiente existente.

- Swagger: <https://localhost:5443/swagger/index.html> — somente Development.
- OpenAPI: <https://localhost:5443/openapi/v1.json> — somente Development.
- Saúde: `/health/live` e `/health/ready`.

O navegador pode solicitar confiança no certificado autoassinado. Para validar TLS sem desabilitá-lo:

```powershell
curl.exe --cacert .local/certs/api.crt https://localhost:5443/health/ready
```

Para encerrar preservando os dados: `docker compose down`, **sem `-v`**. Ambientes descartáveis de validação usam recursos próprios; não devem compartilhar o ambiente persistente.

## Demonstração financeira

O [guia de demonstração](docs/demonstracao.md) percorre cadastro, login e todas as consultas financeiras com dados fictícios.

| Cenário | Resultado |
|---|---:|
| Aberturas das contas A/B | R$ 5.000,00 / R$ 2.000,00 |
| Receita / despesas | R$ 4.500,00 / R$ 500,00 |
| Transferência A → B | R$ 1.000,00 |
| Resultado financeiro | **R$ 4.000,00** |
| Saldos finais A/B | **R$ 8.000,00 / R$ 3.000,00** |
| Soma dos saldos | **R$ 11.000,00** |

A soma dos saldos é uma reconciliação do exemplo; não existe endpoint de patrimônio consolidado. [Referência navegável da API](docs/referencia-api.md).

## Testes e qualidade

**900 testes funcionais aprovados**: 116 Domain, 189 Application e 595 Integration. A integração usa **SQL Server real**; Docker indisponível não é convertido em sucesso ou skip.

A baseline publicada `5ad8348` tem [CI #19 aprovada](https://github.com/JoaoVDM/FinanceFlow/actions/runs/47684284457): 900/900 testes, build Release sem erros/warnings, 40/40 regressões NuGet, auditoria de dependências e build da imagem aprovados. As evidências também incluem 22 controles do orquestrador de clone e 32 cenários de desempenho. Não há percentual de cobertura ou capacidade de produção alegados. Essa CI valida o commit publicado, não os ajustes documentais posteriores de encerramento.

```powershell
dotnet restore FinanceFlow.slnx --configfile NuGet.Config
dotnet build FinanceFlow.slnx --configuration Release --no-restore
dotnet test FinanceFlow.slnx --configuration Release --no-build --no-restore
```

A reprodução da 8B foi aprovada por **evidências compostas**: a execução real das etapas e a recuperação complementar da limpeza. A execução original mantém saída 1/`completed=false`; não se afirma execução integral do orquestrador final com saída zero. [Qualidade, desempenho e rastreabilidade](docs/qualidade-e-testes.md).

## Segurança e limites

JWT com revogação, autorização por proprietário, HTTPS, `no-store`, erros seguros, limites de requisição e separação dos privilégios SQL. A última auditoria externa do clone não identificou advisories no grafo consultado em 04/12/2026; isso não garante ausência permanente de vulnerabilidades.

Sem frontend, integração bancária, importação automática, MFA, recuperação de senha/e-mail, backups operacionais comprovados, hospedagem pública ou SLA. A API não movimenta dinheiro real nem declara conformidade regulatória. [Segurança e operação](docs/etapa-8/seguranca-e-operacao.md).

## Documentação

| Para consultar | Documento |
|---|---|
| Entender as camadas e fluxos | [Arquitetura](docs/arquitetura.md) |
| Configurar Docker ou Kestrel | [Instalação](docs/guia-de-instalacao.md) |
| Usar rotas, filtros e headers | [Referência da API](docs/referencia-api.md) |
| Reproduzir o cenário fictício | [Demonstração](docs/demonstracao.md) |
| Examinar garantias e evidências | [Qualidade e testes](docs/qualidade-e-testes.md) |
| Revisar a evolução técnica | [Roadmap](docs/etapa-1/backlog-e-roadmap.md), [ADRs](docs/etapa-1/README.md) e [Etapa 8](docs/etapa-8/README.md) |
| Revisar material de apresentação | [Portfólio](docs/portfolio/vitrine-dev.md) |
| Consultar a v1.0.0 preparada | [Notas e checklist de publicação](docs/release/v1.0.0.md) |

## Autor e licença

Desenvolvido por **[João Vitor Domene Maganini](https://github.com/JoaoVDM)** como portfólio backend .NET. Licenciado sob a **[MIT](LICENSE)**. Copyright (c) 2026 João Vitor Domene Maganini. Dependências e imagens de terceiros mantêm seus próprios termos.

**Etapas 1–7 e entregas 8A, 8B e 8C oficialmente concluídas: roadmap original do MVP encerrado.** A 8C e a licença MIT foram publicadas em `5ad8348`, com CI #19 Success. O autor informou revisão visual do repositório e dos diagramas sem problemas e reconhecimento da MIT pelo GitHub. A **v1.0.0 está aprovada e preparada, ainda sem tag ou GitHub Release publicada**; essas ações exigem autorização própria.
