# Entrega 8A — Revisão operacional, segurança e configuração

## Baseline e escopo

Revisão iniciada em main@**7e736f5c289a4c9c68b7f565ca096fdc220b0263**, working tree limpo e staging vazio. Etapas 1 a 7 publicadas, CI #15 / 45943711591 Success, conforme confirmação do usuário. Evidência externa anterior: `.local/7c-docker-results/20261127-004756-385-23c9ec`, **887/887**, e medição `.local/7c-performance-results/20261127-012104-056-56f46de6` (32 cenários, 160 amostras, 64 planos reais). Esses resultados não validam as alterações locais da 8A.

Somente operação, segurança e configurações; nenhuma funcionalidade financeira, schema, índice, grant ou dependência nova. Ambiente persistente, `.env`, certificados e volumes existentes preservados. 8B e 8C não iniciadas.

## Matriz inicial, anterior às correções de produção

| Componente | Proteção / evidência no código e testes publicados | Achado / natureza | Gravidade / ação |
|---|---|---|---|
| JWT / Identity | HS256 explícito, issuer/audience/lifetime, estado SQL a cada token; Identity hasher, lockout; IdentitySqlTests/AuthenticationSecurityTests | Sem defeito novo identificado; cadastro duplicado 409 é contrato publicado e permite inferência de existência, já descrita em ADR-002 | P3: revisão antes de uso público; preservar contrato |
| Proprietário / finanças | ICurrentUser, predicados SQL, FKs compostas, 404 indistinguível; regressão das etapas 4–7 | Sem nova lacuna comprovada; não repetir auditoria financeira integral | Preservar testes e produção |
| Cache | no-store já aplicado a finanças, porém ausente em AuthController/UsersController e erros de contas/categorias anteriores ao controller | Respostas de token/perfil sem política explícita contra armazenamento; inspeção direta do pipeline | P2: ampliar política no-store para toda a API |
| Logs | Handler registra somente tipo/TraceId; Command/Update EF suprimidos; sem HTTP body logging | EF Query/Connection ainda podem registrar exceção bruta; Hosting.Diagnostics em Development pode registrar query string | P2: verificar com marcadores sintéticos e filtrar categorias comprovadas |
| Build / segredos | .env/.local/PFX/PEM/KEY excluídos | appsettings.Local.json e P12 ignorados pelo Git, mas não pelo Docker; MSBuild confirmou arquivo sintético Local como Content com CopyToPublishDirectory=PreserveNewest | P2: fechar contexto de build; não houve evidência de segredo real exposto |
| Configuração | Options validadas ao iniciar, rejeição de sa e PersistSecurityInfo; IdentityConfigurationTests | Local TrustServerCertificate=True é intencional; produção exige cadeia SQL válida | Preservar, documentar |
| HTTPS / HSTS | Kestrel HTTPS8443, HTTP /api rejeitado 400 sem redirect; HSTS fora de Development; probe com certificado exato/nome/validade | Certificado local de 30 dias, sem confiança global; não serve para hospedagem pública | P3: procedimento de renovação e TLS público futuro |
| CORS / proxy / hosts | Sem CORS ou forwarded headers; AllowedHosts restrito a loopback; IP remoto real no limiter | Topologia pública ainda indefinida; não confiar em X-Forwarded-* arbitrário | P3: documentar requisito futuro e cobrir spoofing |
| Limites | Kestrel/atributos 16384 bytes, JSON estrito, filas zero; register/login/senha/API com políticas próprias | Limiter em memória por instância, não protege tráfego volumétrico; rejeições de JWT não chegam ao limiter autenticado | P3: limites locais, sem alegar defesa distribuída |
| SQL | sa somente provisionamento explícito; migrador separado; API com grants mínimos; Snapshot explícito sem RCSI | Nenhuma necessidade de ampliar permissões ou executar operações persistentes | Preservar DatabaseTasks e migrations |
| Health | live independente; ready confere conexão, migrations, Snapshot e objetos via identidade API | Timeout SQL15s e connect timeout; probe total5s; health não é monitoramento completo | Cobertura existente; validar imagem externamente |
| Docker | multi-stage, runtime ASP.NET, APP_UID não root, loopback, certificado ro | Build/imagem ainda não executáveis no sandbox | Preparar validação isolada; não usar tag persistente |
| CI | contents:read, Docker obrigatório, restore/build/test sem ignorar falhas | Sem build de imagem/auditoria conclusiva no fluxo atual | Acrescentar verificações sem publicação automática |
| NuGet | Auditoria habilitada, fonte nuget.org, sem supressões | Comando de auditoria falhou por acesso de socket proibido; não é auditoria limpa | Pendente procedimento externo; não atualizar pacotes sem autorização específica |

A matriz separa vulnerabilidade reproduzível, lacuna operacional e decisão local. Ausência de achado não é certificação de segurança.

## Investigação inicial comprovada

SDK local **10.0.404**. `dotnet package list --project FinanceFlow.slnx --no-restore --vulnerable --include-transitive --format json --output-version 1` terminou com **1**, sem relatório JSON válido: acesso ao socket api.nuget.org:443 proibido. Logs em `.local/8a-sandbox`. O índice oficial foi acessível pelo navegador da ferramenta, mas isso não equivale à auditoria do grafo completo feita pelo NuGet. Nenhuma alteração de pacotes autorizada ou executada.

O teste temporário de conteúdo MSBuild criou somente um JSON sintético quando o caminho estava ausente, confirmou `appsettings.Local.json` em Content e removeu esse próprio arquivo em finally. Não leu nem sobrescreveu configuração do usuário. Dockerfile copia o contexto completo e publica a API, portanto a omissão do dockerignore é relevante mesmo com Git ignorando o arquivo.

O histórico de caminhos Git encontrou somente `.env.example` entre os padrões de credenciais/certificados pesquisados. A revisão de conteúdo será registrada com seus limites; não se presume inexistência absoluta de segredos em qualquer formato.

## Achados e correções

| Achado | Evidência reproduzida no sandbox | Correção / regressão |
|---|---|---|
| P2 — armazenamento de respostas sensíveis | Novos testes anteriores à correção encontraram ausência de no-store em 400 de login/registro, 401 de perfil/listagem e caminhos de rejeição HTTP/rate limit | Program.cs aplica callback no-store a todo `/api`; preserva status e corpo. Novo teste SQL exige register/login/perfil/logout/401 revogado com JWT real e no-store |
| P2 — logs de framework | `before-security.log` registra Hosting.Diagnostics eventos1/2 com query sintética e EF Query10100 com exceção sintética bruta em Development e Production | Filtros de Query/Connection/Transaction e nível mínimo Warning de Hosting.Diagnostics; mantém Command/Update já filtrados. Handler seguro com tipo/TraceId permanece observável; corpo/headers/query/exceção não aparecem no teste aprovado |
| P2 — contexto de build | appsettings.Local.json sintético é Content publicado pelo SDK; P12/Local ignorados no Git e não no Docker | .dockerignore acrescenta ambos e diretórios locais de configuração/IDE/dumps. Não houve evidência de segredo real exposto nem rotação necessária |

Nenhum P0/P1 comprovado nesta revisão. Os P2 foram tratados localmente e precisam da regressão externa completa. Requisitos para exposição pública, limitação de rate limiting por instância, cadastro409 e health sem deadline total único são P3/requisitos futuros descritos em [segurança e operação](seguranca-e-operacao.md), não novas funcionalidades a implementar nesta entrega. Auditoria NuGet e execução da imagem permanecem pendências de validação, não resultados aprovados.

Os nove casos iniciais dos novos testes HTTP/log tinham **1 aprovado/8 falhas** antes da correção, exit1, zero erros do runner. Após a correção e acréscimo de HSTS, os **11 casos HTTP/log passaram**, exit0, sem falhas/skips/runner errors, com XML em `.local/8a-sandbox/after-security.xml`. A exceção sintética é disparada por DbConnectionInterceptor no caminho real de logging EF, antes de abrir conexão. Isso testa privacidade, **não** deadlock, timeout SQL ou comportamento financeiro simulado.

Foram criados **13 casos Integration**, nenhum Domain/Application: quatro erros com cache, dois ambientes de logging, dois de HSTS, spoofing de protocolo, spoofing de IP/rate limit, preflight sem CORS e duas sequências SQL reais: token/perfil/revogação/cache e privacidade de erro de commit com rollback. HSTS usa host fictício não loopback e não altera AllowedHosts publicado. O controller de sonda existe somente no assembly de testes, descoberto pelo application part já existente; não foi criada rota na API distribuída.

