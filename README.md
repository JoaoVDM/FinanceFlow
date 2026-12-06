# FinanceFlow API

API REST de gestão financeira pessoal desenvolvida como portfólio profissional de backend em C# e ASP.NET Core. A evolução prioriza regras financeiras confiáveis, isolamento entre usuários e testes automatizados.

## Estado do projeto

**Estado atual — Entrega 8B:** baseline **main@7f448b33aef7a1dd4dc0c5fb794537b5f370ffd2**, `fix: ensure dependency audit compatibility with PowerShell 7`. A **8A está oficialmente concluída**, com **GitHub Actions #17 / 46341351823 — Success**. A auditoria de 06/12/2026 **aprovou tecnicamente a 8B para commit**: clone real dessa baseline, configuração independente, Compose exclusivo, **900/900 testes**, **40/40 regressões NuGet**, auditoria real de oito projetos, HTTPS e reconciliação financeira preservada após reinicializações. As duas falhas do orquestrador local foram corrigidas; **22/22 controles** passaram em Windows PowerShell 5.1. A segunda execução terminou com **saída 1 somente pela limpeza do workspace**, posteriormente removido pelo helper corrigido e com recuperação registrada separadamente. As evidências compostas comprovam os critérios; não houve execução integral do orquestrador final com saída zero nem alteração retroativa do resultado original. O [orquestrador](scripts/Test-CleanClone.ps1) ainda não integra a baseline clonada. Ambiente persistente e evidências anteriores preservados. **8B não publicada e oficialmente aberta até publicação autorizada e aprovação da próxima CI; 8C pendente.** Consulte [resultados, histórico e parecer da 8B](docs/etapa-8/entrega-8b-validacao.md).

```powershell
& C:\FinanceFlow\scripts\Test-CleanClone.ps1 -SelfTest
& C:\FinanceFlow\scripts\Test-CleanClone.ps1 -ExpectedCommit 7f448b33aef7a1dd4dc0c5fb794537b5f370ffd2
```

Etapas 1, 2 e 3 concluídas e publicadas. O usuário confirmou, após as últimas correções, build de sete projetos sem erros/warnings, 73 testes aprovados, 22 verificações HTTPS Development, três Production e GitHub Actions 43439337019 com Success no commit 29fe1c0. São evidências externas, registradas em [docs/etapa-3](docs/etapa-3/validacao.md).

A Entrega A da Etapa 4 está concluída e validada externamente pelo usuário: 151 testes aprovados, build de sete projetos sem erros/warnings, migration aplicada, permissões verificadas e API Docker healthy. Os scripts HTTPS de identidade (22 verificações) e contas passaram; em Production, readiness respondeu 200 e OpenAPI/Swagger 404. A Entrega A foi publicada no commit `5a13762`; o usuário confirmou GitHub Actions `43559125753` com **Success**. Essas são evidências externas do commit publicado, anteriores à [refatoração de legibilidade](docs/etapa-4/refatoracao-legibilidade.md), cuja validação é registrada separadamente. A Entrega C foi posteriormente validada externamente, conforme registro abaixo. Veja [escopo](docs/etapa-4/README.md) e [evidências externas e histórico do sandbox](docs/etapa-4/entrega-a-validacao.md). Esta API é um portfólio, sem prontidão operacional de produto financeiro público.

A refatoração foi publicada em **9c938c8**, com GitHub Actions **43564544104 — Success**, conforme evidência fornecida pelo usuário. Essa é a baseline da Entrega B e não comprova as alterações locais posteriores.

A **Entrega B — Categorias Financeiras** está implementada e foi validada externamente pelo usuário em **14/11/2026**: 216 testes aprovados, 0 falhas e 0 ignorados, incluindo SQL Server/Testcontainers; a auditoria posterior concluiu a restauração e não identificou vulnerabilidades conhecidas nos sete projetos nas fontes consultadas. Os testes apresentaram avisos NU1900; não se afirma novo build totalmente sem warnings. O usuário confirmou sua publicação em `64b32d3` e GitHub Actions `43642389840 — Success`; essas evidências não cobrem a Entrega C local. As evidências não confirmam aplicação a banco persistente; resultados externos e histórico do Docker inacessível no sandbox em [entrega-b-validacao](docs/etapa-4/entrega-b-validacao.md).

A **Entrega C — Edição, atividade e concorrência** está implementada e validada externamente pelo usuário no PowerShell com Docker/SQL Server/Testcontainers: **311 testes aprovados, 0 falhas e 0 ignorados**. PUT/PATCH de contas e categorias exigem If-Match forte e retornam 204 com novo ETag. Toda gravação aceita, inclusive sem mudança de valores, executa UPDATE condicionado à rowversion. Não há nova migration; a API recebe UPDATE somente nas colunas editáveis. A revisão estática final dos 34 arquivos foi aprovada, sem problemas bloqueantes. Na consulta NuGet externa, os sete projetos foram apresentados sem pacotes vulneráveis identificados, mas houve avisos NU1900 por indisponibilidade do índice de vulnerabilidades; a auditoria não é conclusiva. O histórico de bloqueio do Docker no sandbox foi preservado. A entrega permanece local, sem nova CI aprovada. Veja [evidências e procedimento externo](docs/etapa-4/entrega-c-validacao.md).

A baseline da **Etapa 5A** é `76e909b`, na branch `main`: o usuário confirmou a publicação da Etapa 4, 311 testes locais aprovados e CI aprovada. Essa confirmação é posterior ao fechamento histórico acima e não comprova as alterações locais da Entrega 5A. Posteriormente, o usuário validou a suíte completa de 5A no PowerShell com Docker/SQL Server/Testcontainers: **386 testes aprovados, 0 falhas e 0 ignorados**. A revisão consolidada dos 32 arquivos foi aprovada, sem problemas bloqueantes. O histórico de Docker inacessível no sandbox foi preservado; os avisos NU1900 mantêm a auditoria de vulnerabilidades inconclusiva. Não há aprovação de CI ou publicação de 5A confirmada. Veja [escopo e evidências](docs/etapa-5/README.md).

A **Entrega 5A foi posteriormente publicada em `f9e7d12`**, com 386 testes locais aprovados e GitHub Actions workflow **#7 aprovado**, conforme confirmação do usuário. Essa é a baseline de 5B; não comprova as alterações locais seguintes.

A **Entrega 5B — Edição e exclusão lógica de transações** está implementada localmente e validada externamente pelo usuário no PowerShell com SQL Server/Testcontainers: **461 testes aprovados, 0 falhas e 0 ignorados**, em aproximadamente 1m39s. PUT/DELETE exigem JWT e If-Match forte, retornam 204 sem corpo e novo ETag. A revisão técnica consolidada dos 22 arquivos contra `f9e7d12` foi aprovada, sem problemas bloqueantes. O histórico de 285 aprovações e 176 falhas na fixture Docker do sandbox permanece registrado separadamente. A auditoria NuGet continua inconclusiva pelos NU1900; não há publicação ou CI aprovada de 5B. Veja [escopo, regras e evidências de 5B](docs/etapa-5/entrega-5b-validacao.md).

