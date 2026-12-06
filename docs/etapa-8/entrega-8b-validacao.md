# Entrega 8B — Reprodução a partir de clone limpo

## Baseline e estado inicial

Repositório de desenvolvimento **C:\FinanceFlow**, branch **main**, HEAD **7f448b33aef7a1dd4dc0c5fb794537b5f370ffd2**, `fix: ensure dependency audit compatibility with PowerShell 7`. Working tree inicialmente limpo e staging vazio. Etapas 1 a 7 e entrega 8A concluídas. A [CI #17 / 46341351823](https://github.com/JoaoVDM/FinanceFlow/actions/runs/46341351823) foi consultada: job 141593515483 e todas as etapas com sucesso. Os logs confirmam aquele commit, 40/40 regressões, auditoria exit 0, 900 testes e imagem. É evidência externa da baseline, não execução da 8B no sandbox.

As evidências anteriores permanecem em seus diretórios originais: suíte `20261128-002919-177-53f26d`, operação `20261128-005826-715-6ba5644d`, Linux `0ebbdf1185b449588b225f41458f62db` e NuGet `20261129-230655-526-0c48487a`. Não foram sobrescritas ou reutilizadas como resultados da nova reprodução. Os 900 casos publicados permanecem 116 Domain, 189 Application e 595 Integration; a 8B não acrescenta testes funcionais C#.

## Procedimento implementado e origem dos arquivos

Novo [scripts/Test-CleanClone.ps1](../../scripts/Test-CleanClone.ps1), compatível com Windows PowerShell 5.1. O **orquestrador está em desenvolvimento no working tree original e não faz parte do commit clonado**. Não é copiado para o clone; executa os comandos de instalação, os scripts e a aplicação obtidos do GitHub. Nenhum arquivo privado, cache de projeto ou build da instalação original é copiado.

O script faz `git clone --no-checkout https://github.com/JoaoVDM/FinanceFlow.git` em diretório exclusivo, depois checkout detached do commit esperado e conferência do HEAD/origin. O clone contém a revisão exata, independentemente de main avançar no remoto. O diretório pai padrão é o temporário do Windows; cada execução cria `financeflow-8b-<data-GUID>/source` fora do working tree original. Pode-se especificar outro `-CloneParent` externo, com permissão de escrita. Nunca é reutilizado um diretório de execução existente.

Antes de configurar: `git status --porcelain` vazio; ausência de `.env`, `.local`, bin/obj, PFX/P12/KEY/PEM; manifesto SHA-256 de todos os arquivos rastreados. Após configuração e no fim, o Git continua limpo; ao fim os hashes rastreados são comparados. Bin/obj e pacotes criados nessa execução são novos e ignorados, não herdados. **Caches globais do SDK/Git/NuGet e camadas de imagens base podem ser usados**; não há alegação de ausência deles e nenhum cache compartilhado é apagado.

## Requisitos reais

- Windows com PowerShell 5.1 e APIs criptográficas usadas pelo inicializador publicado; Git, `curl.exe`, .NET SDK da faixa **10.0.4xx** e Docker Desktop em Linux containers.
- Docker Compose com `config --format json`, build labels e perfis tools, disponível na instalação Docker Desktop. O contexto deve usar **pipe local**, sem daemon remoto.
- Rede do host/daemon para GitHub, nuget.org e registries oficiais; espaço em disco e memória para build, suíte SQL/Testcontainers e SQL Server 2022 Developer.
- Permissão de escrita no diretório temporário/CloneParent e em `.local/8b-clean-clone-results`. O Docker Desktop precisa montar o clone; a suíte publicada usa o socket interno Docker Desktop e host.docker.internal.
- Nenhuma instalação de ferramenta, mudança de confiança de certificados ou política de segurança é feita pelo orquestrador.

A validação registra as versões efetivamente executadas; a faixa de SDK é escolhida por global.json do clone. Os resultados de dependências e advisories serão os da nova consulta, sem exigir permanentemente 259 ocorrências/105 pares da baseline anterior.

Na preparação foram identificados **SDK 10.0.404**, **Git 2.56.1.windows.1** e **Compose 5.7.0**; o Engine não estava acessível. Os builds do host usam `--disable-build-servers` e o processo temporário desabilita reutilização de nós MSBuild para reduzir locks no diretório descartável, restaurando a variável ao final. Não há encerramento global de servidores de build que possa interferir no trabalho original.

## Isolamento e configuração

Variáveis de processo de configuração da aplicação/Compose/NuGet que possam apontar ao ambiente original são temporariamente removidas e restauradas em finally. O clone usa `Initialize-LocalEnvironment.ps1` publicado: cinco segredos aleatórios distintos, certificado localhost com chave efêmera CNG e `.env` exclusivo. O PFX é conferido por validade/nome/chave, sem instalar confiança. Git deve ignorar individualmente `.env` e certificados; as exclusões Docker publicadas são conferidas.

`Use-LocalEnvironment.ps1` foi inspecionado, mas não é utilizado: destina-se à API no host e fixa SQL em 14333. Nesta reprodução a configuração é consumida pelo Compose do clone; o orquestrador não carrega o ambiente original nem usa aquela porta.

O Compose publicado é renderizado **com perfil tools**, para incluir provision/migrations. Sua configuração JSON canônica é modificada em memória: projeto, três referências de imagem, labels, rede, volume e arrays completos de portas são substituídos. O resultado é um único arquivo privado `.local/8b-private/compose.json` no clone, com `--project-name`, `--project-directory`, `--env-file` e `-f` explícitos. **Não se faz merge de listas de portas com o Compose original.** A configuração efetiva é renderizada novamente e validada antes de qualquer criação de recurso.

Referência: [docker compose config](https://docs.docker.com/reference/cli/docker/compose/config/) resolve e normaliza o modelo aplicado. O conteúdo interpolado nunca vai ao console ou aos artefatos públicos: contém senhas. Os logs dessas duas etapas registram somente que a saída privada foi retida. A configuração privada é removida junto com o clone ao final.

| Recurso | Identificação efetiva da reprodução |
|---|---|
| Projeto Compose | financeflow-8b-EXECUCAO |
| Imagem da aplicação/ferramentas | financeflow-api:8b-EXECUCAO |
| Rede | financeflow-8b-EXECUCAO-network |
| Volume | financeflow-8b-EXECUCAO-data |
| Portas | Duas portas livres obtidas no host, diferentes entre si e de 5443/14333; somente 127.0.0.1 |
| Certificado | Somente `.local/certs` do clone, montado read-only |
| Propriedade | com.financeflow.clean-clone-run + com.docker.compose.project |

Uma listagem Docker bem-sucedida deve comprovar que os nomes ainda não existem. Falha de conexão/consulta não é interpretada como ausência. Há uma pequena janela entre selecionar a porta e o Docker ocupá-la; se outro processo a ocupar, o início falha, sem usar outro endpoint silenciosamente. Depois do startup, `docker port` precisa coincidir exatamente com os dois binds esperados antes dos testes HTTPS. A identidade dos containers é verificada por labels, e UID não root é conferido na imagem e no processo.

## Sequência obrigatória e evidências esperadas

1. Clone real, HEAD/origin e limpeza inicial; configuração exclusiva e certificado.
2. Restore da solução com NuGet.Config, build Release e script `Test-DockerSuite.ps1` do clone. O script executa os três módulos no SDK Linux e SQL Server real; o orquestrador exige os XMLs **116/189/595, total 900**, zero falhas/skips/erros e códigos por etapa zero.
3. Restore/build Release de QueryAnalysis, regressão `Test-DependencyAuditRegression.ps1` do clone (**40/40**) e auditoria real `Test-DependencyAudit.ps1`. Summary deve comprovar restauração, relatórios completos e ausência de advisories identificados. Falha de fonte ou advisory impede conclusão.
4. Build da tag exclusiva a partir do clone, verificações de propriedade/user, início somente do SQL próprio e espera por health real.
5. SQL administrativo somente no container próprio comprova ausência inicial de FinanceFlow. Executar `provision`, `migrations`, `provision` explicitamente. Histórico deve corresponder aos IDs encontrados nos arquivos publicados; Snapshot habilitado, RCSI desabilitado, logins separados e API sem DDL/DELETE de transferências/UPDATE do valor financeiro.
6. API Development com a identidade SQL restrita; health e binds reais. Os scripts `Test-LocalApi.ps1` e `Test-LocalAccounts.ps1` são executados **do clone**, em processos separados, com **BaseUrl explícita e exclusiva**. Curl valida o CRT do clone, sem -k ou callbacks globais.
7. O script de identidade usa cinco tentativas de login. Entre ele e o script de contas, aguarda-se **61 segundos** para respeitar a janela publicada de rate limiting. Nenhuma política é desligada ou alterada.
8. Demonstração financeira real pela API, conferência inicial, reinício só da API e nova conferência. Depois, `compose down` **sem -v**, mantendo o volume próprio; recriar SQL/API, aguardar saúde e conferir novamente. Migrations/provisionamento não são repetidos nessa recriação, e os dados devem continuar reconciliados.
9. Comparação dos hashes/status do clone, preservação de evidências públicas, remoção dos próprios recursos/arquivos privados e marcador final somente se todas as fases e a limpeza passarem.

Os logs e códigos ficam em `.local/8b-clean-clone-results/EXECUCAO` do repositório de desenvolvimento. O conteúdo público gerado pelos scripts publicados é arquivado em `clone-evidence/`, preservando seus nomes `8a-*` internos; isso evita modificar os procedimentos publicados. `.env`, configurações privadas, PFX/CRT e bin/obj não são arquivados. Tokens/senhas passam ao curl por stdin e permanecem somente em memória; respostas brutas de login não são persistidas. Não há `inspect` completo dos containers nem coleta do log de startup SQL.

## Demonstração financeira

Datas: dia financeiro de execução em America/Sao_Paulo, mesmo dia para abertura e movimentos. Assim from=to é válido e não depende de um dia futuro fixo. Usuário exclusivo em example.invalid; os scripts prévios de identidade/contas usam outras identidades. Nomes ASCII fictícios `Nubank`, `Itau`, `Salario`, `Academia`, `Alimentacao` mantêm a demonstração independente de encoding do terminal.

| Operação/indicador | Valor esperado independente da API |
|---|---:|
| Saldo inicial conta A / B | 5000 / 2000 |
| Receita Salario na A | 4500 |
| Despesas Academia / Alimentacao na A | 150 / 350 |
| Transferência A → B | 1000 |
| Resumo: income / expense / result | 4500 / 500 / 4000 |
| Saldo A / B | 8000 / 3000 |
| Soma dos saldos individuais | 11000 |
| Contas / categorias / transações / transferências do proprietário | 2 / 3 / 3 / 1 |
| Movimentos do extrato A / B | 4 / 1 |

As criações que exigem idempotência usam chaves novas. São conferidas as oito consultas financeiras: listas, saldos, extratos e relatórios. O extrato com pageSize=1 mantém os totais completos; a página completa referencia a transferência original com contraparte e sinal -1000/+1000, sem categoria fictícia. O resumo filtrado de B tem receita/despesa zero; grupos por identidade reconciliam 4500/150/350. Saldo inicial/transferência não entram no resultado de 4000, que é diferente do patrimônio de 11000. Não foi criado endpoint de patrimônio.

Essas mesmas asserções são repetidas após reiniciar a API e após recriar SQL/API com o volume retido. Isso é teste de persistência local do volume, **não backup, restauração ou recuperação de desastre**. Os arquivos `finance-initial.json`, `finance-after-api-restart.json` e `finance-after-services-recreation.json` só são escritos depois de todas as asserções da respectiva fase e contêm apenas os totais fictícios verificados.

## Limpeza e falhas

Finally preserva os relatórios públicos e remove somente containers/rede/volume/imagem cuja propriedade da execução foi comprovada. Verifica ausência posterior por consultas Docker que precisam terminar em zero. Nunca usa prune, down -v, a imagem financeflow-api:local ou nomes do Compose persistente. Imagem base/cache compartilhado não é removido. Fixtures Testcontainers mantêm seu próprio ciclo de vida, conforme o script de suíte publicado.

Antes de remover recursivamente o diretório externo, exige caminho absoluto igual ao esperado, nome financeflow-8b-EXECUCAO, marcador `.financeflow-8b-owner` exato e ausência de reparse points. Só então usa Remove-Item -LiteralPath. O clone, seus segredos e certificados temporários são removidos; o diretório pai não é removido. Se a propriedade ou limpeza não puder ser comprovada, o recurso é preservado, o procedimento falha e exige inspeção manual dos identificadores próprios registrados. Não se declara limpeza por inferência.

`summary.json` inicia semanticamente incompleto e só termina `completed=true` quando todas as flags obrigatórias forem verdadeiras, com `procedure.exitcode=0`. Etapa ausente, erro HTTP/TLS, contagens incompletas, advisory, divergência financeira, hash alterado ou falha de limpeza impedem sucesso. Não há opções para ignorar etapas obrigatórias.

## Resultados efetivamente obtidos no sandbox — 03/12/2026

| Verificação | Resultado real |
|---|---|
| Baseline/Git inicial | main@7f448b33, limpo, staging vazio |
| CI #17 | Todos os passos Success consultados no GitHub; trecho de logs em `.local/8b-preparation/ci17-excerpt.log` |
| Windows PowerShell | **5.1.26100.10068** |
| Parser do orquestrador | Zero erros |
| `-SelfTest` | **18/18**, exit 0; guards de diretório/labels, portas/imagens/volume, cleanup sintético, montagem do curl, credenciais por stdin e rejeição de HTTP inesperado |
| Compose sem daemon | Renderização e round-trip com **valores exclusivamente sintéticos** aprovados, quatro serviços/perfil tools, portas exclusivas e health command preservado; nenhum recurso criado |
| Clone GitHub real | **Exit 128**, falha de conexão a github.com:443; não houve clone concluído |
| Diretório externo da tentativa | Criado exclusivamente para a execução e removido com verificação de propriedade; confirmado ausente |
| Docker Engine | `docker version` exit **1**: pipe docker_engine indisponível; aviso adicional de acesso à configuração do cliente negado |
| Restore/build/testes/auditoria no clone | **Não alcançados**; sem nova contagem de dependências ou advisories da 8B |
| Imagem/banco/HTTPS/finanças/reinicialização | **Não executados**; resultados acima são critérios esperados, não medições aprovadas |

A tentativa real está em **`.local/8b-clean-clone-results/20261203-222232-746-c96a043e3054`**: `git-clone.exitcode=128`, `procedure.exitcode=1`, `completed=false`, flags de execução falsas e `cleanupVerified=true`. A conexão foi tentada pelo Git nativo, não substituída por cópia local ou leitura pelo conector. Apenas a etapa de clonagem foi alcançada; melhorias posteriores nos guards não alteram a causa desse bloqueio. Nenhum container ou volume chegou a ser criado.

Registros estáticos em `.local/8b-preparation/`: `self-test.log`, `self-test.exitcode`, `static-summary.json`, `compose-roundtrip-summary.json`, logs de acesso Docker e manifestos SHA-256. A validação cliente-only identificou a necessidade de `--profile tools` para que config inclua os dois serviços administrativos; o orquestrador foi ajustado, sem mudar o Compose publicado. As verificações também protegem contra concatenação de linhas de configuração curl no PS5.1 e contra tratar qualquer `inspect exit 1` como prova de inexistência.

## Reprodução externa necessária

Executar em Windows PowerShell com Docker Desktop Linux acessível, sem iniciar o Compose original:

```powershell
& C:\FinanceFlow\scripts\Test-CleanClone.ps1 -SelfTest
& C:\FinanceFlow\scripts\Test-CleanClone.ps1 -ExpectedCommit 7f448b33aef7a1dd4dc0c5fb794537b5f370ffd2
```

Opcionalmente escolher um diretório externo mais curto, com permissão de escrita:

```powershell
& C:\FinanceFlow\scripts\Test-CleanClone.ps1 -ExpectedCommit 7f448b33aef7a1dd4dc0c5fb794537b5f370ffd2 -CloneParent C:\FinanceFlow-Reproductions
```

Conferir `procedure.exitcode=0`, `summary.completed=true`, todas as flags e limpeza verdadeiras, 900/900 nos três XMLs, 40/40 na regressão, auditoria completa sem advisories identificados na consulta, três resultados financeiros reconciliados e códigos de saída por etapa. A ausência de um desses artefatos não deve ser interpretada como aprovação. Não repetir procedimentos manualmente contra portas padrão para contornar falha.

## Escopo e parecer

Criados somente o orquestrador e este documento; atualizados README principal, README da Etapa 8 e o registro final da 8A sobre publicação/CI #17. Nenhuma alteração em produção, 900 testes, dependências, migrations, índices, permissões, Dockerfile, Compose ou scripts de instalação/validação publicados. Evidências anteriores preservadas por SHA-256. Staging continua vazio; não houve stage, commit, push, tag ou release. 8C não foi iniciada.

Manifestos em `.local/8b-preparation` confirmam **256 dos 259 arquivos iniciais preservados**, com diferenças somente nos três documentos autorizados, e **1.915 artefatos anteriores inalterados**. Inventário final: **três arquivos modificados e dois novos**, staging vazio, `git diff --check` aprovado e whitespace dos novos arquivos sem problemas. O parser também aprovou os comandos PowerShell documentados.

**A reprodução a partir de clone limpo ainda não está aprovada**: requer a execução externa completa e conferência dos resultados novos. O ambiente persistente original não foi acessado ou iniciado. Não há declaração de prontidão pública ou para dados financeiros reais.

**ENTREGA 8B IMPLEMENTADA — PRONTA PARA VALIDAÇÃO EXTERNA A PARTIR DE CLONE LIMPO.**

## Primeira execução externa e correção pontual do parser de ambiente

Artefatos preservados: **`.local/8b-clean-clone-results/20261203-230441-275-0412c34966ac`**. O usuário executou o SelfTest original (**18/18**) e depois o procedimento completo. Diferentemente da tentativa bloqueada do sandbox acima, esta execução externa concluiu o clone GitHub real, checkout da baseline **7f448b33aef7a1dd4dc0c5fb794537b5f370ffd2**, conferência de HEAD/origin, working tree limpo e manifesto dos arquivos publicados.

Os **sete códigos de subprocesso** são **0**, incluindo `initialize-local-environment.exitcode`. O respectivo log registra somente a mensagem de que segredos e certificado localhost foram gerados, sem alteração de confiança. **O processo filho não falhou**: a exceção ocorreu no orquestrador após seu retorno. `procedure.exitcode=1`, `completed=false`, somente a flag `clone` aprovada entre as fases de execução e `cleanupVerified=true`. A última etapa nativa manteve seu nome no diagnóstico genérico, embora a operação que falhou já fosse a leitura posterior do arquivo gerado.

### Causa raiz comprovada

Arquivo **`scripts/Test-CleanClone.ps1`, linha 394 da versão executada**, dentro do loop que lê o `.env` recém-gerado:

```powershell
$parts = $line.Split(@('='),2)
```

Em **Windows PowerShell 5.1.26100.10068**, a linha é `System.String`, o separador passado é `System.Object[]` e o argumento `2` é `System.Int32`. A resolução de sobrecargas de `String.Split` tenta converter esse segundo argumento para **`System.StringSplitOptions`**, em vez de tratá-lo como quantidade máxima de campos. O enum do .NET Framework não admite o valor 2; isso produz **`System.Management.Automation.MethodException`**, com identificador **`MethodArgumentConversionInvalidCastArgument`**.

A falha foi reproduzida primeiro com `SYNTHETIC_KEY=AA==`, sem qualquer segredo real. O diagnóstico sanitizado está em `.local/8b-initialization-fix/split-reproduction.json`; código e localização originais em `original-loop.json`. Não foi necessário ampliar mensagens de erro, registrar argumentos privados ou expor conteúdo de `.env` para identificar a causa. `Invoke-8BNative` recebeu e registrou corretamente o exit code 0 do filho; sua implementação de argumentos/streams/códigos permanece inalterada.

### Correção mínima e regressão compartilhada

O leitor foi extraído para **`Read-8BEnvironmentFile`**, usado tanto pelo fluxo real quanto pelo SelfTest. A divisão utiliza o operador PowerShell, sem binding a sobrecargas .NET:

```powershell
$parts = $line -split '=', 2
```

O limite de dois campos preserva integralmente padding Base64 e outros caracteres `=` que pertencem ao valor. Permanecem o dicionário com rejeição de chaves duplicadas e, no fluxo principal, as verificações existentes de cinco valores distintos/comprimento mínimo. O estágio diagnóstico passa a ser `read-generated-environment` antes da leitura, mantendo a política de não registrar detalhes privados de exceções.

O SelfTest preserva os **18 controles anteriores** e acrescenta dois: leitura dos cinco campos com padding/`=` interno sem truncamento e rejeição de chave duplicada. Os novos controles chamam o mesmo leitor utilizado no procedimento; não mantêm uma cópia independente da expressão corrigida. **Total atual: 20/20**, sem alteração dos 900 testes funcionais.

Somente o orquestrador e este documento foram alterados nesta intervenção. `Initialize-LocalEnvironment.ps1`, demais scripts publicados, produção, testes funcionais, dependências, Dockerfile/Compose/CI, migrations e permissões permanecem idênticos. Não há patch dentro do clone para alterar a baseline reproduzida.

### Reprodução isolada efetivamente executada

Em **`.local/8b-initialization-fix/probe-2c953ebfbc1c450b9dd1aaf7e0358951`**, o ensaio criou um diretório próprio com marcador de propriedade e copiou somente o inicializador público, conferindo igualdade SHA-256. Essa cópia é exclusivamente um diagnóstico da operação, **não uma reprodução da 8B nem um substituto para clone GitHub**.

O ensaio chamou a implementação real de `Invoke-8BNative` com o PowerShell filho e o inicializador sem alterações. O filho retornou **0**, gerando cinco valores aleatórios e certificado próprios. Em seguida, o loop original reproduziu o mesmo identificador de erro, enquanto o leitor corrigido:

- leu os cinco valores distintos;
- preservou cada valor completo, comparado independentemente com o conteúdo após o primeiro `=`;
- permitiu abrir o PFX usando a senha recém-lida, verificando chave privada e nome localhost;
- não expôs nenhum dos valores gerados no stdout/log do filho.

`probe-summary.json` e `probe.exitcode` registram **saída 0**, leitor corrigido aprovado, certificado carregado e **cleanupVerified=true**. O diretório de trabalho, `.env`, PFX, CRT e a cópia do script foram removidos após conferir caminho absoluto, marcador e ausência de reparse points. O diagnóstico persiste somente tipos, flags e códigos; nunca os segredos, JWTs, connection strings ou certificado privado.

O parser PowerShell foi validado sem erros e o SelfTest **20/20** foi executado no mesmo runtime. Não foram executados novamente a 8B completa, os 900 testes, a auditoria NuGet, o Docker ou qualquer consulta financeira.

### Limpeza anterior, preservação e próxima execução

Na primeira execução externa, nenhuma etapa Docker foi alcançada: não existem fases de daemon/Compose/banco nos registros, e o código ainda não havia habilitado criação de recursos. O resumo registra limpeza concluída; o diretório externo **`financeflow-8b-20261203-230441-275-0412c34966ac`** foi conferido ausente. Os arquivos privados gerados pelo filho estavam dentro dele. Não há recurso Docker criado por essa tentativa a remover; o ambiente persistente não foi acessado ou iniciado nesta correção.

Manifestos antes/depois em `.local/8b-initialization-fix` conferem a preservação dos arquivos técnicos e de todos os artefatos da execução externa. A investigação não modificou as evidências originais, nem os três documentos previamente alterados na preparação da 8B. O inventário Git permanece **três arquivos modificados e dois novos**, em main@7f448b33, staging vazio. `git diff --check` e whitespace dos arquivos novos aprovados. Não houve stage, commit ou push; 8C não iniciada.

Próxima validação externa, com a mesma baseline e sem iniciar o Compose original:

```powershell
& C:\FinanceFlow\scripts\Test-CleanClone.ps1 -SelfTest
& C:\FinanceFlow\scripts\Test-CleanClone.ps1 -ExpectedCommit 7f448b33aef7a1dd4dc0c5fb794537b5f370ffd2
```

Exigir **20/20** no SelfTest e a conclusão de todas as fases/limpeza do procedimento completo. A falha de parsing está corrigida, mas as fases posteriores ainda não foram comprovadas pela execução da 8B; a entrega permanece **aberta** até a reprodução completa aprovada.

**CORREÇÃO PONTUAL DA 8B CONCLUÍDA — PRONTA PARA NOVA VALIDAÇÃO EXTERNA.**

## Segunda execução externa — conferência e correção da limpeza final

Execução do usuário: **`.local/8b-clean-clone-results/20261204-000503-620-39a22940800a`**. Todos os artefatos foram lidos e preservados por SHA-256, incluindo os resumos/códigos originais. A execução chegou ao fim das verificações de aplicação e falhou somente na limpeza do filesystem: `completed=false`, `cleanupVerified=false`, `procedure.exitcode=1`, `failure=null` e todas as demais flags verdadeiras. Esses marcadores **não foram alterados retroativamente**.

### Resultados efetivamente comprovados

| Área | Evidência conferida |
|---|---|
| Clone | Origin GitHub correto, HEAD **7f448b33aef7a1dd4dc0c5fb794537b5f370ffd2**, status inicial e final vazios; manifesto fonte e verificações de ausência de herança concluídos antes da configuração |
| SDK/build | **10.0.404**; restore, build Release da solução e restore/build de QueryAnalysis com saída 0 |
| Domain | **116/116**, zero falhas/skips/erros do runner; 116 nós de teste no XML |
| Application | **189/189**, zero falhas/skips/erros do runner; 189 nós de teste |
| Integration | **595/595**, incluindo os testes SQL Server obrigatórios; zero falhas/skips/erros do runner; 595 nós de teste |
| Suíte completa | **900/900** em três XMLs; os seis códigos de restore/build/módulos/Docker são 0 |
| Regressão NuGet | **40/40**, PowerShell 5.1.26100.10068, cinco positivos e 35 negativos; códigos/resumos individuais conferidos |
| Auditoria NuGet real | `completed=true`, `reportsValidated=true`, `restoreSucceeded=true`; **15 códigos zero**, nenhum NU1900–NU1905 |
| Dependências | Oito projetos em **net10.0**, **259 ocorrências e 105 pares únicos pacote/versão**, recalculados dos inventários; grafos dos oito projetos ainda disponíveis foram conferidos antes da remoção do clone; nenhum advisory identificado nessa consulta |
| Banco vazio | `empty-server.log`: `new-empty-server`; provisionamento/migrations/reprovisionamento explícitos com saída 0 e mensagens de conclusão |
| SQL restrito/Snapshot | `database-contracts.log`: `migrations-snapshot-restricted-principals-ok`, saída 0; a consulta conferiu histórico esperado, logins separados, ausência de privilégios indevidos, Snapshot ligado e RCSI desligado |
| Imagem/API | Tag exclusiva da execução, imagem e processo não root; **UID 1654** |
| Binds efetivos | API **127.0.0.1:54593**, SQL **127.0.0.1:54594**, diferentes de 5443/14333 |
| HTTPS publicado | Script de identidade com **22 verificações** e script de contas com **14**, ambos saída 0; health/live/ready, OpenAPI e Swagger com 200 em Development e validação TLS pelo CRT do clone |
| Cenário financeiro | **54 chamadas HTTPS** registradas, incluindo criação/autenticação e as oito consultas financeiras; três arquivos de fase com `verified=true` |
| Registros do orquestrador | **184 registros de subprocessos com saída zero**; há 180 arquivos de código na raiz devido à reutilização de alguns nomes de checagem, e o único não zero nessa raiz é o resultado final do procedimento |

A regressão do clone está em `clone-evidence/8a-nuget-regression-results/20261204-000927-339-b89297a4`. A auditoria real está em **`clone-evidence/8a-nuget-results/20261204-000953-004-3eeacc29`**, fonte oficial `https://api.nuget.org/v3/index.json`, início registrado em **04/12/2026 03:09:53 UTC** (00:09:53 em America/Sao_Paulo). Relatórios completos de diretas/transitivas e vulnerabilidades foram conferidos; ausência de advisories refere-se somente a esse grafo/data/fonte, sem garantia absoluta ou permanente.

| Fase financeira | Income | Expense | Result | Conta A | Conta B | Soma dos saldos |
|---|---:|---:|---:|---:|---:|---:|
| Inicial | 4500 | 500 | 4000 | 8000 | 3000 | 11000 |
| Após reinício da API | 4500 | 500 | 4000 | 8000 | 3000 | 11000 |
| Após down sem -v e recriação SQL/API | 4500 | 500 | 4000 | 8000 | 3000 | 11000 |

Data financeira: **2026-12-04**. Os três arquivos `finance-*.json` guardam os totais esperados **somente depois** das asserções HTTP da respectiva fase; não são cópias dos corpos brutos. Os logs comprovam chamadas às listas de contas/categorias/transações/transferências, saldos, extratos e relatórios summary/by-category. As asserções aprovadas verificam grupos 4500/150/350, contrapartes/sinais da transferência, contagens, totais independentes da página e filtros por conta. Saldo inicial e transferência não integram receitas/despesas. Nenhum endpoint novo de patrimônio foi usado.

### Limpeza Docker comprovada na execução externa

Nomes efetivos em `isolation.json`: projeto **financeflow-8b-20261204-000503-620-39a22940800a**, imagem **financeflow-api:8b-20261204-000503-620-39a22940800a**, rede/volume com sufixos `-network`/`-data` desse projeto. Os labels de propriedade foram conferidos antes das remoções. Os **18 códigos `cleanup*.exitcode` são zero**, as três listagens finais de ausência de rede/volume/imagem estão vazias e a listagem final de containers também está vazia, todas com saída 0.

Isso comprova a limpeza Docker **no momento registrado pela execução**. Não foram iniciados containers ou consultado o banco nesta investigação; não se atribui às evidências uma inspeção Docker nova. O projeto financeflow, a imagem financeflow-api:local e o volume original não foram alvos do procedimento.

### Estado privado inicial e causa exata

Workspace identificado a partir do resumo, com nome e marcador de propriedade conferidos:

`C:\Users\jvito\AppData\Local\Temp\financeflow-8b-20261204-000503-620-39a22940800a`

Na primeira inspeção desta atividade, o workspace e `source` ainda existiam e **`source\.env` permanecia presente**. O PFX, o CRT e `.local/8b-private/compose.json` já estavam ausentes. Nenhum conteúdo privado foi lido ou impresso. O guard de propriedade/reparse points passou; havia remoção parcial efetiva, não apenas uma falha da checagem posterior.

A repetição **somente da chamada de limpeza** no workspace comprovadamente próprio reproduziu **`System.IO.DirectoryNotFoundException`**, identificador **`RemoveFileSystemItemIOError,Microsoft.PowerShell.Commands.RemoveItemCommand`**, HRESULT **0x80070003**, no arquivo `Microsoft.Extensions.Configuration.EnvironmentVariables.targets`. Seu caminho normal tinha **262 caracteres**:

`source\.local\packages\microsoft.extensions.configuration.environmentvariables\10.0.13\buildTransitive\netcoreapp2.0\Microsoft.Extensions.Configuration.EnvironmentVariables.targets`

O arquivo existia e era acessível pelo namespace estendido, apesar do erro de localização do provider na forma normal. A operação responsável era **`Remove-Item -LiteralPath $work -Recurse -Force` no finally de Test-CleanClone.ps1, linha 595 da revisão executada**. O catch suprimia detalhes privados e registrava apenas a mensagem genérica de limpeza não comprovada. A falha não ocorria no guard, que passou novamente em leitura.

Um ensaio independente criou arquivo fictício com caminho de **262 caracteres**: a chamada original reproduziu o mesmo tipo/identificador/HRESULT; `Remove-Item -LiteralPath` com prefixo estendido **`\\?\`** removeu a árvore. Evidência em `.local/8b-cleanup-fix/long-path-probe.json`. A causa está, portanto, no tratamento do caminho longo pela forma usada no PowerShell 5.1, e não em um lock presumido.

Os arquivos remanescentes não tinham atributo ReadOnly; não foram encontrados processos dotnet/MSBuild/VBCSCompiler na inspeção. O processo de investigação estava em C:\FinanceFlow. O diretório corrente interno do shell externo no instante original não foi registrado e não é inventado aqui. Nenhum processo foi morto ou teve seu diretório alterado; a remoção corrigida funcionou sem essas ações, sem mudanças de ACL ou política do Windows.

### Correção e validação pontuais

Novo helper específico **`Remove-OwnedDirectory`**, utilizado no finally e no SelfTest. Primeiro executa o guard existente, preservando caminho absoluto, igualdade com o alvo esperado, nome/marcador da execução e rejeição de reparse points. Somente depois converte o mesmo alvo validado para a forma Windows estendida e chama `Remove-Item -LiteralPath -Recurse -Force`. A ausência posterior continua obrigatória. Não há retry, comando global, mudança de confiança, supressão de falha ou ampliação do alvo.

O catch continua fail-closed e agora arquiva apenas **tipo, ErrorId e HRESULT** em `filesystem-cleanup-error.json` para falhas futuras; nunca serializa a mensagem bruta da exceção ou dados privados. Os **20 controles anteriores** foram preservados. Dois controles adicionais verificam rejeição de remoção com alvo esperado incorreto e remoção efetiva de um arquivo fictício **ReadOnly de 262 caracteres**. Resultado: **22/22 em Windows PowerShell 5.1**, parser sem erros.

Não foram repetidos clone, restore, build, 900 testes, auditoria NuGet, inicialização Docker ou fluxo financeiro. Somente orquestrador e este documento foram alterados nesta intervenção; aplicação, scripts publicados, dependências, schema/índices/grants, Dockerfile/Compose/CI permanecem preservados.

### Recuperação efetiva do workspace anterior

Após a reprodução sintética e antes da remoção real, o caminho do resumo foi confrontado com o **alvo absoluto explícito acima** e o ID exato da execução. O guard confirmou novamente o marcador e a ausência de reparse points. O helper corrigido foi aplicado ao próprio workspace remanescente: **remoção concluída**, workspace/clone/.env/certificados/configuração privada confirmados ausentes. Não há arquivo privado remanescente dessa execução nem comando externo de limpeza pendente.

Registros separados em **`.local/8b-cleanup-fix/recovery-summary.json`**, `original-removal-probe.json`, `workspace-before.json` e `reproduction-evidence.json`. Os **2.206 artefatos originais** permanecem inalterados por SHA-256. O resumo antigo continua com `completed=false`, limpeza falsa e saída 1; o complemento registra exclusivamente a recuperação posterior, sem converter retroativamente uma execução falha em sucesso.

### Suficiência das evidências e próximos passos

**Não é tecnicamente indispensável uma nova reprodução integral para esta correção isolada.** Clone/configuração/build/testes/auditoria/banco/HTTPS/finanças/reinicializações já foram comprovados nos artefatos; esses componentes não mudaram. A única fase falha foi reproduzida, corrigida, coberta por regressão e executada com sucesso no mesmo workspace real remanescente. A composição da execução original com a recuperação independente satisfaz os critérios técnicos exercitados, preservando a distinção de seus resultados.

Próxima ação: auditoria final das evidências originais e do complemento de limpeza. Não há reexecução integral ou comando destrutivo externo requerido por esta investigação. Se houver alteração posterior de componentes técnicos ou invalidação de algum artefato, reavaliar especificamente a evidência afetada. A **8B permanece oficialmente aberta nesta intervenção**, sem aprovação antecipada para commit/publicação ou início da 8C.

Manifestos antes/depois em `.local/8b-cleanup-fix` preservam os demais arquivos e evidências. Git mantém **main@7f448b33**, três arquivos modificados e dois novos no escopo acumulado da 8B, staging vazio, `git diff --check` e whitespace aprovados. Não houve stage, commit ou push; o ambiente persistente não foi acessado.

**CORREÇÃO DA LIMPEZA FINAL DA 8B CONCLUÍDA — EVIDÊNCIAS DA REPRODUÇÃO PRESERVADAS.**

## Auditoria técnica final — 06/12/2026

Auditoria restrita às evidências compostas da 8B, sem nova execução de clone, testes, regressões, auditoria NuGet ou validação Docker. Foram confrontados os relatórios originais, códigos de saída, asserções do orquestrador, manifestos SHA-256 e a recuperação complementar. Somente README principal, README da Etapa 8 e este documento foram atualizados. O orquestrador permanece idêntico à revisão corrigida e validada na intervenção anterior.

### Evidências aceitas

- Primeira execução: `.local/8b-clean-clone-results/20261203-230441-275-0412c34966ac`. O inicializador publicado terminou com saída zero; a falha era do leitor de `.env` no orquestrador. O uso de `-split '=', 2` preserva caracteres especiais e padding Base64; `Hashtable.Add` rejeita chaves duplicadas. O PFX é realmente aberto e validado com a senha lida. A reprodução isolada e os 20 controles anteriores permanecem registrados em `.local/8b-initialization-fix`.
- Reprodução principal: `.local/8b-clean-clone-results/20261204-000503-620-39a22940800a`. Clone obtido diretamente do GitHub, origin correto e commit **7f448b33aef7a1dd4dc0c5fb794537b5f370ffd2**; status Git inicial/final vazio e hashes dos arquivos publicados preservados. Ausência inicial de `.env`, certificados, `.local` e builds, seguida de geração independente pelo inicializador do clone. Não foram copiados segredos ou artefatos da instalação original.
- SDK **10.0.404**, restore/build Release e build de QueryAnalysis aprovados. Os três XMLs contêm efetivamente **116 Domain, 189 Application e 595 Integration: 900/900**, sem falhas, skips ou erros do runner, incluindo SQL Server real. Os seis códigos da suíte são zero.
- Regressão do clone em `clone-evidence/8a-nuget-regression-results/20261204-000927-339-b89297a4`: **40/40**, cinco controles positivos e 35 negativos, Windows PowerShell **5.1.26100.10068**.
- Auditoria real em `clone-evidence/8a-nuget-results/20261204-000953-004-3eeacc29`: inventários completos de **oito projetos/net10.0**, diretas/transitivas, **259 ocorrências e 105 pares únicos pacote/versão**, recalculados dos JSONs. Projetos dos relatórios de inventário e vulnerabilidades coincidem; a conferência anterior dos oito grafos restaurados está preservada em `reproduction-evidence.json`. **15 códigos zero**, `completed=true`, `reportsValidated=true`, `restoreSucceeded=true`, nenhum NU1900–NU1905 e nenhum advisory identificado. Fonte oficial e índice consultado estão arquivados; consulta de **04/12/2026, 03:09:53 UTC**. A conclusão é limitada ao grafo e à consulta registrada.
- Isolamento efetivo: projeto/tag/rede/volume exclusivos, portas API **127.0.0.1:54593** e SQL **127.0.0.1:54594**, diferentes das originais. Certificado próprio localhost, sem alteração do trust store, validação TLS habilitada. Imagem e processo API não root (**UID 1654**).
- `new-empty-server`, provisionamento, migrations explícitas e reprovisionamento aprovados. `database-contracts.log` comprova a execução das asserções de migrations, separação dos logins, privilégios restritos, Snapshot habilitado e RCSI desligado. O startup normal da API não foi usado para aplicar migrations.
- Scripts publicados de HTTPS executados contra o ambiente exclusivo: **22 verificações de identidade e 14 de contas**, saída zero. Health/live/ready, OpenAPI e Swagger responderam conforme Development. Há **54 chamadas HTTPS** no cenário financeiro próprio, abrangendo as oito consultas financeiras.

Os três arquivos financeiros registram `verified=true` depois das asserções HTTP: **4500 de receitas, 500 de despesas, 4000 de resultado, saldos 8000/3000 e soma 11000**, na fase inicial, após reinício da API e após remoção/recriação dos serviços com retenção do volume exclusivo. As categorias reconciliam **Salário 4500, Academia 150 e Alimentação 350**. As asserções verificam listas, filtros por conta, extratos completos e paginados, contrapartes e sinais da transferência. Os registros de totais esperados não são apresentados como corpos brutos das respostas. Resultado financeiro e soma dos saldos continuam distintos.

### Limpeza e segurança das correções

Os **184 registros de subprocessos têm saída zero**, mas isso não substitui as evidências de cada critério acima. A limpeza Docker apresenta **18 códigos zero**, labels de propriedade conferidos e listagens finais vazias de containers, rede, volume e imagem exclusivos. É evidência da ausência no momento registrado; nenhum Docker foi executado nesta auditoria.

A recuperação em **`.local/8b-cleanup-fix/recovery-summary.json`** comprova a aplicação do helper corrigido ao próprio workspace remanescente, com caminho/marcador conferidos e remoção concluída. A auditoria confirmou novamente que o workspace absoluto e seu clone não existem; portanto também estão ausentes `.env`, PFX, CRT e configuração privada do Compose que pertenciam a essa árvore. **Não há ação manual de limpeza pendente.**

O helper valida o caminho absoluto contra o alvo esperado, nome e marcador da execução e rejeita reparse points na raiz e nos descendentes antes da remoção recursiva. A forma estendida `\\?\` é aplicada somente ao alvo já validado, sem ampliar seu escopo; `-LiteralPath` evita expansão de curingas e a ausência posterior é obrigatória. Junctions e links detectados impedem a remoção. As proteções pressupõem um filesystem local confiável, sem substituição maliciosa concorrente dos caminhos durante o procedimento; não se atribui ao script isolamento contra um administrador hostil do host.

O finally deixa o diretório corrente do clone antes da limpeza, mantém falha explícita se propriedade/remoção/ausência não forem comprovadas e registra somente tipo/identificador/HRESULT de erro. Não há encerramento indiscriminado de processos, alteração de ACL/política ou exposição de segredos. Os resultados preservados em `.local/8b-cleanup-fix/validation-summary.json` comprovam **22/22 controles em PowerShell 5.1** e parser sem erros: os 20 anteriores, rejeição de alvo incorreto e remoção efetiva de arquivo ReadOnly com caminho de 262 caracteres. Não foram repetidos nesta auditoria.

### Preservação e matriz final

Os manifestos foram novamente conferidos: **2.206 artefatos da segunda execução, 1.915 evidências históricas e 17 artefatos da primeira execução**, sem diferenças SHA-256. O inventário técnico antes da auditoria coincide integralmente com o manifesto posterior à correção da limpeza. Produção, testes funcionais, dependências, migrations, Dockerfile, Compose, workflow e demais arquivos técnicos não foram alterados. Os registros desta conferência ficam em `.local/8b-final-audit`; nenhum artefato bruto é adicionado ao Git.

| Classificação | Conclusão da auditoria restrita à 8B |
|---|---|
| P0/P1 | Nenhum achado comprovado neste escopo |
| P2 — parsing de `.env` | Encerrado: causa reproduzida, correção pontual, PFX validado e regressões aprovadas |
| P2 — remoção com caminho longo | Encerrado: erro reproduzido, helper validado e workspace real removido |
| P3/limitações | Orquestração validada em Windows PowerShell 5.1; outras plataformas e o ramo UNC não foram exercitados nessa reprodução. Caches globais e camadas de imagens base podem ter sido usados. Persistência em volume não equivale a backup |

O ambiente persistente original não foi alvo dos comandos revisados e não foi acessado nesta auditoria. Não se declara prontidão para dados financeiros reais, hospedagem pública ou conclusão da Etapa 8.

### Parecer sobre as evidências compostas

**Os critérios técnicos da 8B estão satisfeitos.** A execução real comprova instalação, aplicação, segurança, testes, dependências e persistência; a única fase residual falha foi identificada com precisão, reproduzida isoladamente, corrigida e executada com sucesso no mesmo workspace. As correções se limitam ao parsing anterior às fases aprovadas e à remoção posterior a elas; não modificam a baseline clonada nem os componentes que produziram os resultados. Os hashes preservam essa relação entre código e evidência. Não existe lacuna material que justifique repetir a reprodução integral nesta auditoria.

O resultado original continua **`procedure.exitcode=1`, `completed=false`, `cleanupVerified=false`**. **Não houve execução integral do orquestrador final com saída zero.** A aprovação utiliza explicitamente a execução original e o complemento independente de limpeza, sem alterar retroativamente seus resumos.

Git conferido em **main@7f448b33**, com os cinco arquivos locais esperados: três modificados (README principal, README da Etapa 8 e validação 8A) e dois novos (este documento e o orquestrador). Staging vazio; parser PowerShell, `git diff --check` e whitespace dos arquivos novos aprovados. Nenhum stage, commit ou push realizado.

**Aprovação técnica para commit. A 8B permanece não publicada e oficialmente aberta até publicação autorizada e aprovação da próxima CI; 8C não iniciada.** Não há comando externo de limpeza ou repetição integral requerido por este parecer. Alterações posteriores devem ser avaliadas quanto à evidência que possam invalidar.

**ENTREGA 8B APROVADA PARA COMMIT — REPRODUÇÃO A PARTIR DE CLONE LIMPO COMPROVADA, COM LIMPEZA COMPLEMENTAR VALIDADA.**

## Publicação e encerramento oficial da 8B — 06/12/2026

Publicada em **1a9eac056f0ff4f1a2b56eea3ffcada4f6bb1b4f**, `feat: validate reproducible setup from a clean clone`. A [GitHub Actions #18 / 47674419548](https://github.com/JoaoVDM/FinanceFlow/actions/runs/47674419548) foi conferida diretamente no GitHub: branch main, SHA esperado, execução concluída com **Success**. Job **146160779721** e todas as etapas foram aprovados, incluindo Docker, restore, regressão offline, auditoria real, build Release, suíte funcional e build da imagem diagnóstica.

**Entrega 8B oficialmente concluída.** A CI do commit publicado não altera a natureza da reprodução histórica: execução principal com saída **1/`completed=false`**, associada à limpeza complementar comprovada no próprio workspace. Não se declara execução integral do orquestrador final com saída zero. Nenhum artefato, resumo ou código de saída anterior foi modificado; não houve repetição da reprodução para a consolidação documental da 8C.