Na conclusão da revisão, o [código oficial de RelationalTransaction no EF Core10.0.13](https://github.com/dotnet/efcore/blob/v10.0.13/src/EFCore.Relational/Storage/RelationalTransaction.cs) confirmou que CommitAsync/RollbackAsync registram a exceção original em TransactionErrorAsync antes de propagá-la. A categoria Database.Transaction também passou a ser filtrada. Essa extensão pertence ao mesmo P2 de logs; não altera a execução/transação ou o classificador de erros. O novo teste SQL usa conexão restrita real e um interceptor que falha na fase de commit: exige a mesma exceção propagada, ausência do marcador nos logs, rollback, CurrentTransaction=null e SELECT posterior válido. Não fabrica SqlException nem alega reproduzir erro SQL8115/timeout. **Esse caminho novo não pôde ser exercitado no sandbox por falta de Docker**, e sua aprovação é exigida externamente.

A execução intermediária anterior a esse último caso descobriu **899** (441 aprovados/458 falhas de fixture). A execução final, após recompilar, descobriu **900** (441 aprovados/459 falhas de fixture). Nenhum caso anterior foi retirado; a diferença é exatamente o novo teste SQL de commit. Os logs `tests.log` e `tests-final.log` preservam ambas as rodadas, sem atribuir à segunda uma execução SQL bem-sucedida.

## Validação efetivamente executada — 27–28/11/2026

| Verificação do Codex | Resultado |
|---|---|
| Baseline | main@7e736f5, clean e staging vazio antes de editar |
| `dotnet restore FinanceFlow.slnx --configfile NuGet.Config` | **0**, cinco NU1900 preservados; pacotes locais disponíveis |
| `dotnet build FinanceFlow.slnx --configuration Release --no-restore` | **0**, zero erros, cinco NU1900 |
| `dotnet test FinanceFlow.slnx --configuration Release --no-build --no-restore` | **2**; **900 descobertos, 441 aprovados, 459 falhas, zero ignorados**; falhas na fixture obrigatória sem Docker, sem substituir/ignorar SQL |
| Domain / Application | **116/116** e **189/189** aprovados |
| Integration | **595** casos: 136 aprovados, 459 falhas de fixture; asserções dos testes dependentes do Docker não foram alcançadas |
| Dois novos testes SQL (JWT/cache e privacidade de commit) | Não executados com sucesso: fixture Docker indisponível. Não é aprovação das sequências SQL |
| Novo módulo HTTP/log isolado | **11/11**, XML válido, zero falhas/skips/runner errors; após o acréscimo final de asserção no-store em500 foi revalidado separadamente |
| Build QueryAnalysis | **0**, zero erros/dois NU1900; código da ferramenta preservado |
| Sintaxe PowerShell | Oito scripts analisados, zero erros de parsing |
| NuGet audit CLI | **1**, bloqueio do socket de nuget.org; relatório vulnerável não foi produzido |
| Inventário NuGet offline | **0** para solução e ferramenta; 259 ocorrências de pacote, **105 pares id/versão únicos**; não é consulta de vulnerabilidades |
| `Test-DependencyAudit.ps1` real | **1**, índice indisponível; `.local/8a-nuget-results/20261128-000955-181-a955441d` |
| `Test-OperationalImage.ps1` real | **1** já em docker-version; `.local/8a-operational-results/20261128-000955-697-da4782b9`. Nenhuma imagem/rede/container/volume foi criado |
| Docker/Compose/imagem | Inacessível: config Docker sem acesso e engine indisponível. Nenhuma validação real de Compose/build/non-root/413/recuperação é atribuída ao sandbox |
| Segurança do Windows | Preservada. Houve avisos DPAPI/Data Protection do host de teste; não houve supressão desses avisos ou mudança de segurança |

Logs, manifestos e relatórios estão em `.local/8a-sandbox`, sem versionamento. Nenhum teste funcional foi removido/modificado; somente os dois arquivos de testes novos foram acrescentados. A contagem externa esperada é **900 = 887 + 13**, distribuída em **116/189/595**. O script mantém três XMLs, zero falhas/ignorados/erros do runner e todos os exit codes.

## Auditoria de dependências — ainda inconclusiva

Fonte configurada: **https://api.nuget.org/v3/index.json**; sem NuGetAudit=false, supressão de NU1900 ou novas fontes. Foram consultados a [documentação de NuGet Audit](https://learn.microsoft.com/en-us/nuget/concepts/auditing-packages), o [índice oficial](https://api.nuget.org/v3/vulnerabilities/index.json), o [histórico de segurança .NET10](https://github.com/dotnet/core/blob/main/release-notes/10.0/cve.md) e os [avisos ASP.NET de novembro](https://github.com/dotnet/announcements/issues/504). Acessibilidade do índice via ferramenta web não permitiu avaliar integralmente a base/atualizações contra os 105 pares do inventário; a consulta completa CLI falhou por rede. **Não há lista conclusiva de advisories aplicáveis, nem declaração de ausência de vulnerabilidades.**

SDK10.0.404/runtime local10.0.15 e runtime Docker10.0.15 foram identificados; pacotes ASP.NET/EF explícitos10.0.13, SqlClient6.1.8 e transitivo Pkcs9.0.21 foram preservados. Um runtime corrigido não garante correção de todos os pacotes referenciados independentemente; nenhuma atualização em massa foi feita. A revisão dos avisos consultados não demonstrou um advisory aplicável que justificasse alteração imediata autorizada de dependência. Se a execução externa identificar vulnerabilidade, registrar id/versão, gravidade, URL, correção e compatibilidade e obter autorização específica antes de trocar pacotes.

`Test-DependencyAudit.ps1` captura versão do SDK, índice oficial, restore sem cache HTTP/auditoria all, inventários e relatórios vulneráveis JSON para solução e QueryAnalysis. Warnings NU1900–NU1905 impedem aprovação; os códigos são escapados com `%3B`, cuja interpretação pelo MSBuild foi verificada. Há validação de projetos/report, ausência de erro/warning de consulta e inventário não vazio; summary só conclui com restores e consultas válidos e zero advisories. Quatro cenários **sintéticos** do procedimento (sem NuGet) verificaram saída0 para relatório limpo e1 para advisory, relatório ausente ou restore falho. São verificações do controle do script, **não evidência de auditoria limpa de pacotes reais**.

## Docker e CI — execução externa preparada

`Test-OperationalImage.ps1` usa tag **financeflow-api:8a-EXECUCAO**, nunca financeflow-api:local, e nomes únicos para rede, SQL/API e volume de dados próprios. Não publica SQL no host; a API fica em porta efêmera de loopback. Gera certificado efêmero para esse cenário e credenciais em memória; não lê `.env`/certificados existentes. Compose é validado somente com env sintética e `config --quiet`, sem subir seus serviços ou imprimir configuração interpolada. O arquivo temporário com credenciais administrativas é removido antes de montar o diretório de certificados na API.

O procedimento prevê build multi-stage, inspeção não root/ausência de SDK/fontes/arquivos locais na imagem, provisionamento/migrations **somente** no SQL recém-criado, readiness200 via API restrita, probe HTTPS real com validação, Swagger/OpenAPI404 em Production, JWT401, corpo acima de16KiB413 e live200/ready503 quando seu SQL é parado, seguido de recuperação. Verifica saída por etapa, completion e limpeza dos próprios recursos/segredos temporários; falha de limpeza torna a execução não aprovada. Não é scanner de CVEs de imagens nem análise forense de todas as camadas. Esse procedimento está **preparado, ainda não comprovado por Docker real**.

O workflow preservou permissões mínimas e todos os passos anteriores, acrescentando auditoria e build diagnóstico sem push/deploy. Não há credenciais de hospedagem ou actions externas novas. Validação real do workflow será posterior a publicação autorizada; não se simula Success.

## Reprodução externa e critérios pendentes

Executar em PowerShell com SDK compatível, rede para nuget.org e Docker Linux acessível; conferir cada código antes de prosseguir:

```powershell
& C:\FinanceFlow\scripts\Test-DockerSuite.ps1
& C:\FinanceFlow\scripts\Test-DependencyAudit.ps1
& C:\FinanceFlow\scripts\Test-OperationalImage.ps1
```

1. Suíte: `.local/8a-docker-results/EXECUCAO` e `.local/8a-docker-tests.log`; exigir **900/900**, 116/189/595, três XMLs e saídas zero, sem skips/runner errors.
2. Dependências: `.local/8a-nuget-results/EXECUCAO`; exigir audit.exitcode0, índice válido, reports de diretas/transitivas, restores sem NU1900–NU1905 e summary completed=true. Inventário e advisories são preservados mesmo se houver reprovação. Resultado deve ser datado; não declara projeto livre de vulnerabilidades.
3. Imagem: `.local/8a-operational-results/EXECUCAO`; exigir procedure.exitcode0, completion, checks HTTP, códigos por etapa/limpeza. Recursos persistentes existentes não devem ser iniciados ou modificados. Certificado temporário não é renovação do certificado do usuário.

A auditoria final da 8A depende dessas evidências e da avaliação de qualquer vulnerabilidade efetivamente encontrada. NuGet e imagem não estão aprovados por inferência. 8A não publicada, CI nova pendente; 8B/8C e requisitos de hospedagem permanecem separados.

## Git, inventário e preservação

São **13 arquivos locais: seis modificados e sete novos**:

| Arquivo | Alteração |
|---|---|
| src/FinanceFlow.Api/Program.cs | Único arquivo de produção alterado: filtros de log e política no-store |
| .dockerignore | Exclusão dos arquivos locais sensíveis e artefatos de desenvolvimento |
| .github/workflows/build.yml | Auditoria NuGet e build de imagem, sem publicar |
| scripts/Test-DockerSuite.ps1 | Somente caminhos da 8A e contagem de 900, mantendo execução integral |
| README.md | Publicação da 7C e estado real da 8A |
| docs/etapa-7/README.md | Somente confirmação posterior de publicação/CI e fechamento da Etapa 7 |
| scripts/Test-DependencyAudit.ps1 (novo) | Auditoria reproduzível, fonte oficial e falha se inconclusiva |
| scripts/Test-OperationalImage.ps1 (novo) | Build/validação HTTPS/SQL de imagem com recursos exclusivos descartáveis |
| tests/FinanceFlow.IntegrationTests/OperationalSecurityTests.cs (novo) | 11 casos HTTP/log/HSTS/proxy/cache |
| tests/FinanceFlow.IntegrationTests/OperationalSecuritySqlTests.cs (novo) | Dois cenários SQL: identidade/cache/revogação e erro de commit |
| docs/etapa-8/README.md (novo) | Escopo 8A, 8B/8C pendentes |
| docs/etapa-8/entrega-8a-validacao.md (novo) | Matriz, achados, evidências, limitações e reprodução |
| docs/etapa-8/seguranca-e-operacao.md (novo) | Proteções atuais e requisitos operacionais futuros |

O manifesto SHA-256 inicial cobriu **196 arquivos** de produção/testes/scripts/configuração: **99 em src, 85 em tests**, seis scripts, workflow, Dockerfile, Compose, props e NuGet.Config. Conferência posterior: **193 preservados**, somente Program.cs, workflow e script funcional alterados nesse conjunto. Todos os 85 arquivos anteriores de testes e os outros 98 de src permanecem idênticos; Domain/Application, autenticação, revogação, finanças, DbContext, migrations, privilégios, Snapshot e QueryAnalysis não foram alterados. Os sete arquivos novos estão separados no inventário, não eram parte dos hashes iniciais.

A varredura de **16 revisões Git**, incluindo documentação, não encontrou arquivos com padrões de bloco de chave privada ou JWT literal longo; pesquisa de atribuições literais longas de password/signingKey no conteúdo versionado não encontrou candidatos. Histórico de nomes sensíveis contém apenas `.env.example` com valores vazios. Não foi detectado segredo real que exigisse rotação, mas buscas por padrões não cobrem todo formato possível e não certificam histórico livre de segredos. Nenhum valor local foi lido/impresso para essa verificação.

**git diff --check aprovado**, whitespace dos sete arquivos novos sem problemas, branch **main**, HEAD **7e736f5c289a4c9c68b7f565ca096fdc220b0263**, staging vazio. Não houve add/commit/push/reset/clean, tag/release/deploy, mudança de dependência/schema/grants ou acesso aos bancos/containers persistentes. Os procedimentos externos só podem modificar os recursos descartáveis que eles próprios criam; não substituem a autorização necessária para operar o ambiente persistente.

**Implementação local preparada para validação externa.** Sem achado bloqueante novo comprovado após as correções; a aprovação da 8A exige os resultados externos, auditoria final e publicação/CI autorizadas. Não se declara a Etapa 8 concluída ou a auditoria de dependências resolvida.

## Validações externas e correção pontual do procedimento — 28/11/2026

Este registro posterior preserva os resultados e limitações históricos acima. As execuções abaixo são **do usuário**, não testes Docker executados no sandbox.

### Evidências preservadas

- Suíte **20261128-002919-177-53f26d**: três XMLs conferidos, **900/900** (116 Domain, 189 Application, 595 Integration), zero falhas, ignorados e erros do runner. Restore/build/três módulos/Docker com códigos zero. Não houve nova execução da suíte nesta correção.
- Auditoria NuGet **20261128-004426-299-7adc0079**: audit.exitcode **0**, SDK **10.0.404**, summary completed=true, restoreSucceeded=true e lista de vulnerabilidades vazia. Os inventários/relatórios abrangem sete projetos da solução e QueryAnalysis, **259 ocorrências de pacote**, sem erros/warnings de consulta; os dois restores não registram NU1900–NU1905. Índice oficial nuget.org preservado, base de20/11 e atualização de27/11/2026 23:35:11 UTC. Todos os sete códigos registrados são zero. É uma auditoria concluída sem vulnerabilidades conhecidas identificadas **naquele grafo/data/fonte**, não declaração de projeto livre de vulnerabilidades. A pendência histórica de consulta NuGet fica resolvida por essa evidência externa, não por inferência da ausência de avisos. Não houve nova auditoria nem alteração de pacotes nesta correção.
- Operação **20261128-004659-944-2fb0d177**: docker-version, compose-config, image-build e image-user com saída **0**. O build realmente concluiu restore/publish/multi-stage; Config.User retornou **1654**. Isso não comprova que todas as verificações internas do runtime ou saúde da imagem passaram.

### Causa raiz comprovada

`image-runtime.exitcode` contém **2** e o log do shell registra substituição de comando incompleta, esperando `)`. `procedure.exitcode` contém **1**. A falha ocorreu antes da criação de rede/SQL/API/volume e antes de provisionamento, migrations ou verificações HTTP.

O código anterior encaminhava um argumento a `sh -c` contendo:

```sh
test "$(id -u)" != 0 && test ! -d /usr/share/dotnet/sdk && ...
```

O literal PowerShell de aspas simples preservava `$()` corretamente; **não era interpolação de `id` no PowerShell**. A falha estava na serialização legada de argumentos nativos do Windows PowerShell5.1: as aspas duplas internas interrompiam o agrupamento do argumento composto. O teste com um executável .NET que registra argv recebeu **oito argumentos em vez de sete**, com o programa dividido em `test $(id` e `-u) != 0 && ...`. O segundo trecho foi interpretado pelo shell como argumento adicional/nome do comando. O shell POSIX disponível com Git reproduziu **exit2** e o mesmo EOF/`)` ausente, sem Docker.

A [documentação oficial de passagem de argumentos nativos](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_parsing#passing-arguments-that-contain-quote-characters) distingue o comportamento legado e as mudanças do PowerShell7.3. A correção não altera a preferência global de passagem de argumentos nem depende de escape exclusivo de uma versão.

### Correção mínima e demais chamadas

Somente o comando de `image-runtime` e seu comentário explicativo foram ajustados:

```sh
test $(id -u) -ne 0 && test ! -d /usr/share/dotnet/sdk && ...
```

`id -u` produz um único token numérico confiável; a comparação numérica rejeita UID0 e saída vazia/inválida. Por isso não são necessárias aspas duplas internas nessa substituição específica. **Não foi adotada remoção genérica de aspas** em parâmetros, caminhos ou outros comandos. Os seis testes de ausência de SDK/fontes/Git/.local/.env/appsettings.Local.json, o encadeamento `&&` e `dotnet --list-runtimes` permanecem. Não há relaxamento da verificação de usuário não root.

As demais chamadas foram revisadas: o shell de espera SQL mantém as aspas simples de `SELECT 1`; templates JSON de inspeção não contêm aspas duplas internas; caminhos com espaços continuam elementos separados dos arrays; variáveis sensíveis continuam fornecidas por nome de ambiente. Inspeção do estado/código dos containers de ferramentas, timeouts, validação TLS, porta de loopback, restauração do ambiente e limpeza restrita permanecem inalterados.

Não houve alteração em `Docker-Step`, na captura de LASTEXITCODE ou no tratamento de falhas. O próprio artefato externo comprova a preservação do código nativo2 e a reprovação do procedimento com1, mesmo com limpeza bem-sucedida. Código zero não é inferido de logs parciais.

### Verificações desta correção

| Verificação no sandbox | Evidência real |
|---|---|
| PowerShell instalado | **5.1.26100.9818**; `pwsh`7 não disponível, portanto não houve execução nativa em7 |
| Parser PowerShell | Script corrigido sem erros de sintaxe; sem recurso específico de uma versão |
| Argv nativo antes/depois | Antes: oito argumentos e `sh` exit2; depois: **sete**, com programa completo preservado byte a byte como string |
| Revisão de argumentos Docker | **26 pontos de chamada**: 18 via Docker-Step e oito diretos, incluindo caminhos sintéticos com espaços, templates e espera SQL; todos preservados no executável nativo de diagnóstico |
| Parser POSIX | Programa corrigido e espera SQL com `sh -n -c`, **exit0** |
| Comportamento sintético | Dez casos: UID1654 passa; UID0, falha de id e cada um dos seis diretórios/arquivos proibidos reprovam; falha simulada do dotnet mantém **exit23** |
| Recursos usados nos testes | Somente utilitário argv e harness em `.local/8a-operational-fix`; sem certificados, credenciais, banco ou imagem novos |
| Docker real no sandbox | `docker version` **1**, acesso ao arquivo de configuração negado e engine inacessível; não foi executado novo build/runtime de imagem |

O harness substitui somente `id`, testes de existência e `dotnet` por resultados sintéticos controlados para provar os ramos do programa; **não prova o conteúdo ou funcionamento de uma imagem Docker**. O executável argv verifica a fronteira nativa real do PowerShell5.1, não é uma função PowerShell que apenas repete o array recebido. O mesmo argumento sem aspas internas é compatível com os modos de passagem documentados do PowerShell7; essa versão não foi executada aqui. Não foram adicionados testes à suíte ou dependências ao repositório: o total funcional continua **900**.

### Limpeza da tentativa externa

`image-cleanup.log` registra remoção da tag diagnóstica `financeflow-api:8a-20261128-004659-944-2fb0d177` e do manifesto correspondente, com **exit0**. O diretório `private` está vazio: os arquivos efêmeros foram removidos. O comando do runtime usou `--rm`; não há inspeção posterior do daemon disponível no sandbox. As etapas de criação de rede, volume, SQL e API não foram alcançadas, e seus flags de criação permaneceram false. Nenhum recurso persistente foi iniciado, consultado ou removido para confirmar essa conclusão. Não foi executado prune ou limpeza de cache de build.

### Preservação, Git e próxima execução

Foram registrados hashes SHA-256 antes/depois para **250 arquivos visíveis ao Git**, incluindo **99 de produção, 87 de testes e oito scripts**, e para os **43 arquivos** das três execuções externas. Somente **scripts/Test-OperationalImage.ps1** e **este documento** mudaram nesta intervenção; os outros 248 arquivos, Dockerfile, Compose, dependências, workflow e demais scripts foram preservados. Todos os 43 artefatos externos continuam idênticos. Manifestos e diagnósticos permanecem ignorados em `.local/8a-operational-fix`.

Branch **main@7e736f5c289a4c9c68b7f565ca096fdc220b0263**, staging vazio; o inventário local da 8A permanece **13 arquivos (seis modificados/sete novos)** contra a baseline. `git diff --check` e whitespace dos arquivos novos aprovados. Não houve add/commit/push/reset/clean, alteração de código/testes/Dockerfile/Compose, rotação de segredos/certificados ou início de8B/8C.

Reexecutar **somente** a validação operacional, em Windows PowerShell5.1 ou PowerShell7:

```powershell
& C:\FinanceFlow\scripts\Test-OperationalImage.ps1
```

Exigir procedure.exitcode0, completion, verificações HTTP/saúde e todos os códigos das etapas/limpeza aprovados na **nova** execução. A imagem operacional ainda não está aprovada; suíte funcional900/900 e auditoria NuGet externas permanecem válidas para os arquivos preservados.

**CORREÇÃO DO PROCEDIMENTO OPERACIONAL 8A IMPLEMENTADA — PRONTA PARA REVALIDAÇÃO EXTERNA.**

## Auditoria técnica final — 28/11/2026

**Parecer: NÃO APROVADA PARA COMMIT.** As três execuções externas bem-sucedidas apresentadas foram conferidas e estão aprovadas para os cenários efetivamente exercitados. A aprovação da entrega foi interrompida por um novo **P2 no controle de completude dos relatórios de dependências**, descrito abaixo. Não se trata de advisory encontrado nem de falha financeira/autenticação, e não invalida os relatórios externos reais, que estão completos. Não houve correção de código, testes, scripts ou workflow nesta auditoria.

### Suíte funcional e baseline

Foram lidos integralmente os três XMLs e o console de `.local/8a-docker-results/20261128-002919-177-53f26d`, além dos seis arquivos de exit code. **900/900: 116 Domain, 189 Application, 595 Integration**, zero falhas/ignorados/erros do runner. Restore/build/três módulos/Docker têm saída0. O console externo não registra NU1900; a conclusão de dependências, entretanto, vem da auditoria separada, não desse fato.

A comparação ordinal de **nomes e multiplicidades** com `.local/7c-docker-results/20261127-004756-385-23c9ec` confirmou **887 preservados, nenhum removido e exatamente13 novos Integration**. São quatro casos de cache de erros, dois de privacidade de logs por ambiente, dois de HSTS por ambiente, três de proxy/IP/CORS e dois SQL. Os arquivos anteriores de testes não têm diff; não foram adaptados, removidos ou enfraquecidos.

Os dois novos casos SQL constam como **Pass**, sem saída antecipada ou skip:

- `OperationalSecuritySqlTests.Tokens_profiles_and_revocation_responses_are_not_stored`: cadastro/login/perfil com usuário persistido e JWT real, identidade conferida, no-store em sucesso/logout e rejeição401 do token revogado com Bearer.
- `OperationalSecuritySqlTests.Failed_commit_does_not_log_the_raw_exception_and_preserves_rollback`: transação SQL real com identidade restrita, interceptor alcançado, mesma exceção controlada de commit propagada, marcador ausente do log, rollback, CurrentTransaction=null e SELECT posterior válido. Esse teste comprova privacidade no caminho EF de transações; não se atribui a ele um deadlock/timeout SQL real que não induziu.

IdentitySqlFixture inicia SQL Server2022 por Testcontainers, provisiona/migra somente seu banco descartável e não contém fallback InMemory/SQLite. As asserções posteriores desses casos foram alcançadas porque ambos passaram. As sondas HTTP pertencem somente ao assembly de testes, não à API publicada. O classificador financeiro, SnapshotReadSession e as regras financeiras não foram alterados.

### Auditoria NuGet externa concluída

Artefatos completos de `.local/8a-nuget-results/20261128-004426-299-7adc0079` lidos nesta auditoria: índice oficial, dois restores, quatro relatórios JSON, stderr, versão do SDK, summary e sete códigos de saída. A conclusão efetiva foi em **2026-11-28T03:44:48.1743279Z**, com SDK **10.0.404**, fonte **https://api.nuget.org/v3/index.json**, índice com base20/11/2026 e atualização27/11/2026 23:35:11 UTC.

| Item real conferido | Resultado |
|---|---|
| Solução | Sete projetos, com o mesmo conjunto de paths da solução/inventário/relatório vulnerável |
| QueryAnalysis | Um projeto adicional, inventariado e consultado separadamente |
| Inventários | Diretas e transitivas; **259 ocorrências / 105 pares únicos pacote-versão** |
| Relatórios vulneráveis | version1, parâmetros vulnerable/include-transitive e fonte oficial; todos os projetos presentes, nenhum advisory listado |
| Restores/consultas | Todos os códigos0; stderr vazio; nenhum NU1900–NU1905 nos dois logs de restore |
| Resumo | restoreSucceeded=true, completed=true, vulnerabilities=[] |

**Pendência histórica de acesso à fonte de vulnerabilidades encerrada para esse grafo/data/fonte.** Não se declara o projeto livre de vulnerabilidades, não se extrapola a auditoria NuGet para CVEs da imagem/OS, e não foram alteradas versões. O relatório CLI1 sem vulnerabilidades pode legitimamente conter somente o path de cada projeto, sem frameworks; isso foi observado nos JSONs reais e deve ser preservado numa correção do validador.

### Achado bloqueante P2 — relatórios incompletos aceitos como completos

**Local:** `scripts/Test-DependencyAudit.ps1:45` e `:71`. A validação verifica apenas uma contagem mínima de projects e mensagens de warning/error. No PowerShell, `@($null).Count` resulta1; portanto um objeto `{}` não é rejeitado nesse teste. Um relatório com somente um dos sete projetos também satisfaz a contagem mínima. Não há conferência do esquema básico, da identidade dos projetos esperados ou da completude da cobertura. `completed` depende somente do restore e do número de advisories percorridos; um objeto sem projetos/advisories pode assim gerar uma conclusão falsa de completude.

A reprodução foi **sintética, sem rede, Docker ou nova auditoria real**: o script original foi executado em processo PowerShell isolado, com comandos externos substituídos por replay dos inventários/índice já fornecidos e resultados controlados. Não se modificou o script. Os restores simulados retornaram0 para isolar a validação dos relatórios.

| Relatório vulnerável sintético | Exit do procedimento | completed | Avaliação |
|---|---:|---|---|
| `{}` no lugar do relatório | 0 | true | Falso sucesso de integridade reproduzido |
| Somente o primeiro projeto do JSON real da solução | 0 | true | Cobertura parcial aceita |
| JSON malformado `{` | 1 | false/sem summary | Controle de parsing rejeita corretamente |

Evidências ignoradas em `.local/8a-final-audit/`: `Replay-IncompleteAudit.ps1`, `incomplete-report-reproduction.json`, logs e relatórios sintéticos. Esses resultados **não são novas consultas NuGet** nem alteram as conclusões dos artefatos externos completos. Não foi demonstrado bypass dos avisos de vulnerabilidade do restore, que permanece configurado com auditoria all/low e NU1900–NU1905 como erros. O impacto é emitir aprovação/marker de completude sem a cadeia de evidências exigida, inclusive no procedimento chamado pela CI. Gravidade **P2: médio, integridade da validação operacional**, sem corrupção financeira ou pacote vulnerável demonstrado.

**Proposta mínima, não implementada:** validar o objeto raiz e schema/output-version; exigir projects não nulo, paths válidos/únicos e conjunto exato esperado, com caminhos normalizados para o SO. Confrontar solução/configuração, inventários e relatórios de vulnerabilidade, incluindo QueryAnalysis. Preservar a forma oficial de relatório sem advisories (projetos somente com path, frameworks ausentes), em vez de exigir campos que a CLI omite legitimamente. Rejeitar projetos ausentes/duplicados/inesperados, documento `{}`/null e inventários sem cobertura. Só emitir completed=true após validar todos os artefatos. Acrescentar regressões dirigidas com relatório real limpo como controle positivo e objetos vazios/parciais/duplicados/malformados como negativos, sem atualizar dependências ou mexer na suíte financeira.

Uma correção restrita desse validador não exige repetir os900 testes ou a validação operacional da imagem enquanto produção/testes/configuração permanecerem intactos. Será necessária a validação dirigida do procedimento corrigido e reavaliação deste parecer. Não foi solicitada nem executada a correção durante esta auditoria de leitura.

### Validação operacional real da imagem

Foram lidos **todos os77 arquivos** de `.local/8a-operational-results/20261128-005826-715-6ba5644d`, incluindo logs, JSONs de estado/conclusão e **39 códigos registrados, todos0**. `completion.json`: completed, productionImage, restrictedReadiness e recovery=true. Esse último marcador identifica o cenário de configuração Production, **não** prontidão para hospedar um produto financeiro.

| Etapa efetivamente exercitada | Evidência / resultado |
|---|---|
| Docker e Compose | Engine29.9.3; config --quiet com env sintética, sem subir o Compose persistente; códigos0 |
| Build multi-stage | image-build0, SDK10.0.404 no build e runtime ASP.NET10.0.15; restore/publish concluídos |
| Usuário/runtime | Config.User **1654**; teste id -u não zero passou em image-runtime0. UID em execução não foi impresso separadamente |
| Conteúdo final | Os seis testes negativos de `/usr/share/dotnet/sdk`, `/app/src`, `/app/.git`, `/app/.local`, `/app/.env`, `/app/appsettings.Local.json` passaram; runtime lista Microsoft.NETCore.App e Microsoft.AspNetCore.App10.0.15 |
| Marcadores e limites da inspeção | O procedimento não criou arquivos-canário adicionais; marcadores de privacidade são exercitados na suíte funcional. Não se atribui à imagem uma varredura de todos os segredos/camadas ou de todo arquivo-fonte possível |
| Rede e volume descartáveis | Nomes únicos financeflow-8a-20261128-005826-715-6ba5644d; ausência prévia do volume e label de propriedade conferidos; SQL sem porta publicada no host |
| SQL operacional | Criação/start e sqlcmd de espera com saída0 |
| Provisionamento/migration | Provision-before, migration e provision-after com attach/inspect/exit0, estado exited e OOMKilled=false; mensagens de migrations aplicadas e privilégios conferidos |
| Identidade da API | Código do procedimento fornece FinanceFlowApi somente à API; DatabaseTasks verifica privilégio mínimo nas chamadas de provisionamento; readiness real200 usa essa conexão restrita |
| API e HTTPS | Production; listener HTTPS8443, certificado efêmero ro; host **127.0.0.1:58834**; curl --cacert/--proto=https e probe com certificado correspondente passaram, sem -k ou bypass global |
| Documentação/autorização | OpenAPI404, Swagger404 e users/me401 sem JWT. Login/JWT real/revogação são comprovados pela suíte funcional, não por esse smoke test de imagem |
| Limite de corpo | POST login acima de16KiB retornou **413**, em Kestrel real, com log seguro de BadHttpRequestException/TraceId |
| Saúde/recuperação | health/live/ready200; após parar somente seu SQL, live200 e ready503; após iniciar o mesmo SQL, ready200 |
| Logs | API não expõe corpo/credenciais/mensagem bruta na falha observada; avisos de Data Protection e precedência de portas preservados, sem supressão artificial |
| Limpeza | Cinco containers nomeados (API, SQL e três ferramentas), rede, volume próprio e imagem/tag diagnóstica removidos com exit0; diretório private sem arquivos |

Há **dez verificações HTTP bem-sucedidas registradas**, não necessariamente dez requisições totais: tentativas transitórias de recuperação podem não gerar linha de sucesso. A consulta inicial de ausência do volume gerou o esperado “no such volume”; é uma precondição negativa aceita explicitamente pelo script, não uma etapa obrigatória que foi ignorada. Os39 arquivos de exit code das etapas concluídas são todos0.

A correção de quoting anterior ficou restrita à expressão numérica sem aspas internas; todos os demais testes de segurança permanecem. O defeito original está preservado em `.local/8a-operational-results/20261128-004659-944-2fb0d177`, com image-runtime2/procedure1 e cleanup0. **Windows PowerShell5.1 foi validado efetivamente; execução em PowerShell7 não foi demonstrada.** Não houve nova execução do procedimento nesta auditoria, nem consulta ao ambiente persistente. A preservação desse ambiente é sustentada pelo código dos recursos únicos e pelos nomes/estados/limpezas dos artefatos, sem inspeção dos containers do usuário.

### Segurança, preservação de contratos e CI

| Gravidade / tema | Parecer final |
|---|---|
| P0/P1 | Nenhum novo achado comprovado nesta auditoria delimitada |
| P2 — cache sensível | Correção validada: API inteira com no-store, inclusive erros; sequência SQL de token/perfil/logout/revogação Pass |
| P2 — logs de framework | Correção validada: Query/Connection/Transaction e Hosting.Diagnostics protegidos nos caminhos testados, mantendo tipo/TraceId; regressão SQL de commit Pass |
| P2 — contexto Docker | Correção revisada: Local.json/P12 e diretórios locais excluídos; build real e ausência dos caminhos verificados no runtime. Não é análise forense de todas as camadas |
| **P2 — integridade dos relatórios NuGet** | **Novo, aberto e bloqueante para commit**, com falso sucesso sintético reproduzido; nenhuma correção autorizada nesta auditoria |
| P3 / limites de cobertura | PS7 não executado, sem canário adicional de build, sem scan de CVEs do OS ou teste de penetração completo; nenhuma alegação de segurança absoluta |
| P3 / operação futura | Provedor/TLS/proxy/hosts, backups/restauração, rotação, observabilidade, retenção e recuperação de conta ainda necessários antes de hospedagem; limiters locais e licenciamento Developer delimitados |

O diff de produção contém somente filtros de logging e extensão de no-store. Não remove ETag/If-Match, altera JSON/status ou muda identidade financeira. Handler seguro e infraestrutura Snapshot continuam os publicados; os filtros não suprimem o handler seguro ou o aviso próprio de retirada do pool. Regras financeiras, JWT/revogação, idempotência, RowVersion, DbContext, migrations, índices, grants, dependências e ferramenta QueryAnalysis foram preservados. Não há novo endpoint financeiro; sondas existem somente no host de teste.

Workflow mantém contents:read, checkout/setup oficiais, Docker obrigatório, restore, Release build e suíte completa com SQL real, sem continue-on-error/skips. Acrescenta auditoria NuGet e build de imagem com tag CI, sem push/deploy. Erros nativos/parsing/advisory de restore são propagados, **mas a validação de relatórios incompletos tem o P2 descrito acima**. A CI nova não foi executada no GitHub; não se declara CI#16 aprovada.

### Escopo documental e Git

Inventário da 8A contra main@**7e736f5c289a4c9c68b7f565ca096fdc220b0263**: **13 arquivos (seis modificados/sete novos)**, listados na seção anterior, sem mudanças de escopo. Nesta auditoria foram atualizados **somente README.md, docs/etapa-8/README.md e este documento**, registrando o bloqueio; não houve correção de script, produção, teste, workflow ou dependência. `seguranca-e-operacao.md` continua preservado, pois suas limitações ainda se aplicam.

Hashes antes/depois cobrem **250 arquivos do repositório** e **120 artefatos** das quatro execuções externas: **247 arquivos preservados**, incluindo 99 de produção, 87 de testes, oito scripts, Dockerfile, Compose, props/dependências e workflow; todos os 120 artefatos idênticos. Os 250 hashes atuais também coincidiram integralmente com o manifesto posterior à correção de quoting, antes das edições documentais desta auditoria. Isso mantém aplicáveis as evidências funcionais e operacionais.

`git diff --check` e whitespace dos arquivos novos aprovados; staging vazio, branch main e HEAD da baseline inalterados. Não houve add/commit/push/reset/clean, repetição de restore/build/testes ou auditorias externas, criação/início de containers, acesso a banco persistente ou mudanças em segredos/certificados. O único ensaio adicional foi o replay sintético isolado que comprovou o novo achado, com artefatos ignorados em `.local/8a-final-audit`.

**NÃO APROVADA PARA COMMIT.** Falta corrigir e validar o controle de completude dos relatórios NuGet e reavaliar a aprovação. As execuções reais de900/900, NuGet e imagem continuam preservadas e aprovadas em seus cenários. 8A não publicada, CI nova pendente; 8B/8C não iniciadas. Esta reprovação não declara vulnerabilidade em pacote, corrupção financeira ou prontidão para dados reais.

## Correção do P2 de integridade do validador NuGet — 28/11/2026

**Correção local implementada e regressão dirigida aprovada; nova execução externa ainda pendente. A8A não está aprovada para commit.** Este registro é posterior ao parecer de reprovação e não o apaga. Não se reabre a pendência histórica de consulta à fonte: a execução real de28/11 permanece concluída para seu grafo/data, sem advisories identificados. Nenhuma nova consulta à fonte foi feita nesta intervenção.

### Causa e mudança mínima de responsabilidade

A condição anterior usava uma contagem mínima de projects e um total global de pacotes; não demonstrava cobertura. `{}` e projetos parciais podiam chegar a completed=true. O procedimento agora separa obtenção dos artefatos da validação específica do formato em `scripts/DependencyAudit.Validation.ps1`. Esse arquivo não faz rede, build, restore ou escrita; contém somente leitura e conferência dos dados usados pelo auditor real. A regressão executa esse mesmo código pelo script principal, sem substituir suas funções de validação.

Foram usados os quatro relatórios reais da execução **20261128-004426-299-7adc0079**, a [documentação do comando/versão JSON](https://learn.microsoft.com/en-us/dotnet/core/tools/dotnet-package-list) e o [renderer oficial de formato1](https://source.dot.net/NuGet.CommandLine.XPlat/ListPackage/ListPackageJsonRenderer.cs.html). O formato oficial pode omitir frameworks no relatório sem advisories e listas de pacotes num framework sem dependências; warnings/errors também podem aparecer em `problems`. Esses casos foram considerados explicitamente, sem exigir campos que a CLI omite legitimamente.

### Critérios implementados

| Informação | Conferência do procedimento corrigido |
|---|---|
| Projetos esperados | Lidos de FinanceFlow.slnx e do csproj independente de QueryAnalysis; arquivos precisam existir; nenhum número fixo de projetos |
| Identidade dos projetos | Caminhos completos normalizados, incluindo relatórios relativos à raiz; comparação conforme o SO, sem usar somente basename; ausentes/duplicados/inesperados rejeitados |
| Frameworks e localização do grafo | `dotnet msbuild -getProperty:TargetFramework,TargetFrameworks,ProjectAssetsFile`, sem build/restore nessa etapa; avaliação inclui imports como Directory.Build.props |
| Cobertura do inventário | Todos os frameworks avaliados precisam constar; pacotes conferidos por id/versão contra targets do project.assets.json restaurado; bibliotecas tipo project não são contadas como pacotes |
| Formatos suportados | Relatório CLI **1** e grafo restaurado **4**, efetivamente usados pelo SDK10.0.404; versões desconhecidas falham de forma segura |
| Estrutura JSON | Arquivo existente/não vazio, parsing válido, raiz objeto, versão numérica, parâmetros corretos e coleções tipadas; `{}`, null, raiz array e estruturas incompatíveis rejeitados |
| Pacotes | IDs/versões não vazios e válidos, requestedVersion em pacotes diretos, ausência de duplicações e completude em relação ao grafo independente |
| Relatório filtrado de vulnerabilidades | Mesmo conjunto exato de projetos; frameworks podem estar ausentes quando não há advisories; quando presentes, devem corresponder ao inventário; pacotes/versões/classificação direta-transitiva também precisam coincidir |
| Advisories | Coleção não vazia para pacote listado como vulnerável, gravidade conhecida e URL HTTPS absoluta sem credenciais; dado incompleto não é convertido em “sem vulnerabilidades” |
| Fonte/índice/diagnósticos | Fonte oficial configurada, índice estruturado com atualização/URL válidos; warnings/errors/diagnósticos desconhecidos e `problems` impedem sucesso |
| Subprocessos | Códigos de SDK, metadados, restore e consultas conferidos e registrados; preservados NuGetAudit=true, modo all, nível low e NU1900–NU1905 como erros |
| Artefatos e conclusão | SDK não vazio, relatórios/índice/metadados obrigatórios; summary começa com completed=false e só recebe true após toda a cobertura válida, restores aprovados e zero advisories |
| Falha/reutilização | Diagnóstico por projeto/framework/campo, artefatos mantidos e exit não zero; diretório de resultado não vazio é recusado sem sobrescrever evidências históricas |

Um projeto legitimamente sem pacotes é aceito quando seu grafo restaurado está vazio. Um inventário que omite pacotes de um grafo não vazio é rejeitado. Não há constantes de259 ocorrências ou105 pares no algoritmo: ambos são calculados. A consulta de vulnerabilidades é filtrada por natureza; não se exige nela a presença de todos os pacotes saudáveis ou de todos os frameworks sem advisories.

### Regressão versionada, sem rede

`scripts/Test-DependencyAuditRegression.ps1` executa o auditor real em processos PowerShell filhos, substituindo somente as fronteiras de subprocessos/HTTP. Não substitui o parser, as comparações, o acesso aos arquivos, a validação do grafo ou a geração de summary/exit code. Cada cenário tem diretório próprio; negativos exigem exit não zero, completed=false e diagnóstico correspondente ao defeito esperado. O controle de advisory também exige que o achado conste do resumo, evitando aprovação de um teste que falhe por outra causa.

Fixtures em `scripts/fixtures/dependency-audit-v1`: quatro JSONs reais, com somente paths tornados portáveis; índice capturado; projeções independentes dos grafos restaurados (frameworks, identidade e tipo de biblioteca). As projeções são dados de teste do restore simulado, não arquivos para um restore real. Mutar um relatório não altera esse grafo de referência. Advisories sintéticos usam example.invalid e não afirmam vulnerabilidade real em qualquer pacote da fixture.

| Grupo | Casos exercitados |
|---|---|
| Legítimos —4 | Relatórios completos; projeto sem dependências com arrays vazios; caminhos relativos; índice de uma entrada |
| JSON/artefatos | `{}`, null, raiz array, JSON malformado, relatório obrigatório ausente, SDK vazio, versão não suportada e índice inválido |
| Projetos | Coleção ausente/vazia; projeto ausente; somente parte dos projetos; duplicado; inesperado com mesmo basename; ferramenta com relatório incompleto |
| Frameworks/pacotes | Framework obrigatório ausente/duplicado/inesperado; estrutura de pacotes inválida; pacote omitido do inventário; duplicado; requestedVersion ausente; grafo restaurado ausente |
| Coerência/advisories | Versão divergente entre inventário e relatório; advisory presente; gravidade inválida; URL ausente; fonte de relatório incorreta |
| Falhas de operação | Fonte indisponível; restore falho; consulta falha; falha exclusiva de QueryAnalysis; warning oficial em problems mesmo com consulta retornando0 |

**37 casos: quatro controles positivos e33 negativos**, sem alterar a contagem funcional de900. Os cenários de falha são respostas controladas dos subprocessos, não novas falhas reais da fonte NuGet.

### Resultados efetivamente executados

| Execução local | Resultado |
|---|---|
| Windows PowerShell | **5.1.26100.9818** |
| Regressão com fixtures versionadas | **37/37**, exit0; `.local/8a-nuget-regression-results/20261128-012706-533-e77344d4` |
| Replay dos relatórios externos originais | **37/37**, exit0; `.local/8a-nuget-regression-results/20261128-012706-935-459176c4` |
| Controle positivo histórico | completed=true, reportsValidated=true, **259 ocorrências e105 pares únicos**, sem advisories; números derivados dos relatórios, não hardcodados |
| Casos negativos | Todos com exit1, completed=false e diagnóstico esperado; incluindo os dois falsos sucessos originais |
| Metadados/grafo reais em leitura | Avaliação MSBuild sem build/restore e conferência dos sete projetos contra seus assets existentes: inventário da solução com210 ocorrências aceito; ferramenta/total também conferidos nos replays |
| Sintaxe | Scripts PowerShell modificados/novos analisados pelo parser disponível |
| PowerShell7/Linux | Não disponíveis/executados no sandbox; não há comprovação de runtime nessas plataformas. Código usa recursos compatíveis e trata explicitamente a diferença de enumeração de arrays JSON |
| Validações não afetadas | Não foram repetidos restore/build da aplicação,900 testes, consulta NuGet real ou procedimento operacional Docker |

Foram mantidas as rodadas intermediárias de30/35/36 casos, sem sobrescrever resultados. As duas execuções finais acima incluem todos os37 cenários e as verificações finais de contagem/diagnóstico.

### CI, arquivos e preservação

O workflow recebeu **somente uma etapa adicional de regressão offline**, antes da auditoria NuGet real. Todos os estágios anteriores permanecem, inclusive Docker obrigatório, restore, Release build, suíte completa e build da imagem, sem push/deploy. Esse ajuste faz a CI rejeitar uma regressão do próprio validador antes de confiar no seu resultado. A CI modificada ainda não foi executada no GitHub.

Alterados nesta correção: `scripts/Test-DependencyAudit.ps1`, `.github/workflows/build.yml`, README principal e os dois documentos de estado/validação da8A. Novos: `scripts/DependencyAudit.Validation.ps1`, `scripts/Test-DependencyAuditRegression.ps1` e sete arquivos de fixtures (seis JSONs/README). Não houve alteração em produção,900 testes, dependências, migrations/índices/grants, Dockerfile, Compose ou `Test-OperationalImage.ps1`/`Test-DockerSuite.ps1`.

Manifestos antes/depois em `.local/8a-nuget-integrity-fix`: dos250 arquivos iniciais, **245 preservados**, incluindo99 de produção,87 de testes e os demais scripts não afetados. Os **120 artefatos externos** permanecem idênticos por SHA-256, mantendo válidos os900/900 e a execução operacional aprovada. O manifesto inicial de artefatos agrupou paths/hashes em arrays pela enumeração do PS5.1; foi normalizado em arquivo separado e conferido contra o manifesto da auditoria anterior, sem sobrescrever os originais. Não houve alteração das evidências.

Working tree contra main@**7e736f5c289a4c9c68b7f565ca096fdc220b0263**: **22 arquivos locais, seis modificados e16 novos**, incluindo a implementação anterior da8A e as fixtures de regressão. Staging vazio e `git diff --check`/whitespace dos arquivos novos aprovados. Não houve add/commit/push/reset/clean, acesso a banco/container persistente ou geração de credenciais/certificados.8B/8C não iniciadas.

### Próxima execução externa — somente o procedimento afetado

```powershell
& C:\FinanceFlow\scripts\Test-DependencyAuditRegression.ps1
& C:\FinanceFlow\scripts\Test-DependencyAudit.ps1
```

Para conferir novamente o replay dos JSONs anteriores, sem rede:

```powershell
& C:\FinanceFlow\scripts\Test-DependencyAuditRegression.ps1 -ReferenceDirectory C:\FinanceFlow\.local\8a-nuget-results\20261128-004426-299-7adc0079
```

A regressão deve aprovar37/37; a auditoria real deve retornar0 com summary completed=true/reportsValidated=true, cobertura válida e nenhum advisory. Se houver indisponibilidade ou advisory novo, conservar os artefatos e avaliar esse resultado separadamente, sem apagar a conclusão histórica de28/11. Não é necessário repetir a suíte900/900 ou o Docker para esta alteração restrita. A aprovação para commit permanece suspensa até revalidar o auditor e reavaliar o parecer final.

**P2 DE INTEGRIDADE DO VALIDADOR NUGET CORRIGIDO — PRONTO PARA REVALIDAÇÃO EXTERNA.**

## Parecer técnico complementar e encerramento do P2 — 29/11/2026

Esta conferência se limita à resolução do P2 do validador e à preservação das evidências já aprovadas. Foram lidos os artefatos das duas novas execuções externas do usuário e revisados os scripts, fixtures e a inclusão da regressão na CI. Não houve nova auditoria geral, execução dos 900 testes, Docker, consulta NuGet ou acesso ao ambiente persistente. As conclusões anteriores e as suspensões de aprovação acima permanecem como histórico; o parecer atual é o registrado nesta seção.

### Regressão externa do procedimento corrigido

Artefatos: `.local/8a-nuget-regression-results/20261128-020812-783-345a6443`. O `regression-summary.json` registra **Windows PowerShell 5.1.26100.9818**, **37 aprovados, zero falhas**. A conferência individual dos resumos, códigos e logs confirmou:

| Controles | Resultado efetivo |
|---|---|
| Quatro positivos | `real-complete`, `legitimate-empty-project`, `relative-paths` e `single-entry-index`: saída 0, `completed=true`, `reportsValidated=true`, contagens esperadas derivadas dos inventários |
| 33 negativos | Saída 1, `completed=false` e diagnóstico correspondente à condição induzida em todos os casos |
| Falsos sucessos originais | `{}` rejeitado por versão ausente; projetos parciais rejeitados por projeto obrigatório ausente |
| Cobertura | Ausência/duplicação de projeto, framework ou pacote; projeto inesperado; framework inesperado; ferramenta incompleta; dependência omitida frente ao grafo restaurado: rejeitados |
| Integridade | JSON malformado, nulo ou array na raiz; arquivo ausente; versão não suportada; estrutura de pacotes inválida; advisory inválido ou divergente do inventário; fonte/índice inválido: rejeitados |
| Falhas e vulnerabilidade | Advisory conhecido, fonte indisponível, restore com falha, consulta com falha, falha exclusiva de QueryAnalysis, aviso da consulta e versão do SDK vazia: impediram aprovação |

Os diagnósticos foram conferidos contra a causa esperada, além do status agregado 37/37. O cenário de advisory conhecido também exige que a vulnerabilidade conste do resumo. Formatos oficiais sem advisories e projetos legitimamente sem dependências continuam aceitos: a ausência legítima de frameworks/pacotes no relatório filtrado de vulnerabilidades não é confundida com um inventário incompleto. A regressão controla somente os resultados dos subprocessos e da fonte; o auditor e o validador reais são executados, sem bypass da lógica corrigida.

### Nova auditoria NuGet real

Artefatos: `.local/8a-nuget-results/20261128-021033-968-991efc61`. A execução pertence ao usuário. O resumo registra início em **28/11/2026, 05:10:33 UTC** (02:10:33 em America/Sao_Paulo), SDK **10.0.404**, fonte oficial `https://api.nuget.org/v3/index.json`, `restoreSucceeded=true`, `reportsValidated=true`, `completed=true` e `failure=null`.

Foram conferidos os dois restores, os quatro relatórios JSON de inventário/vulnerabilidades, os oito metadados MSBuild, o índice de vulnerabilidades e os logs. Os **15 arquivos de códigos de saída** estão todos em **0** (oito metadados, dois restores, quatro consultas e resultado final). Não há NU1900–NU1905 nos artefatos desta execução. O índice oficial arquivado contém os recursos base/update da nuget.org; o recurso update registra `updated` em **27/11/2026, 23:35:11 UTC**. Trata-se de consulta real externa concluída, não do replay offline.

| Projeto | Framework | Ocorrências de pacotes diretos + transitivos |
|---|---|---:|
| FinanceFlow.Api | net10.0 | 33 |
| FinanceFlow.Application | net10.0 | 0 |
| FinanceFlow.Domain | net10.0 | 0 |
| FinanceFlow.Infrastructure | net10.0 | 30 |
| FinanceFlow.Application.Tests | net10.0 | 22 |
| FinanceFlow.Domain.Tests | net10.0 | 22 |
| FinanceFlow.IntegrationTests | net10.0 | 103 |
| FinanceFlow.QueryAnalysis | net10.0 | 49 |
| **Total** | **Oito projetos** | **259** |

As identidades completas correspondem aos sete projetos de `FinanceFlow.slnx` e ao projeto independente QueryAnalysis, sem ausências, duplicidades ou projetos inesperados. Os frameworks correspondem aos metadados avaliados. A contagem foi recalculada dos inventários: **259 ocorrências e 105 pares únicos pacote/versão**. A comparação por projeto/framework/tipo de dependência/id/versão com a consulta original não encontrou diferenças. Também foi conferida a equivalência dos inventários com os targets de pacotes dos `project.assets.json` disponíveis, sem executar restore.

Os relatórios filtrados de vulnerabilidades identificam todos os projetos e não contêm pacotes/advisories vulneráveis. Sua ausência legítima de frameworks, quando não há vulnerabilidades, é aceita pela validação; os frameworks completos são exigidos no inventário e confrontados com o grafo restaurado. Nenhum advisory foi identificado para o grafo analisado na consulta de **28/11/2026**. Isso não significa ausência absoluta de vulnerabilidades, nem substitui consultas futuras após mudanças nas dependências ou nos advisories.

### Revisão pontual e encerramento do achado

O auditor agora exige os arquivos, formato CLI 1 suportado, estrutura, fonte, projetos e frameworks esperados, inventário completo frente ao grafo restaurado e coerência dos advisories. As identidades são caminhos completos normalizados; a expectativa é derivada da solução e do projeto da ferramenta, sem fixar sete projetos, 259 ocorrências ou 105 pares como constantes. Falhas de subprocesso, de fonte, de integridade ou advisories conhecidos impedem `completed=true`. Os dois falsos sucessos originais foram rejeitados externamente com a correção: **P2 encerrado**.

O workflow executa a regressão offline **antes da auditoria real**, preservando restore, build Release, suíte SQL obrigatória e build da imagem. Continua com `contents: read`, sem publicação/deploy e sem mecanismos para ignorar falhas. A compatibilidade executada é **Windows PowerShell 5.1**; **PowerShell 7/Linux depende da futura CI**. Não há aprovação antecipada do GitHub Actions #16.

| Gravidade | Estado final deste parecer complementar |
|---|---|
| P0 | Nenhum achado comprovado |
| P1 | Nenhum achado comprovado |
| P2 | Três originais (cache, logs e contexto Docker) corrigidos e validados anteriormente; integridade do auditor NuGet agora encerrada pelas duas novas execuções externas; nenhum bloqueante remanescente |
| P3 / limitações não bloqueantes | Execução futura em PowerShell 7/Linux/CI; requisitos de hospedagem, monitoramento, backups, recuperação e rotação permanecem conforme a documentação operacional, sem habilitar uso público ou com dados financeiros reais |

### Preservação e Git

Os hashes do checkpoint da correção (`.local/8a-nuget-integrity-fix`) foram reconferidos antes das atualizações documentais: os **22 arquivos locais** coincidem com `after-local-hashes.json`; os **120 artefatos externos históricos** coincidem com o manifesto normalizado. Dos 250 arquivos anteriores à correção, continuam preservados os 245 não envolvidos nela, incluindo **99 arquivos de produção e 87 arquivos de testes**. As diferenças da correção se limitam ao auditor, à inclusão da regressão no workflow e aos três documentos autorizados, além dos novos auxiliares/fixtures já registrados acima.

Nesta atividade, os manifestos antes/depois em `.local/8a-complementary-audit` abrangem **259 arquivos do repositório** e **1.895 arquivos de evidências** (execuções anteriores, novas execuções e registros das auditorias/correção). Somente `README.md`, `docs/etapa-8/README.md` e este documento foram alterados; **256 arquivos do repositório e todos os 1.895 arquivos de evidências permaneceram idênticos por SHA-256**. Código, testes, dependências, Dockerfile, Compose, procedimentos funcionais/operacionais, validador, regressão, fixtures e workflow foram preservados. Nenhum artefato externo foi modificado.

Permanecem aplicáveis a suíte externa **900/900** (116 Domain, 189 Application, 595 Integration, todos os 887 anteriores preservados) em `.local/8a-docker-results/20261128-002919-177-53f26d` e a validação operacional em `.local/8a-operational-results/20261128-005826-715-6ba5644d`, com **39 códigos zero e limpeza comprovada**. Os artefatos da primeira tentativa operacional e da auditoria NuGet original também foram preservados. Nenhuma validação aprovada foi repetida nesta atividade.

Estado final: **main@7e736f5c289a4c9c68b7f565ca096fdc220b0263**, **22 arquivos locais (seis modificados e 16 novos)**, staging vazio, `git diff --check` e whitespace dos arquivos novos aprovados. Nenhuma alteração desconhecida, stage, commit, push, acesso ao ambiente persistente ou início da 8B/8C.

A **8A está aprovada tecnicamente para commit, ainda não publicada**. Não foi executada a nova CI; 8B e 8C permanecem pendentes e a Etapa 8 não está concluída.

**ENTREGA 8A APROVADA PARA COMMIT — VALIDAÇÕES FUNCIONAL, OPERACIONAL, DE DEPENDÊNCIAS E DE INTEGRIDADE CONCLUÍDAS.**

## Compatibilidade PowerShell 7/Linux — correção da CI #16

### Baseline publicada e falha efetiva

A 8A foi publicada em **main@b912335fc3928f1b52b05de0c5ecdaa97e95b645**, `feat: harden operational security and dependency auditing`. O working tree inicial desta correção estava limpo, com staging vazio. A entrega ainda não está oficialmente concluída: a [CI #16 / 46328204509, job 141551760402](https://github.com/JoaoVDM/FinanceFlow/actions/runs/46328204509/job/141551760402) terminou em **Failure**.

Os logs reais foram consultados pelo conector GitHub e preservados em `.local/8a-ps7-compatibility-fix/ci16-job.log`. Confirmam o checkout da baseline, Ubuntu 26.04.1, imagem do runner `20261122.9.1`, SDK 10.0.404, restore aprovado e regressão executada por `/usr/bin/pwsh`: **3/37**, saída 1. Somente `source-unavailable`, `invalid-index` e `empty-sdk` tiveram o diagnóstico esperado. Auditoria real, build, testes e imagem posteriores não foram executados. A execução não publicou artefatos de diagnóstico; o console antigo não exibia `summary.failure`, portanto não se atribui a esses logs uma mensagem interna que eles não contêm.

O [inventário oficial daquela imagem do runner](https://github.com/actions/runner-images/blob/ubuntu26/20261122.9/images/ubuntu/Ubuntu2604-Readme.md#powershell-tools) declara **PowerShell 7.6.10**. Esse inventário é a evidência de versão disponível; o script antigo não imprimia a versão efetiva do processo na CI.

### Causa e reprodução dirigida

`Assert-AuditIndex` enviava `@updated` diretamente a `Get-AuditString`. Windows PowerShell 5.1 mantém a data ISO como `System.String`, enquanto o parser do PowerShell 7 pode produzir `System.DateTime`. O campo era válido no JSON, mas o teste estrito de tipo o rejeitava antes de restore/consulta e da maioria das mutações dos relatórios. Os três controles aprovados na CI falham antes de validar esse timestamp, coerentemente com o resultado observado.

A [documentação oficial de ConvertFrom-Json](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/convertfrom-json?view=powershell-7.6) descreve a conversão de timestamps. O [código do PowerShell 7.6.10](https://github.com/PowerShell/PowerShell/blob/v7.6.10/src/Microsoft.PowerShell.Commands.Utility/commands/utility/WebCmdlet/JsonObject.cs) usa `DateParseHandling.DateTime` por padrão e transfere o valor tipado ao PSObject. O parâmetro `DateKind` existe desde 7.5; não foi tornado requisito do procedimento.

Reprodução local sem instalar ferramentas: foi usada a biblioteca Json.NET já fornecida pelo SDK, com o índice real versionado e as mesmas opções de desserialização. O validador da baseline aceitou a representação string e rejeitou `DateTime`/`DateTimeOffset` com **`Vulnerability index entry.@updated must be a nonempty string.`** O validador corrigido aceitou as três representações legítimas. Registros em `.local/8a-ps7-compatibility-fix/date-reproduction.json` e `parser-probe-results.json`. **É uma reprodução sintética da causa com Json.NET, não uma execução do PowerShell 7 ou Linux.**

### Correção mínima e controles preservados

- `scripts/DependencyAudit.Validation.ps1`: somente `Assert-AuditIndex` admite `DateTime`/`DateTimeOffset` em `@updated`, convertendo-os para formato round-trip com cultura invariante antes da validação existente. Strings continuam obrigatoriamente não vazias e interpretáveis como data. Números, objetos e valores ausentes não são convertidos permissivamente.
- `Get-AuditString`, `Read-AuditJson`, arrays, caminhos e validações de projetos/frameworks/grafo/pacotes/advisories permanecem inalterados. Nenhuma classificação de erro foi ampliada; falhas continuam impedindo `completed=true`.
- `scripts/Test-DependencyAuditRegression.ps1`: preserva os 37 cenários e acrescenta `offset-index-timestamp` (positivo), `invalid-index-timestamp` e `numeric-index-timestamp` (negativos). Agora imprime runtime e, nas regressões com falha, diagnóstico, marcadores e caminho do log. São **40 casos: cinco positivos e 35 negativos**, independentes dos 900 testes funcionais.
- `.github/workflows/build.yml` permanece idêntico: regressão antes da auditoria real, sem `continue-on-error`, mudanças de ordem ou enfraquecimento dos demais estágios. O diagnóstico passa a aparecer pelo próprio script, sem nova action ou dependência.

### Resultados efetivamente executados

| Ambiente/procedimento | Resultado e artefatos |
|---|---|
| Windows PowerShell 5.1.26100.9818, fixtures versionadas | **40/40, saída 0**, `.local/8a-nuget-regression-results/20261129-214630-166-188c8632` |
| Mesmo runtime, replay da auditoria real de 28/11 | **40/40, saída 0**, `.local/8a-nuget-regression-results/20261129-214742-426-379d1211`; referência `20261128-021033-968-991efc61`; sem rede ou nova consulta |
| Prova dirigida Json.NET | Validador antigo rejeita datas tipadas; corrigido aceita strings/datas tipadas legítimas; saída 0 do probe; não equivale a PS7/Linux |
| Parser PowerShell | Zero erros nos três scripts do procedimento; `parser-results.json` |
| Nova tentativa NuGet real no sandbox | **Saída 1** por `Impossível conectar-se ao servidor remoto`; oito avaliações MSBuild com saída 0, falha no acesso ao índice antes dos restores/consultas; `completed=false`, `reportsValidated=false`. Artefatos `.local/8a-nuget-results/20261129-214559-896-1968b125` |
| PowerShell 7/Linux | **Não executado**: pwsh ausente no Windows; Docker retorna acesso negado ao pipe e WSL retorna `E_ACCESSDENIED`. Nenhuma instalação, elevação ou mudança de proteção foi realizada |

As primeiras rodadas de desenvolvimento, `20261129-214516-245-030d28bd` e `20261129-214548-994-a45a28a0`, preservaram **37/40**: os 37 casos existentes passaram, mas a serialização dos três novos controles retinha o wrapper de array do PS5.1. A instrumentação foi corrigida para enumerar os elementos antes de serializar o índice; as duas rodadas finais acima já usam o arquivo final e aprovam todos os 40. Os artefatos intermediários foram preservados.

A falha de conectividade desta tentativa não invalida nem substitui a auditoria externa concluída em 28/11, com 259 ocorrências/105 pares e sem advisories identificados naquela consulta. Também não representa conclusão sobre vulnerabilidades atuais. NuGetAudit e os controles NU1900–NU1905 permanecem habilitados.

### Validação externa Linux obrigatória antes do próximo commit

Executar no PowerShell do host, com Docker Linux acessível. O [Dockerfile oficial do SDK 10.0.404/noble](https://github.com/dotnet/dotnet-docker/blob/main/src/sdk/10.0/noble/amd64/Dockerfile) inclui PowerShell 7.6.10, compatível com a versão declarada pelo inventário do runner da CI #16. A versão efetivamente executada será impressa e gravada no resumo; Ubuntu do container e do runner não são a mesma versão.

```powershell
$run = (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
$results = 'C:\FinanceFlow\.local\8a-nuget-linux-results\' + $run
$null = New-Item -ItemType Directory -Path $results
docker run --rm --name ('ff-audit-ps7-' + $run) --network none `
    --mount 'type=bind,source=C:\FinanceFlow,target=/work,readonly' `
    --mount "type=bind,source=$results,target=/audit-results" `
    --workdir /work --entrypoint pwsh mcr.microsoft.com/dotnet/sdk:10.0.404-noble `
    -NoLogo -NoProfile -File /work/scripts/Test-DependencyAuditRegression.ps1 -ResultsDirectory /audit-results
if ($LASTEXITCODE -ne 0) { throw "Linux regression failed; inspect $results" }
```

O resultado exigido é **40/40, saída 0**, com cinco controles positivos aceitos e 35 negativos rejeitados pelos diagnósticos esperados. O container tem nome exclusivo, `--rm`, rede desabilitada e repositório somente leitura; apenas o diretório novo de resultados é gravável. Não cria banco, volume nomeado ou container persistente, não monta o socket Docker e não executa Compose. O download inicial da imagem pode exigir conectividade do daemon, mas a regressão é offline.

Para repetir a regressão Windows e a consulta real, sem repetir a suíte funcional ou o Docker operacional:

```powershell
& C:\FinanceFlow\scripts\Test-DependencyAuditRegression.ps1
& C:\FinanceFlow\scripts\Test-DependencyAudit.ps1
```

Depois da validação Linux e de publicação autorizada da correção, ainda será necessária uma **CI completa aprovada**, incluindo auditoria real, Release build, 900 testes obrigatórios e build da imagem. Não houve reexecução ou publicação do workflow nesta atividade.

### Preservação e parecer

Somente os dois scripts indicados e os três documentos de estado/validação foram alterados. Os manifestos antes/depois em `.local/8a-ps7-compatibility-fix` conferem **254 dos 259 arquivos iniciais preservados** e **1.821 artefatos externos anteriores idênticos por SHA-256**. Isso inclui produção, os arquivos dos 900 testes, dependências, Dockerfile, Compose, migrations, permissões, infraestrutura Snapshot, workflow e procedimentos funcionais/operacionais Docker. Não foram repetidos os 900 testes ou a validação operacional; suas evidências permanecem aplicáveis.

Branch **main**, HEAD **b912335fc3928f1b52b05de0c5ecdaa97e95b645**, cinco arquivos modificados, nenhum novo arquivo versionável e staging vazio. `git diff --check` e parser PowerShell aprovados. Sem stage/commit/push, bancos/containers persistentes, remoção de volumes ou início da 8B/8C.

**CORREÇÃO IMPLEMENTADA — REGRESSÕES WINDOWS APROVADAS; VALIDAÇÃO POWERSHELL 7/LINUX EXTERNA PENDENTE ANTES DO PRÓXIMO COMMIT.** A 8A permanece oficialmente aberta até a CI integralmente aprovada.

## Encerramento da correção de compatibilidade — evidências externas

Esta é somente a conferência das novas evidências e a consolidação documental da correção da CI #16. O histórico acima, inclusive a falha 3/37 e a reprodução da conversão de `@updated` em `DateTime`, foi preservado. Nenhum script, fixture, workflow, dependência, código ou teste funcional foi alterado; não foram repetidas regressões, consulta NuGet, suíte funcional ou validação operacional.

### Windows e execução Linux identificada pelo conteúdo

Os resumos das execuções Windows **`20261129-214630-166-188c8632`** e **`20261129-214742-426-379d1211`**, sob `.local/8a-nuget-regression-results/`, continuam registrando **40/40 em Windows PowerShell 5.1.26100.9818**, respectivamente com fixtures e replay dos relatórios históricos.

A execução Linux foi localizada lendo `regression-summary.json` dos diretórios de `.local/8a-nuget-linux-results/`, sem presumir o GUID. A correspondência é **`.local/8a-nuget-linux-results/0ebbdf1185b449588b225f41458f62db`**: runtime **7.6.10**, referência `/work/scripts/fixtures/dependency-audit-v1`, **40 casos, 40 aprovados e zero falhas**. Nomes e multiplicidades dos casos coincidem com os Windows; não houve redução dos 37 controles publicados ou omissão dos três novos controles de timestamp.

| Grupo | Evidência individual conferida |
|---|---|
| Cinco positivos | `real-complete`, `legitimate-empty-project`, `relative-paths`, `single-entry-index`, `offset-index-timestamp`: `audit.exitcode=0`, `completed=true`, `reportsValidated=true`, sem falha |
| 35 negativos | Todos com `audit.exitcode=1`, `completed=false` e falha não vazia; diagnóstico do resumo individual coincide com o agregado e com o respectivo cenário Windows após normalização dos caminhos |
| Completude | Relatórios vazios/parciais, projeto/framework/pacote ausente, duplicado ou inesperado e ferramenta incompleta corretamente rejeitados |
| Falhas e advisories | Fonte indisponível, falha de restore/consulta, aviso da consulta e vulnerabilidade conhecida impedem aprovação; esta última mantém o advisory sintético no resumo |
| Timestamp inválido | `invalid-index-timestamp`: `Invalid vulnerability index update timestamp.` |
| Tipo numérico | `numeric-index-timestamp`: `Vulnerability index entry.@updated must be a nonempty string.` |

Foram conferidos os 40 logs e os resumos/códigos de cada cenário, além do total agregado. Os controles de integridade continuam fail-closed. A representação válida com offset é aceita sem permitir números ou strings de data inválidas. A correção continua limitada à representação de data em `@updated`; os demais campos permanecem estritos.

O usuário informou execução em **Unix/Linux**, imagem **`mcr.microsoft.com/dotnet/sdk:10.0.404-noble`**, digest **`sha256:8c6edfb26c85153f236d26efebd9ad349aec403583f343f201ee67838b23658d`**, rede desabilitada, repositório somente leitura, container descartável e código final **0**. Os arquivos confirmam runtime, caminhos Linux e resultados individuais. A imagem/digest, as opções de execução e o código final do Docker são informações da execução fornecidas pelo usuário; não há `docker inspect` ou arquivo de código final do container nesse diretório para uma segunda comprovação independente. Isso não altera os códigos e resultados individualmente registrados pela regressão.

### Nova auditoria NuGet real corrigida

Diretório conferido: **`.local/8a-nuget-results/20261129-230655-526-0c48487a`**. O SDK registrado é **10.0.404**. O resumo registra **30/11/2026, 02:06:55 UTC** (**29/11, 23:06:55 em America/Sao_Paulo**), fonte oficial `https://api.nuget.org/v3/index.json`, `restoreSucceeded=true`, `reportsValidated=true`, `completed=true`, `failure=null` e lista de vulnerabilidades vazia.

Os dois restores, quatro relatórios JSON, oito metadados MSBuild, índice e logs foram conferidos. Os **15 códigos de saída** — oito metadados, dois restores, quatro consultas e resultado final — são **zero**. Não há NU1900–NU1905 nem conteúdo nos arquivos stderr. O índice oficial arquivado contém o recurso update com `@updated=2026-11-29T23:35:23.9062773Z`, posterior ao das consultas anteriores. Os logs demonstram restores reais; essa execução não é replay offline.

| Projeto | Framework | Diretas | Transitivas | Ocorrências |
|---|---|---:|---:|---:|
| FinanceFlow.Api | net10.0 | 2 | 31 | 33 |
| FinanceFlow.Application | net10.0 | 0 | 0 | 0 |
| FinanceFlow.Domain | net10.0 | 0 | 0 | 0 |
| FinanceFlow.Infrastructure | net10.0 | 4 | 26 | 30 |
| FinanceFlow.Application.Tests | net10.0 | 3 | 19 | 22 |
| FinanceFlow.Domain.Tests | net10.0 | 3 | 19 | 22 |
| FinanceFlow.IntegrationTests | net10.0 | 5 | 98 | 103 |
| FinanceFlow.QueryAnalysis | net10.0 | 0 | 49 | 49 |
| **Total** | **Oito projetos** | **17** | **242** | **259** |

As contagens foram recalculadas dos inventários: **259 ocorrências e 105 pares únicos pacote/versão**. Os caminhos completos correspondem exatamente aos sete projetos da solução e QueryAnalysis, sem ausências ou duplicidades. Frameworks correspondem aos metadados; pacotes por id/versão coincidem com os grafos restaurados disponíveis. Os relatórios de vulnerabilidades identificam os mesmos projetos e não contêm advisories. A comparação com o inventário externo anterior não encontrou alteração de dependências, mas os números acima são derivados desta execução, não presumidos.

**Nenhum advisory conhecido foi identificado nessa consulta para o grafo analisado.** Não se declara ausência absoluta de vulnerabilidades ou validade permanente do resultado. A tentativa de conectividade malsucedida no sandbox permanece no histórico; ela não impede reconhecer esta nova consulta externa concluída.

### Preservação, Git e parecer

Antes das atualizações documentais, os **259 arquivos do repositório** coincidiram integralmente com `after-repository.json` do checkpoint `.local/8a-ps7-compatibility-fix`. Os **1.821 artefatos históricos** daquele checkpoint também permanecem idênticos por SHA-256. Novos manifestos em `.local/8a-compatibility-closure` abrangem **7.217 arquivos de evidências**, incluindo as duas regressões Windows finais, Linux e nova auditoria real; todos foram preservados durante esta conferência.

Somente `README.md`, `docs/etapa-8/README.md` e este documento foram atualizados nesta atividade; os **256 demais arquivos** permanecem idênticos, incluindo os dois scripts corrigidos, produção, os arquivos dos 900 testes funcionais, dependências, Dockerfile, Compose, migrations, permissões SQL, infraestrutura Snapshot, fixtures, workflow e procedimentos Docker.

Continuam válidos os **900/900** funcionais em `.local/8a-docker-results/20261128-002919-177-53f26d` e a validação operacional com **39 códigos zero** em `.local/8a-operational-results/20261128-005826-715-6ba5644d`, incluindo as evidências anteriores de limpeza. Nenhuma dessas validações foi repetida ou teve os componentes técnicos alterados. Nenhum ambiente persistente foi acessado.

Estado final: **main@b912335fc3928f1b52b05de0c5ecdaa97e95b645**, inventário mantido de **cinco arquivos modificados e nenhum novo arquivo versionável**, staging vazio e `git diff --check` aprovado. Sem stage, commit ou push; 8B/8C não iniciadas.

A pendência de validação externa Linux da correção está **encerrada**. A correção local está aprovada tecnicamente para commit; sua publicação não foi realizada nesta atividade. A **Entrega 8A permanece oficialmente aberta até a aprovação integral da próxima CI**, incluindo auditoria real, build, testes obrigatórios e imagem. A falha histórica da #16 não foi convertida em sucesso e nenhuma CI futura foi antecipadamente aprovada.

**CORREÇÃO DE COMPATIBILIDADE APROVADA PARA COMMIT — VALIDAÇÕES WINDOWS, LINUX E NUGET CONCLUÍDAS.**

## Publicação e encerramento oficial da 8A — confirmação posterior

A correção foi publicada em **7f448b33aef7a1dd4dc0c5fb794537b5f370ffd2**, `fix: ensure dependency audit compatibility with PowerShell 7`. A [CI #17 / 46341351823](https://github.com/JoaoVDM/FinanceFlow/actions/runs/46341351823), job **141593515483**, concluiu com **Success**. A consulta ao GitHub confirmou todas as etapas aprovadas; os logs vinculam o checkout àquele commit e registram regressão **40/40**, auditoria NuGet com saída **0**, build Release, **900 testes aprovados** e build da imagem. Trechos conferidos em `.local/8b-preparation/ci17-excerpt.log` durante a preparação da 8B. Nenhuma validação foi repetida para fazer essa conferência.

**Entrega 8A oficialmente concluída**, preservando as evidências externas e os históricos de falha/correção acima. Essa aprovação não equivale a reprodução da 8B, que tem critérios próprios de clone limpo e ambiente novo, nem inicia a 8C ou autoriza hospedagem/dados financeiros reais.