Posteriormente, o usuário confirmou **5B publicada em `b548f4f` e CI #8 — Success**, com 461 testes locais aprovados. Essa é a baseline da **Entrega 5C — Consolidação financeira**. A revisão inicial acrescentou 16 casos SQL, sem novos endpoints, schema, migrations ou dependências. A primeira execução externa teve **475 aprovados, duas falhas e 0 ignorados**; após corrigir o tratamento de deadlock encapsulado pelo EF no POST e a instrumentação do teste de overflow, o usuário confirmou **477 aprovados, 0 falhas e 0 ignorados**, em **1m50s**, no PowerShell com Docker/SQL Server/Testcontainers. A auditoria consolidada dos oito arquivos foi aprovada sem problemas bloqueantes. O histórico do Codex permanece separado: build final com cinco NU1900 e regressão no sandbox com **285 aprovados, 192 falhas na fixture Docker e 0 ignorados**. A auditoria NuGet continua inconclusiva pelos NU1900. A Etapa 5 permanece oficialmente aberta até publicação autorizada e CI de 5C aprovada. Veja [cobertura, histórico e evidências de 5C](docs/etapa-5/entrega-5c-validacao.md).

A Etapa 5 foi posteriormente concluída/publicada em **f0969b8**, com **477 testes locais aprovados e CI #9 aprovada**, conforme confirmação do usuário. Essa é a baseline da **Entrega 6A — Transferências**, agora validada externamente em Docker Linux e **aprovada para commit**: **557 aprovados, zero falhas, zero ignorados, zero erros de runner e saída zero** na execução `20261120-224229-183-17da7b`, cujos três XMLs foram conferidos pelo Codex. O histórico do sandbox permanece separado: 327 aprovados/230 falhas na fixture Docker e tentativa posterior com 217 aprovações antes do bloqueio do módulo de integração pelo Controle de Aplicativo (`0x800711C7`). As execuções externas intermediárias de 555/557 e 556/557 e as duas correções de preparação/instrumentação estão documentadas. A 6A permanece local, sem publicação/CI aprovada; a auditoria NuGet anterior continua inconclusiva. Consulte [escopo e evidências de 6A](docs/etapa-6/README.md).

Estado posterior à auditoria de 6A: o usuário confirmou sua publicação em **6050035**, com **557 testes aprovados** e CI **44857771237 — success**. A **6B — Cancelamento lógico de transferências** teve **603 aprovados, zero falhas, zero ignorados e zero erros do runner** na execução externa **20261121-001714-582-bfda5d** (116 Domain, 115 Application, 372 Integration), com XMLs/códigos conferidos pelo Codex. A auditoria posterior encontrou o P2 de classificação SQL nas consultas. A correção preservou os 603 casos e acrescentou dez; a primeira execução externa dos 613 apresentou 611 aprovações e duas falhas na expectativa do tipo da exceção de deadlock, corrigida somente no teste. No sandbox após o P2 houve **228 aprovados e 269 falhas de fixture Docker**, com os 116 Domain bloqueados pelo Smart App Control; após o ajuste da asserção, 115 Application passaram, com Domain e Integration bloqueados no carregamento.

**Histórico da auditoria de 6B em 21/11:** o usuário concluiu a execução Docker Linux/SQL Server/Testcontainers **20261121-020304-418-94cdd6**, com **613/613 aprovados (116 Domain, 115 Application, 382 Integration), zero falhas, ignorados e erros do runner**. O Codex conferiu os três XMLs e as saídas zero de restore/build/módulos/Docker, incluindo os dois casos P2 anteriormente falhos e suas verificações posteriores. A auditoria final aprovou o commit. O histórico do sandbox e a auditoria NuGet inconclusiva foram preservados. Veja [correção, cobertura e evidências da 6B](docs/etapa-6/entrega-6b-validacao.md).

**Estado posterior — 22/11:** o usuário confirmou **6B publicada em 1cfb556**, com os mesmos 613 aprovados e **CI #11, execução 44870149140 — success**. A **6C foi implementada localmente**, acrescentando listagem de transferências e extratos Snapshot com reconciliação. Restore/build passaram; foram descobertos **715 testes: 383 aprovados, 332 falhas de fixture Docker e zero ignorados no sandbox**. Naquele momento, a validação SQL externa e a auditoria final estavam pendentes. Veja [contratos, consistência e validação da 6C](docs/etapa-6/entrega-6c-validacao.md).

**Encerramento técnico do P2 — 26/11:** após a validação externa inicial de **715/715**, a auditoria identificou isolamento Snapshot residual no pool. A correção acrescentou 26 casos; a execução intermediária **20261125-234414-181-bbd8c2** teve **739/741**, com duas falhas na expectativa do tipo CLR do cancelamento, corrigidas exclusivamente no teste. A execução externa final do usuário, **20261126-002527-480-4b4fce**, comprovou **741/741: 116 Domain, 149 Application e 476 Integration**, três XMLs completos, zero falhas/ignorados/erros do runner e saídas zero de restore/build/módulos/Docker. O Codex conferiu os relatórios e a preservação nominal dos 715 casos. O P2 está encerrado e a **6C aprovada para commit**, sem publicação ou CI própria aprovada. O histórico do sandbox e a auditoria NuGet inconclusiva permanecem separados.

**Estado posterior — 7A:** o usuário confirmou a **6C publicada em d303fc2**, com **CI #12 / 45751367056 — Success**, encerrando a Etapa 6. Confirmou também SQL Server/API Healthy no ambiente persistente atualizado e validação manual por HTTPS de cadastro/login/JWT e finanças até extrato, com dados fictícios preservados. Essas são evidências externas da baseline, não validação da 7A. O **resumo financeiro da 7A foi implementado localmente**; a suíte passou a **798 testes**, com 57 novos. No sandbox, restore/build passaram com cinco NU1900; **404 testes passaram, 394 falharam na fixture Docker e zero foram ignorados**. Esse histórico local permanece separado dos resultados externos abaixo. Veja [escopo e resultados da Etapa 7](docs/etapa-7/README.md).

**Auditoria final da 7A — 26/11:** a primeira execução externa **20261126-023548-931-084230** teve **795/798**, com três falhas de instrumentação: substituição ampla de Amount causava SQL 8155 em vez de overflow 8115; @@SPID smallint era lido como Int32 nos dois casos de pooling. Foram corrigidos somente os dois testes e sua documentação, preservando produção e os demais arquivos por hashes. A execução externa final do usuário, **20261126-214221-889-68195a**, comprovou **798/798: 116 Domain, 166 Application, 516 Integration**, três XMLs completos, zero falhas/ignorados/erros do runner e saídas zero de restore/build/módulos/Docker. O Codex confirmou nomes e multiplicidades dos 741 casos anteriores, os 57 adicionais e as asserções posteriores das três correções. **7A APROVADA PARA COMMIT**, sem achado bloqueante; continua não publicada e sem CI própria aprovada. A auditoria NuGet permanece inconclusiva.

**Histórico — 7B:** após aquela auditoria, a **7A foi publicada em c6369fc**, com **CI #13 / 45919727200 — Success**, conforme confirmação do usuário. A 7B acrescentou o relatório por categoria e 60 testes, totalizando **858**. A primeira execução externa do usuário, **20261126-222947-267-8d877f**, aprovou **858/858: 116 Domain, 189 Application, 553 Integration**, zero falhas/ignorados/erros do runner e saídas zero de restore/build/módulos/Docker. A comparação dos XMLs preservou os 798 casos anteriores por nomes e multiplicidades, com exatamente 60 novos. A auditoria aprovou a 7B para commit; naquela data publicação/CI ainda eram pendentes. Sua publicação posterior e o estado atual da 7C estão registrados abaixo. Containers persistentes foram preservados; a Etapa 8 não foi iniciada.

## Requisitos e instalação

**Estado posterior — Etapa 8A:** o usuário confirmou a **7C publicada em `7e736f5`**, com **GitHub Actions #15 / 45943711591 — Success**, encerrando oficialmente as Etapas 1 a 7. Baseline: **887/887** (116 Domain, 189 Application, 582 Integration); a medição anterior concluiu 32 cenários/160 amostras/64 planos reais sem novo índice. A **8A está implementada localmente**, com correções de privacidade dos logs, `no-store` em toda a API e exclusão de configurações/credenciais locais do build Docker. A suíte passou a **900 testes** (13 novos de Integration). No sandbox: restore/build aprovados com NU1900; **441 aprovados, 459 falhas de fixture Docker, zero ignorados**. A auditoria NuGet permanece **inconclusiva** e a imagem requer validação externa isolada; nenhuma publicação ou nova CI é atribuída à 8A. Veja [escopo e evidências](docs/etapa-8/entrega-8a-validacao.md) e [limitações operacionais](docs/etapa-8/seguranca-e-operacao.md). **8B e 8C pendentes.** Ambiente persistente preservado; API continua demonstrativa, somente com dados fictícios.

Validação externa da 8A, em procedimentos separados que preservam os históricos:

```powershell
& C:\FinanceFlow\scripts\Test-DockerSuite.ps1
& C:\FinanceFlow\scripts\Test-DependencyAudit.ps1
& C:\FinanceFlow\scripts\Test-OperationalImage.ps1
```

O primeiro exige **900/900** nos três módulos; o segundo consulta nuget.org para pacotes diretos/transitivos e falha se a auditoria for inconclusiva; o terceiro constrói tag diagnóstica única e usa somente SQL/API/rede/volume descartáveis próprios, sem iniciar o Compose persistente. A validação real do workflow alterado permanece futura.

**Auditoria final da 8A — 28/11:** os artefatos externos foram conferidos: **900/900** em `20261128-002919-177-53f26d`, todos os **887 anteriores preservados**, auditoria NuGet concluída em `20261128-004426-299-7adc0079` (105 pares pacote/versão, sem advisories identificados nessa consulta) e validação operacional da imagem com saída zero em `20261128-005826-715-6ba5644d`, incluindo recuperação do SQL e limpeza dos recursos próprios. A pendência histórica de acesso à fonte NuGet está encerrada por essa evidência, sem declaração de ausência absoluta de vulnerabilidades. Contudo, **a 8A não está aprovada para commit**: foi reproduzido um **P2 no validador dos relatórios NuGet**, que aceita JSON estruturalmente incompleto com `completed=true`. Os relatórios reais apresentados estão completos e continuam válidos; o controle do procedimento precisa ser corrigido separadamente. Nesta auditoria somente documentação foi alterada. Veja [evidências, achado e proposta](docs/etapa-8/entrega-8a-validacao.md#auditoria-técnica-final--28112026). 8A não publicada, CI nova ainda não executada; 8B/8C pendentes.

**Correção posterior do P2:** o validador agora confere projetos da solução/ferramenta, frameworks avaliados pelo MSBuild, inventários contra o grafo restaurado e relatórios/advisories oficiais. A regressão offline versionada passou **37/37**, e o replay dos JSONs externos também **37/37**, em Windows PowerShell5.1. Não houve nova consulta NuGet, repetição dos900 testes ou do Docker; as evidências anteriores estão preservadas. A CI passou a executar a regressão antes da auditoria real. **Revalidação externa do procedimento corrigido ainda pendente; 8A não aprovada para commit.**

**Parecer complementar da 8A — 29/11/2026:** o P2 de integridade foi **encerrado** pela conferência das novas evidências externas do usuário. A regressão `20261128-020812-783-345a6443` aprovou **37/37**: quatro controles legítimos aceitos e 33 inválidos rejeitados com saída não zero, `completed=false` e diagnóstico correspondente. A auditoria NuGet real `20261128-021033-968-991efc61`, com SDK **10.0.404**, cobriu os sete projetos da solução e QueryAnalysis, todos em `net10.0`: **259 ocorrências e 105 pares únicos pacote/versão**, inventários completos, 15 códigos de saída zero, `completed=true`, `reportsValidated=true` e nenhum NU1900–NU1905 ou advisory identificado nessa consulta. Os **900/900** funcionais e a validação operacional com 39 saídas zero permanecem válidos e preservados por hashes; nenhum procedimento aprovado foi repetido nesta conferência. **8A aprovada tecnicamente para commit, ainda não publicada.** PowerShell 5.1 foi comprovado; PowerShell 7/Linux e o workflow alterado dependem da futura CI, sem aprovação antecipada da #16. **8B e 8C continuam pendentes.** Consulte o [parecer e a matriz final](docs/etapa-8/entrega-8a-validacao.md#parecer-técnico-complementar-e-encerramento-do-p2--29112026); o resultado NuGet não representa ausência absoluta de vulnerabilidades.

**Publicação da 8A e correção da CI #16:** a entrega foi publicada em **`b912335`**, mas permanece oficialmente aberta. A [execução 46328204509](https://github.com/JoaoVDM/FinanceFlow/actions/runs/46328204509/job/141551760402) falhou na regressão offline em PowerShell 7/Linux (**3/37**); os estágios posteriores não foram executados. O validador rejeitava a conversão automática de `@updated` para `DateTime`. A correção local aceita representações de data somente nesse campo, mantém os controles de integridade e acrescenta três casos de timestamp: **40/40 em Windows PowerShell 5.1**, também **40/40 no replay histórico**. A reprodução sintética com Json.NET confirmou a causa; ela não substitui a execução nativa Linux. Docker/WSL estão inacessíveis no sandbox e a nova tentativa real NuGet falhou por conectividade, sem invalidar as consultas externas anteriores. **Validação Linux externa obrigatória antes do próximo commit; 8A não concluída, 8B/8C pendentes.** Veja [diagnóstico, resultados e comando Linux descartável](docs/etapa-8/entrega-8a-validacao.md#compatibilidade-powershell-7linux--correção-da-ci-16).

**Encerramento da correção de compatibilidade:** a execução externa `.local/8a-nuget-linux-results/0ebbdf1185b449588b225f41458f62db`, identificada pelo resumo, confirmou **40/40 em PowerShell 7.6.10/Linux**, com cinco controles positivos e 35 negativos, códigos e diagnósticos individuais conferidos. Complementa os **40/40 em Windows PowerShell 5.1**, incluindo replay histórico. A nova auditoria real `.local/8a-nuget-results/20261129-230655-526-0c48487a` concluiu com **15 códigos zero**, `completed=true` e `reportsValidated=true`: oito projetos em `net10.0`, **259 ocorrências/105 pares únicos**, sem advisories identificados nessa consulta. Os **900/900** funcionais e a validação operacional com 39 saídas zero permanecem válidos e preservados por hashes; nenhuma validação foi repetida nesta conferência. **Correção aprovada tecnicamente para commit. A 8A permanece oficialmente aberta até a próxima CI integralmente aprovada; 8B/8C pendentes.** Consulte o [parecer e a distinção entre evidências observadas e informações da execução fornecidas pelo usuário](docs/etapa-8/entrega-8a-validacao.md#encerramento-da-correção-de-compatibilidade--evidências-externas).

```powershell
& C:\FinanceFlow\scripts\Test-DependencyAuditRegression.ps1
& C:\FinanceFlow\scripts\Test-DependencyAudit.ps1
```

- .NET SDK estável da faixa 10.0.4xx; global.json aceita patches dessa faixa, incluindo 10.0.404.
- Git e um editor como VS Code.
- Acesso HTTPS ao NuGet para restaurar dependências.
- Docker Desktop com Engine Linux/WSL 2 acessível e recursos para SQL Server x64. Os testes obrigatórios usam Testcontainers.MsSql e falham se Docker estiver indisponível.

Instale o SDK pelo [site oficial do .NET](https://dotnet.microsoft.com/download/dotnet/10.0) e confirme `dotnet --version`. No PowerShell, a partir da pasta do projeto:

```powershell
dotnet restore FinanceFlow.slnx --configfile NuGet.Config
dotnet build FinanceFlow.slnx --configuration Release --no-restore
dotnet test FinanceFlow.slnx --configuration Release --no-build --no-restore
```

NuGet.Config usa somente a fonte pública nuget.org e mantém os pacotes em `.local/packages`, ignorado pelo Git. Versões diretas são fixadas em Directory.Packages.props. Não há instalação de ferramentas globais.

## Ambiente local, segredos e HTTPS

Gere segredos criptográficos e um certificado localhost de 30 dias, sem alterar o repositório de certificados ou a confiança do Windows:

```powershell
./scripts/Initialize-LocalEnvironment.ps1
```

O script Windows PowerShell cria `.env`, `.local/certs/api.pfx` e `.local/certs/api.crt`, todos ignorados pelo Git. Não sobrescreve um ambiente existente. Não imprima esses valores, não execute `docker compose config` sem `--quiet` em logs públicos e não apague volumes para resolver problemas de senha. O arquivo `.env.example` contém apenas nomes e valores vazios.

Segredos locais: MSSQL_SA_PASSWORD, MIGRATION_DB_PASSWORD, API_DB_PASSWORD, JWT_SIGNING_KEY_BASE64 e HTTPS_CERTIFICATE_PASSWORD. A chave JWT é Base64 de 32 bytes aleatórios. A API exige Database:ConnectionString, Jwt:Issuer, Jwt:Audience e Jwt:SigningKeyBase64 válidos; falha na inicialização se faltarem. A configuração é fornecida por variáveis de ambiente com `__`; senhas não entram nos appsettings.

## SQL Server, provisionamento e migrations explícitas

```powershell
docker compose config --quiet
docker compose up -d sqlserver
docker compose build
docker compose run --rm provision
docker compose run --rm migrations
docker compose run --rm provision
docker compose up -d api
```

Os serviços de ferramentas têm perfil próprio e são acionados explicitamente. O segundo provisionamento concede acesso aos objetos após a migration. Não há migration automática no startup da API. Nenhum passo apaga volumes ou redefine senhas de logins já existentes.

O SQL usa um volume nomeado e porta `127.0.0.1:14333`; a API usa o host interno `sqlserver`, nunca sa. Há três identidades separadas: administrador apenas no provisionamento, FinanceFlowMigrator para DDL e FinanceFlowApi para SELECT/INSERT/UPDATE em AspNetUsers, SELECT em __EFMigrationsHistory e SELECT/INSERT em FinancialAccounts/Categories/IdempotencyRecords/FinancialTransactions/Transfers. UPDATE financeiro permanece restrito às colunas editáveis de contas/categorias da Entrega C e às nove colunas de transações da Entrega 5B, documentadas abaixo. Transfers não recebe UPDATE/DELETE na 6A; IdempotencyRecords continua sem UPDATE/DELETE; a API não recebe DELETE financeiro, DDL ou credenciais administrativas. O provisionamento rejeita privilégios excessivos, sem remover permissões existentes silenciosamente.

Imagem SQL fixada: `mcr.microsoft.com/mssql/server:2022-CU22-GDR1-ubuntu-22.04`, SQL Server 2022 Developer. Tag confirmada no registro oficial e execução healthy confirmada na validação externa. A revisão da atualização de segurança mais recente continua necessária antes de exposição pública. Este pin serve ao ambiente local reproduzível, não declara a imagem atualizada para publicação. SQL usa criptografia com certificado do contêiner aceito apenas no ambiente local; em hospedagem, use validação de certificado adequada.

## Executar a API em Kestrel no host

Com SQL provisionado, carregue somente as configurações da aplicação no processo PowerShell atual:

```powershell
./scripts/Use-LocalEnvironment.ps1
dotnet run --project src/FinanceFlow.Api --launch-profile https
```

O perfil HTTPS e o Compose usam `https://localhost:5443`, em Development. Execute apenas uma dessas opções nessa porta. Para encerrar a instância em terminal, use Ctrl+C. Para ferramentas de banco no host, abra outro PowerShell, use `./scripts/Use-LocalEnvironment.ps1 -Mode DatabaseTools` e então `dotnet run --project src/FinanceFlow.Api --no-launch-profile -- --provision-database` ou `--migrate`. Essas operações encerram sem iniciar servidor. Volte ao modo Api antes de iniciar o host para não herdar segredos administrativos.

| Endpoint | Resultado esperado |
|---|---|
| GET /health | 200 e `{"status":"healthy"}` |
| GET /health/live | Alias técnico da mesma verificação de processo |
| GET /health/ready | 200 com schema disponível, ou 503 genérico sem detalhes internos |
| GET /openapi/v1.json | Documento OpenAPI em Development |
| GET /swagger/index.html | Swagger UI em Development |

```powershell
curl.exe --cacert .local/certs/api.crt https://localhost:5443/health
curl.exe --cacert .local/certs/api.crt https://localhost:5443/health/ready
curl.exe --cacert .local/certs/api.crt https://localhost:5443/openapi/v1.json
```

Com a API em Development e o schema pronto, `./scripts/Test-LocalApi.ps1` verifica healths, documentação, cadastro, login, perfil, token adulterado e revogação por senha/logout/desativação. Usa somente um usuário fictício, preservado como inativo ao final. Senhas e tokens são gerados em memória e enviados por stdin ao curl, sem imprimi-los ou passá-los como argumentos de processo. O usuário confirmou as 22 verificações na Etapa 3 e novamente no fechamento externo da Entrega A; o Codex não as repetiu por HTTPS no sandbox. A sequência completa para o PowerShell externo está em [validação da Entrega A](docs/etapa-4/entrega-a-validacao.md#validação-externa).

Readiness consulta conexão, migrations pendentes, colunas do usuário e acesso aos objetos de contas/idempotência. A indisponibilidade do SQL não torna o liveness uma falha. Saúde é técnica e não usa `/api/v1`. Os endpoints de credenciais rejeitam HTTP; não é necessário enfraquecer a validação TLS para usar o certificado local com `--cacert`.

## Contas financeiras — Entrega A

| Método | Rota | Contrato |
|---|---|---|
| POST | /api/v1/accounts | JWT e Idempotency-Key obrigatório; 201 com JSON/Location/ETag originais no replay; 400/401/409/429/503 |
| GET | /api/v1/accounts | JWT; filtros isActive/type; page=1, pageSize=20 (máximo 100), sort=name ou id, direction=asc ou desc |
| GET | /api/v1/accounts/{id} | JWT; 200 com ETag forte; recurso alheio/inexistente retorna 404 |

Entrada de criação: name, type, currency, openingBalance e openingDate. Tipos estritos: checking, savings, cash, other; somente BRL; saldo inicial entre -999999999999.99 e 999999999999.99 com centavos exatos; abertura não futura no calendário America/Sao_Paulo. Valores JSON não são convertidos via double/float, e precisão excessiva não pode apagar frações. Usuário e timestamps não são aceitos no corpo. Contas inativas são incluídas por padrão. A Entrega A original limitou-se à criação e consulta. Edição/atividade estão na Entrega C abaixo; saldo atual permanece fora do escopo.

Na preparação de um ambiente, aplique explicitamente a migration incremental 20261114000100_AccountsDeliveryA e repita o provisionamento para conceder SELECT/INSERT nas novas tabelas. A API não recebe UPDATE/DELETE nelas e não executa migrations no startup. O usuário confirmou essa sequência e o fluxo HTTPS de `./scripts/Test-LocalAccounts.ps1` no fechamento da Entrega A; o Codex não executou o [procedimento externo](docs/etapa-4/entrega-a-validacao.md#validação-externa) no banco persistente. O script preserva os registros e desativa somente o usuário fictício que criou, sem imprimir tokens/senhas.

## Categorias financeiras — Entrega B

| Método | Rota | Contrato |
|---|---|---|
| POST | /api/v1/categories | JWT; name/kind; 201 com Location/ETag; sem Idempotency-Key; 400/401/409/429/503 |
| GET | /api/v1/categories | JWT; kind/isActive opcionais; page=1, pageSize=20 (máximo 100); sort=name ou id; direction=asc ou desc |
| GET | /api/v1/categories/{id} | JWT; 200 com ETag forte; alheia/inexistente retorna o mesmo 404 |

Kind é exatamente income ou expense. Name preserva Trim/NFC; NormalizedName usa Trim/NFC/ToUpperInvariant/NFC, com ambos limitados a 100 unidades UTF-16 após normalização. Café/CAFÉ conflitam; Cafe/Café são distintos. O índice único SQL por proprietário, tipo e nome normalizado usa comparação binária e inclui inativas. Campos internos/controlados pelo servidor são rejeitados no JSON. A Entrega B original limitou-se à criação e consulta, sem replay; edição/atividade estão na Entrega C abaixo. Exclusão continua indisponível.

A migration incremental é `20261114000200_CategoriesDeliveryB`. Provisionamento atualizado concede somente SELECT/INSERT em Categories, após aplicação explícita da migration com credencial separada. Nada disso foi executado no banco persistente pelo Codex. Readiness passa a exigir a nova tabela e acesso de leitura; liveness permanece independente. Veja [modelo, testes e procedimento externo](docs/etapa-4/entrega-b-validacao.md).

## Edição e atividade — Entrega C

| Método | Rota | Corpo permitido |
|---|---|---|
| PUT | /api/v1/accounts/{id} | name, type |
| PATCH | /api/v1/accounts/{id} | isActive obrigatório |
| PUT | /api/v1/categories/{id} | name |
| PATCH | /api/v1/categories/{id} | isActive obrigatório |

JWT e um If-Match forte são obrigatórios: use o ETag recebido no GET ou na última alteração, incluindo as aspas. O token deve ser Base64 canônico de oito bytes. Ausente retorna 428; vazio, fraco, wildcard, lista ou formato inválido retorna 400; versão antiga retorna 412; alheio/inexistente retorna o mesmo 404; nome de categoria duplicado retorna 409. Sucesso retorna 204 sem JSON, novo ETag e Cache-Control: no-store. Não há Idempotency-Key nessas operações.

Contas inativas podem ser editadas; desativar não exige saldo zero. Categoria mantém o tipo e reserva seu nome mesmo inativa. Proprietário, dados de abertura, moeda, tipo da categoria e CreatedAtUtc permanecem imutáveis. UpdatedAtUtc vem do TimeProvider, em UTC. Comandos que repetem os valores também executam uma gravação condicionada e avançam RowVersion, mesmo com relógio fixo; não há aceitação de versão antiga por ausência de mudança de valores.

Não há nova migration. O provisionamento passa a permitir UPDATE por coluna: FinancialAccounts (Name, Type, IsActive, UpdatedAtUtc) e Categories (Name, NormalizedName, IsActive, UpdatedAtUtc). A API mantém SELECT/INSERT e não recebe UPDATE financeiro amplo, DELETE, DDL ou UPDATE em IdempotencyRecords. O provisionamento desses grants no banco persistente não foi executado pelo Codex e depende de autorização específica. O snapshot idempotente de criação de contas não é modificado. Testes, limitações e comandos em [entrega-c-validacao](docs/etapa-4/entrega-c-validacao.md).

## Transações e saldos — Entrega 5A local

| Método | Rota | Contrato |
|---|---|---|
| POST | /api/v1/transactions | JWT e Idempotency-Key; 201, Location, ETag e snapshot preservado em replay |
| GET | /api/v1/transactions | JWT; paginação e filtros accountId/categoryId/kind/from/to/minAmount/maxAmount |
| GET | /api/v1/transactions/{id} | JWT; recurso próprio e ETag; alheio/inexistente retorna 404 |
| GET | /api/v1/accounts/{id}/balance | JWT; asOf opcional, inclusivo e sem futuro; accountId/currency/asOf/balance |

POST aceita somente accountId, categoryId, kind (income/expense), amount positivo com centavos exatos, occurredOn e description opcional até 500 caracteres. Conta e categoria devem ser próprias e ativas; a categoria deve ter o mesmo tipo. A data vai da abertura da conta até hoje em America/Sao_Paulo. A transação SQL RepeatableRead mantém protegidas as leituras de atividade até a gravação e o commit do snapshot idempotente. Vínculo inativo: 409; referência alheia/inexistente: 404; valor/data/tipo incompatível: 400. O escopo original de 5A não incluía edição/exclusão; esses endpoints estão em 5B abaixo.

As listas usam page=1/pageSize=20 (máximo 100), sort=occurredOn/amount/id e direction=asc/desc, com padrão occurredOn desc e desempate por Id. Datas são YYYY-MM-DD; filtros monetários são não negativos, limitados e com centavos exatos, inclusive na query string. Respostas financeiras usam no-store.

O saldo parte de OpeningBalance + receitas válidas - despesas válidas e, desde a 6A, inclui transferências recebidas menos enviadas, até o corte inclusivo. Retroativos recalculam o histórico; antes da abertura retorna zero. Contas inativas continuam incluídas. Não há CurrentBalance persistido. A migration da 5A é `20261117000100_TransactionsDelivery5A`; a nova migration de transferências está descrita abaixo. Ambas exigem aplicação e provisionamento explícitos/autorizados em ambiente persistente. Nada foi aplicado ao banco persistente nesta implementação. Consulte [histórico de 5A](docs/etapa-5/entrega-5a-validacao.md) e [validação de 6A](docs/etapa-6/entrega-6a-validacao.md).

## Edição e exclusão de transações — Entrega 5B local

| Método | Rota | Contrato |
|---|---|---|
| PUT | /api/v1/transactions/{id} | Substitui accountId/categoryId/kind/amount/occurredOn/description; JWT e If-Match |
| DELETE | /api/v1/transactions/{id} | Sem corpo; exclusão lógica própria com JWT e If-Match |

Sucesso: 204 vazio, novo ETag e no-store. If-Match ausente: 428; malformado: 400; versão antiga em recurso vivo: 412; recurso alheio, inexistente ou excluído: 404. Exclusões repetidas com header válido retornam 404. PUT sem mudanças continua executando UPDATE condicional, inclusive com relógio fixo.

Correções exclusivamente descritivas são permitidas com conta/categoria históricas inativas. Qualquer mudança financeira ou reassociação exige conta original e destino ativas; categoria nova deve estar ativa. Categoria histórica inalterada pode permanecer inativa. O PUT valida categoria compatível, valor positivo/centavos exatos e data entre abertura do destino e hoje financeiro. Description é opcional, aceita null e tem limite de 500 caracteres. DELETE independe da atividade e preserva os dados financeiros.

O UPDATE utiliza a rowversion enviada pelo cliente no predicado SQL. A leitura inicial é otimista; o PUT protege as referências dentro de RepeatableRead até o commit, evitando conversões de shared lock na linha da transação entre dois editores. DELETE não consulta atividade. As duas operações têm rollback local e não fazem retry em conflitos. Saldos e cortes históricos usam os valores atuais e ignoram excluídas. O POST e seu snapshot idempotente permanecem originais após edição/exclusão.

Não há nova migration: schema e quatro migrations históricas permanecem intactos. O provisionamento passa a conceder UPDATE somente em AccountId, CategoryId, Kind, Amount, OccurredOn, Description, UpdatedAtUtc, IsDeleted e DeletedAtUtc de FinancialTransactions. Id/UserId/CreatedAtUtc/RowVersion não recebem UPDATE; DELETE físico/DDL e UPDATE em IdempotencyRecords continuam proibidos. Aplicação desse provisionamento em banco persistente depende de autorização específica e não foi executada. Detalhes e comandos de teste em [validação de 5B](docs/etapa-5/entrega-5b-validacao.md).

## Transferências — 6A/6B publicadas e 6C local

| Método | Rota | Contrato |
|---|---|---|
| POST | /api/v1/transfers | JWT e Idempotency-Key; sourceAccountId/destinationAccountId/amount/occurredOn/description opcional; 201/Location/ETag |
| GET | /api/v1/transfers | JWT; filtros accountId/from/to, paginação, sort occurredOn/amount/id e direction asc/desc; somente próprias não canceladas |
| GET | /api/v1/transfers/{id} | JWT; recurso próprio, 200/ETag; alheio/inexistente retorna 404 |
| DELETE | /api/v1/transfers/{id} | JWT e If-Match; sem corpo; cancelamento lógico, 204 vazio/novo ETag/no-store |

Na criação, as duas contas precisam ser próprias, distintas, ativas e BRL, com abertura até a data da transferência; data futura e frações de centavo são rejeitadas. Uma Transfer gera dois efeitos simétricos sem criar FinancialTransactions. Saldo negativo é permitido. O saldo existente inclui entradas menos saídas de transferências válidas até o corte, sem saldo materializado. Não há categoria, listagem de transferências, edição, extrato ou relatório nesta entrega.

O cancelamento da 6B marca a linha original, com timestamps UTC e versão SQL, e retira ambos os efeitos dos saldos atuais/históricos afetados. Permanece permitido com contas inativas e saldo negativo. GET após cancelamento retorna 404; replay do POST original mantém 201/corpo/Location/ETag/Content-Type sem reativar. A 6B não exige migration nova; exige provisionamento explícito, quando autorizado, de UPDATE somente em IsCanceled/CanceledAtUtc/UpdatedAtUtc. Nenhuma alteração foi aplicada a banco persistente.

Criação e snapshot são confirmados juntos sob RepeatableRead, com contas lidas em ordem por Id. A operação idempotente é transfers.create.v1; replay preserva status/corpo/Location/ETag/Content-Type originais, inclusive após desativação. Nova migration: **20261120000100_TransfersDelivery6A**, com FKs compostas, CHECKs e rowversion. O uso em banco persistente exige migration e provisionamento explícitos/autorizados após reconstruir a imagem; nada disso foi executado nesta implementação. Readiness passa a verificar a nova tabela. Veja [testes, limites e validação externa](docs/etapa-6/entrega-6a-validacao.md).

## Extratos — Entrega 6C local

GET `/api/v1/accounts/{id}/statement?from=2000-01-01&to=2000-01-31&page=1&pageSize=20` exige JWT e conta própria. Datas exatas/inclusivas, sem futuro e máximo de 366 datas; pageSize máximo 100. Conta inativa é permitida. Ambas as novas consultas rejeitam parâmetros desconhecidos, duplicados ou vazios e usam no-store. Listagem de transferências tem datas opcionais e não recebe o limite de 366 dias.

O extrato reúne income/expense/transferIn/transferOut com valores assinados e referências originais discriminadas por operationType. Transferências indicam a contraparte, sem categoria fictícia. Totais de receita/despesa/transferência são magnitudes positivas e abrangem o período completo, independentemente da página. `closingBalance = openingBalance + accountOpeningContribution + income - expense + transferIn - transferOut`. A contribuição de abertura explica contas abertas durante o intervalo sem transformar saldo cadastrado em receita. Não há saldo acumulado por linha ou movimentos persistidos adicionais.

Conta, agregados e página compartilham **Snapshot**; páginas de requisições distintas podem mudar com novas escritas. O provisionamento administrativo explícito passa a habilitar **ALLOW_SNAPSHOT_ISOLATION ON**, sem RCSI nem grants novos. Readiness exige essa opção; se ausente, as consultas retornam erro seguro, sem fallback inconsistente. Não há migration nova ou configuração no startup. Nenhuma opção foi aplicada ao banco persistente pelo Codex. Consulte [procedimento operacional, testes e resultados reais](docs/etapa-6/entrega-6c-validacao.md).

O ciclo Snapshot mantém a mesma conexão física aberta até encerrar/descartar a transação e restaurar **ReadCommitted**, antes do retorno ao pool. A limpeza independe do token cancelado e tem timeout limitado; preserva a exceção original. Se não puder garantir restauração, aposenta somente o pool correspondente. Os testes reais confirmaram reutilização da mesma sessão por SPID e ClientConnectionId, inclusive após cancelamento. Pooling permanece habilitado; não há ClearAllPools, retries ou ampliação de privilégios.

## Resumo financeiro — Entrega 7A publicada

`GET /api/v1/reports/summary?from=2026-11-01&to=2026-11-26` exige JWT válido/não revogado e retorna somente `currency`, `from`, `to`, `income`, `expense` e `result`. Income/expense são magnitudes positivas de receitas/despesas válidas no período inclusivo; `result = income - expense`. Não inclui saldo inicial ou transferências, nem representa patrimônio. Sem contas/movimentos retorna 200 com zeros.

`accountId` opcional seleciona uma conta própria, inclusive inativa; ausente considera todas as contas do usuário autenticado. Conta alheia/inexistente retorna o mesmo 404. Categorias inativas preservam histórico; excluídas logicamente ficam fora da soma. Datas exatas yyyy-MM-dd, sem futuro em America/Sao_Paulo, com até 366 datas incluídas. Queries desconhecidas, duplicadas, vazias ou inválidas retornam 400. Problem Details, Bearer, revogação, 429/Retry-After e no-store seguem o pipeline existente. Não há paginação, agrupamento ou ETag no relatório.

Agregações condicionais são executadas no SQL Server, com decimal exato e subtração final verificada no C#. Propriedade da conta e totais compartilham SnapshotReadSession e sua limpeza do pool. A 7A não altera essa infraestrutura, schema, migrations ou permissões; usa os índices existentes. Nenhuma operação foi executada contra o ambiente persistente. Consulte [contrato, testes SQL e validação externa da 7A](docs/etapa-7/entrega-7a-validacao.md).

**Publicação posterior da 7A:** commit **c6369fc**, GitHub Actions **#13 / 45919727200 — Success**, baseline **798/798** (116 Domain, 166 Application, 516 Integration), conforme confirmação do usuário. O histórico de implementação e auditoria acima permanece registrado; esses resultados não são atribuídos à 7B.

## Relatório por categoria — Entrega 7B publicada

`GET /api/v1/reports/by-category?from=2026-11-01&to=2026-11-26` retorna uma coleção de `{categoryId, name, kind, total}`. `accountId` e `kind=income|expense` são opcionais; os demais requisitos de período, autenticação e validação estrita são os mesmos do resumo. A ordenação fixa no SQL é **kind asc, total desc, categoryId asc**. Sem movimentos válidos retorna `[]`, sem paginação ou percentuais.

O agrupamento usa a identidade da categoria, seu nome atual e natureza compatível, preservando histórico de contas/categorias inativas. Totais positivos em decimal excluem saldo inicial, transferências e transações excluídas. Propriedade, nomes e somas compartilham SnapshotReadSession, sem alterar sua proteção do pool. O endpoint summary continua rejeitando `kind`. Não há migration, índice, dependência ou permissão nova.

Foram adicionados **60 testes**; a suíte possui **858**. Restore/build Release passaram com cinco NU1900; no sandbox houve **430 aprovados, 428 falhas de fixture Docker, zero ignorados**. Esse histórico local permanece separado da primeira execução externa do usuário, **20261126-222947-267-8d877f**, que aprovou **858/858**, três XMLs completos e todos os exit codes zero. Overflow exige SQL 8115/HTTP 503 sem grupos parciais; concorrência mantém nomes/totais na mesma Snapshot e pooling preserva SPID/ClientConnectionId, restaura ReadCommitted e alcança JWT/revogação. **Auditoria final aprovada para commit**, sem achado bloqueante, com os demais 16 arquivos preservados por hashes. Para reproduzir: `& C:\FinanceFlow\scripts\Test-DockerSuite.ps1`, com logs próprios `7b`. Consulte [contrato, evidências concretas e parecer da 7B](docs/etapa-7/entrega-7b-validacao.md). Ambiente persistente preservado; publicação/CI própria e auditoria NuGet conclusiva permanecem pendentes. 7C e Etapa 8 não foram iniciadas.

## Consolidação de consultas — Entrega 7C local

**Publicação posterior da 7B:** commit **9db921e**, CI **#14 / 45925546392 — Success**, baseline **858/858**, conforme confirmação do usuário. Os registros anteriores são históricos; não são validação da 7C.

A 7C revisou os oito GETs financeiros e corrigiu a consistência entre count e página em contas, categorias e transações, reutilizando SnapshotReadSession. Filtros/DTOs/ordenação e os limites de deslocamento existentes permanecem preservados. Não há endpoint, migration, índice, dependência ou permissão nova. A [matriz de conformidade e análise de consultas/índices](docs/etapa-7/analise-de-consultas-e-indices.md) registra as diferenças contratuais mantidas e as evidências, sem uniformização artificial.

Foram adicionados **29 testes Integration**, total **887** (116 Domain, 189 Application, 582 Integration), incluindo reconciliação conjunta após edição/retroativo/exclusão/cancelamento/inatividade. O histórico do sandbox permanece: restore/build com cinco NU1900, **430 aprovados, 457 falhas de fixture Docker, zero ignorados** e inspeção SQL offline aprovada. Posteriormente, o usuário executou **20261127-004756-385-23c9ec**, com **887/887 aprovados**, três XMLs, zero falhas/ignorados/erros do runner e todos os exit codes zero. A comparação ordinal confirmou os 858 casos anteriores e os 29 adicionais.

A medição inicial **20261127-010559-574-e85708f8** falhou com SQL 18456 na segunda escala porque novas senhas eram usadas para logins existentes. A correção foi restrita à ferramenta/script/documentação. A execução externa **20261127-012104-056-56f46de6** concluiu **32 cenários em 250 e 50000 movimentos**, com dois aquecimentos, cinco repetições, 64 planos reais, estatísticas e limpeza dos recursos próprios com saída zero. Medianas grandes do store: extrato **21,516–23,211 ms**, transações **11,921–16,986 ms**, saldo **8,722–9,709 ms**. A [análise completa](docs/etapa-7/analise-de-consultas-e-indices.md#medição-externa-completa-e-decisão-final--27112026) separa tempo de store, estatísticas SQL e replay administrativo; não mede latência HTTP nem capacidade máxima.

**7C APROVADA PARA COMMIT — ETAPA 7 TECNICAMENTE CONCLUÍDA.** Sem achado bloqueante. Índices mantidos; sugestões de cobertura e leituras adicionais são melhorias futuras não bloqueantes, sem ganho A/B ou DDL aprovado. Planos do ensaio sem warnings/spills registrados não garantem comportamento de outras cargas. Apenas os quatro documentos autorizados foram alterados nesta auditoria; código/testes/ferramenta/scripts foram preservados por hashes.

```powershell
& C:\FinanceFlow\scripts\Test-DockerSuite.ps1
& C:\FinanceFlow\scripts\Test-QueryPerformance.ps1
```

A regressão exige três XMLs e **887/887**, usando logs próprios `7c`. O diagnóstico usa containers/rede exclusivos e bancos descartáveis, sem iniciar os containers persistentes; gera SQL/planos/estatísticas e amostras em `.local/7c-performance-results/`. Consulte [escopo, resultados reais e parecer da 7C](docs/etapa-7/entrega-7c-validacao.md). **7C não publicada; encerramento oficial da Etapa 7 condicionado à publicação autorizada e CI correspondente.** Auditoria NuGet inconclusiva. Etapa 8 não iniciada. Nenhum stage, commit ou push foi realizado pelo Codex.

## Endpoints de identidade

| Método | Rota sob /api/v1 | Corpo / acesso |
|---|---|---|
| POST | /auth/register | displayName, email, password; anônimo; 201/400/409/429 |
| POST | /auth/login | email, password; anônimo; 200/400/401/429 |
| POST | /auth/logout | Bearer; 204; revoga todas as sessões anteriores |
| GET | /users/me | Bearer; perfil próprio, sem hashes ou flags internas |
| PATCH | /users/me | Bearer; apenas displayName; 204 |
| POST | /users/me/change-password | Bearer; currentPassword, newPassword; 204 |
| DELETE | /users/me | Bearer e JSON currentPassword; desativação lógica; 204 |

Senha: 12–128 caracteres; nome obrigatório até 100; e-mail normalizado único também no banco. Use somente dados fictícios. Exemplos com senha devem ser enviados por arquivo temporário ignorado ou entrada padrão; não coloque credenciais reais no histórico do terminal. DELETE com JSON foi validado na suíte SQL e no fluxo HTTPS externos; clientes/proxies adicionais precisam de verificação própria.

JWT HS256 expira em 15 minutos, valida algoritmo, assinatura, issuer, audience, exp e nbf. A versão e a atividade do usuário são consultadas em cada requisição autenticada, sem cache. Alteração de senha, logout e desativação revogam tokens anteriores. Login e alterações de segurança serializam a linha do usuário no SQL; não se emite uma versão nova para uma senha antiga. Requisições já autenticadas antes de uma revogação podem estar em execução; a revogação vale para validações subsequentes.

Não há refresh token, sessões por dispositivo, recuperação/confirmação de e-mail, MFA ou OAuth/OIDC. Mensagens de login são genéricas; a inferência por conflito no cadastro é uma limitação documentada do MVP. Limites iniciais: login 5/minuto/IP, cadastro 3/minuto/IP, alteração de senha 5/15 minutos/usuário e 120/minuto/usuário autenticado; 429 inclui Retry-After. Identity bloqueia por 15 minutos após cinco falhas de senha. CORS permanece sem origens liberadas e cabeçalhos de proxy não são confiados automaticamente.

## Ambientes e configuração

appsettings.json contém configurações não sensíveis; appsettings.Development.json ajusta logs. Variáveis de ambiente podem sobrescrever valores, usando `__` como separador: `OpenApi__Title` define o título da documentação e é validado na inicialização. `ASPNETCORE_ENVIRONMENT` define o ambiente; fora de Development, OpenAPI e Swagger não são expostos.

Para executar sem o perfil de desenvolvimento:

```powershell
$env:ASPNETCORE_ENVIRONMENT = 'Production'
dotnet run --project src/FinanceFlow.Api --no-launch-profile --urls https://localhost:5443
```

AllowedHosts limita os nomes de host locais; outra hospedagem deverá configurá-lo explicitamente. Não habilitamos CORS amplo nem adicionamos credenciais de exemplo. O perfil HTTP é local e só expõe endpoints técnicos sem credenciais; HTTPS e configuração do proxy são obrigatórios antes de expor autenticação ou dados sensíveis. Não existe terminação TLS produtiva nesta etapa.

Segredos devem ser fornecidos por mecanismo apropriado ao ambiente, nunca pelo Git. `.env`, certificados, chaves, logs e configuração local são ignorados. Desde a Etapa 3, JWT e conexão SQL são configurações obrigatórias; a indisponibilidade do SQL é refletida no readiness, sem migration automática ou falha indevida do liveness.

O framework registra Data Protection com a autenticação, mas as funcionalidades atuais não consomem seu key ring: não há cookies, sessões ou tokens de recuperação de conta. Os avisos de chaves não persistentes/sem criptografia em repouso permanecem documentados, sem supressão; persistência protegida será obrigatória antes de adotar um consumidor. O aviso de HTTP_PORTS sobrescrito é esperado: URLS configura HTTPS em 8443. Detalhes na [revisão técnica](docs/etapa-3/validacao.md#revisão-técnica-final-antes-do-commit).

## Arquitetura

```text
FinanceFlow.slnx
src/
  FinanceFlow.Api/              HTTP, controllers, erros, OpenAPI e composição
  FinanceFlow.Application/      Casos de uso financeiros, proprietário e contratos de identidade
  FinanceFlow.Domain/           Contas, categorias, transações, transferências e invariantes
  FinanceFlow.Infrastructure/   Identity, EF Core, JWT e operações explícitas de banco
tests/
  FinanceFlow.Domain.Tests/
  FinanceFlow.Application.Tests/
  FinanceFlow.IntegrationTests/
docs/
  etapa-1/                     Planejamento aprovado e sete ADRs
  etapa-2/                     Implementação e evidências da fundação
  etapa-3/                     Identidade, evidências externas e revisão final
  etapa-4/                     Entregas A/B, refatoração e evidências de validação
  etapa-5/                     Etapa concluída; histórico e evidências de 5A/5B/5C
  etapa-6/                     Criação de transferências, saldo integrado e validação de 6A
  etapa-7/                     7A/7B publicadas; 7C auditada e aprovada para commit, ainda local
```

Referências: Api → Application/Infrastructure; Application → Domain; Infrastructure → Application/Domain; Domain sem referências de projeto ou pacotes de infraestrutura. Os projetos sem funcionalidades permanecem sem classes artificiais. Não há CQRS completo, MediatR, repositório genérico ou mapeamento automático.

## Erros e testes

Tratamento global de exceções e Problem Details em todos os ambientes. Respostas de erro incluem status, title, instance, code e traceId; validação acrescenta errors. Stack traces e mensagens internas de exceção não são retornadas ao cliente. Erros são registrados no servidor; não registrar credenciais/corpos sensíveis quando as próximas funcionalidades forem adicionadas.

Os testes usam xUnit e Microsoft.Testing.Platform no .NET 10. Domain.Tests cobre contas, categorias, transações e transferências; Application.Tests cobre identidade e casos de uso financeiros. Nenhum projeto tolera mais código 8 por ausência de testes. IntegrationTests preserva a fundação/identidade e acrescenta contas/categorias/transações/transferências/saldos, parsing exato, normalização, modelo/migrations, idempotência e SQL Server real com Testcontainers.MsSql. Não há EF InMemory ou SQLite. Fixtures geram credenciais efêmeras e bancos isolados; indisponibilidade do Docker falha os testes obrigatórios, sem skip/fallback. Controllers técnicos de falha existem somente no assembly de teste.

O workflow em .github/workflows/build.yml verifica Docker e executa restore, build e toda a suíte, incluindo SQL. Não exige segredos reais da máquina do runner. Conforme evidência fornecida pelo usuário, a CI da Etapa 3 foi aprovada e a Entrega A publicada em `5a13762` teve **Success** na execução `43559125753`. A refatoração publicada em `9c938c8` também teve CI `43564544104` aprovada, conforme confirmação do usuário. O usuário confirmou também a publicação de B em `64b32d3` e a CI `43642389840 — Success`. Nenhuma dessas execuções comprova a Entrega C local; seu workflow não foi disparado pelo Codex.

## Próximos passos

As Etapas 1 a 6 estão concluídas: **6C publicada em d303fc2, com 741/741 e CI #12 aprovada**, conforme confirmação do usuário. A **7A foi publicada em c6369fc, com 798/798 e CI #13 Success**; a **7B em 9db921e, com 858/858 e CI #14 / 45925546392 Success**. A **7C está aprovada para commit**, com 887/887 externos, medição completa de duas escalas e auditoria técnica concluída, ainda sem publicação/CI próprias. **A Etapa 7 está tecnicamente concluída; seu encerramento oficial depende de publicação autorizada e CI correspondente. Etapa 8 não iniciada.** A auditoria NuGet continua inconclusiva. Sem stage, commit, push ou alteração do ambiente persistente pelo Codex. Veja [evidências e procedimentos da 7C](docs/etapa-7/entrega-7c-validacao.md), [roadmap](docs/etapa-1/backlog-e-roadmap.md) e [contratos](docs/etapa-1/contratos-rest.md).

Licença MIT é a proposta registrada para a preparação da release; nenhum arquivo de licença foi incluído nesta etapa. Resultados de testes e prontidão devem ser avaliados pelas evidências, sem badges de sucesso não verificados.
