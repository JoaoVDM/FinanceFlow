# Guia de instalação e execução

[README](../README.md) · [Demonstração](demonstracao.md) · [Segurança operacional](etapa-8/seguranca-e-operacao.md)

## Pré-requisitos

O procedimento local foi comprovado em **Windows PowerShell 5.1**, com Git, `curl.exe` e Docker Desktop em modo Linux containers. O inicializador usa APIs criptográficas Windows; não se declara suporte desse fluxo a Linux/macOS/UNC. A CI executa build/testes e auditoria em Linux, o que é uma validação diferente.

| Componente | Referência verificada |
|---|---|
| .NET SDK | `global.json`: 10.0.400 com `latestPatch`; execução comprovada em **10.0.404** |
| Runtime da imagem | ASP.NET **10.0.15** |
| EF Core / Identity / JwtBearer / OpenAPI | Pacotes **10.0.13** |
| SqlClient | **6.1.8** |
| SQL Server | **2022-CU22-GDR1-ubuntu-22.04**, edição Developer |
| Testcontainers.MsSql / xUnit v3 | **4.16.0 / 4.0.2** |
| Git / Compose observados na preparação 8B | **2.56.1.windows.1 / 5.7.0**; não são mínimos universais comprovados |

Versões são as fixadas/verificadas, não recomendação para ignorar futuras atualizações de segurança. Docker precisa de recursos suficientes para SQL Server e fixtures, acesso aos registries e montagem do diretório de trabalho. GitHub/NuGet precisam estar acessíveis. A edição SQL Server Developer é destinada a desenvolvimento/testes; não é licença de produção.

## Instalação nova com Docker

Execute na raiz do clone, em Windows PowerShell 5.1. Os comandos desta seção **criam um ambiente persistente de desenvolvimento**. Não os execute contra uma instalação existente sem revisar seus dados e configuração.

### 1. Obter o código e conferir ferramentas

```powershell
git clone https://github.com/JoaoVDM/FinanceFlow.git
Set-Location FinanceFlow
git status --short
dotnet --version
docker info
docker compose version
```

Para reproduzir uma revisão histórica, faça checkout explícito do commit desejado em um clone separado. A baseline da preparação 8C é `1a9eac056f0ff4f1a2b56eea3ffcada4f6bb1b4f`, com [CI #18 aprovada](https://github.com/JoaoVDM/FinanceFlow/actions/runs/47674419548).

### 2. Gerar configuração própria

```powershell
& .\scripts\Initialize-LocalEnvironment.ps1
docker compose config --quiet
```

O inicializador gera cinco segredos aleatórios distintos, `.env` e certificado localhost de **30 dias** em `.local/certs/api.pfx`/`api.crt`. Recusa sobrescrever `.env`/PFX e não altera o repositório nem a confiança do Windows. Não copie esses arquivos de outro ambiente. `.env`/`.local` são ignorados pelo Git e excluídos do contexto Docker; PFX é privado, CRT é o certificado público.

Não imprima `docker compose config` interpolado, `.env` ou `docker inspect` completo: podem revelar credenciais. Nunca coloque JWTs/senhas em issues, screenshots ou histórico de comandos.

### 3. Criar banco e aplicar migrations explicitamente

```powershell
docker compose up -d --wait sqlserver
docker compose build api
docker compose --profile tools run --rm provision
docker compose --profile tools run --rm migrations
docker compose --profile tools run --rm provision
docker compose up -d --no-build --wait api
docker compose ps
```

O primeiro provisionamento cria banco/logins; o migrador aplica o schema; o segundo provisionamento verifica/aplica os grants dos objetos criados. Todos os comandos devem terminar com saída zero. Em PowerShell 5.1, confira `$LASTEXITCODE` após cada comando nativo e interrompa a sequência se falhar.

- Administrador: somente provisionamento.
- `FinanceFlowMigrator`: migrations explícitas.
- `FinanceFlowApi`: acesso restrito aos objetos/colunas necessários, sem DDL.
- Provisionamento habilita Snapshot Isolation; não habilita RCSI.
- Startup normal não cria/migra banco. Readiness não configura o banco.

Compose utiliza projeto `financeflow`, imagem `financeflow-api:local`, rede própria e volume nomeado `sql-data`. Binds no host: API **127.0.0.1:5443**, SQL **127.0.0.1:14333**. Não reutilize esses identificadores para uma segunda instalação simultânea.

### 4. Validar HTTPS

```powershell
curl.exe --cacert .local/certs/api.crt https://localhost:5443/health
curl.exe --cacert .local/certs/api.crt https://localhost:5443/health/live
curl.exe --cacert .local/certs/api.crt https://localhost:5443/health/ready
curl.exe --cacert .local/certs/api.crt --output NUL --write-out '%{http_code}' https://localhost:5443/openapi/v1.json
```

Esperado: 200; readiness informa `status=ready`. Liveness não depende do banco. Swagger está em `https://localhost:5443/swagger/index.html`, somente Development, assim como OpenAPI. O navegador pode alertar sobre o certificado autoassinado; use o CRT nas ferramentas, sem desabilitar TLS ou instalar confiança global como atalho.

Os scripts seguintes criam usuários/contas fictícios e podem deixar registros de demonstração inativos. Execute somente no ambiente escolhido para testes, nunca contra dados reais:

```powershell
& .\scripts\Test-LocalApi.ps1 -BaseUrl https://localhost:5443
& .\scripts\Test-LocalAccounts.ps1 -BaseUrl https://localhost:5443
```

Ambos usam o CRT da raiz do projeto e aceitam apenas loopback HTTPS. Login tem limite por IP; se executados imediatamente em sequência, aguarde a janela indicada por `Retry-After` quando houver 429.

### 5. Encerrar e retomar preservando dados

```powershell
docker compose down
# Em outra sessão, no mesmo clone e com a mesma configuração:
docker compose up -d --no-build --wait sqlserver api
```

Não use `down -v`, `volume rm` ou `system prune` como troubleshooting. Reinicialização com volume não é backup nem recuperação de desastre. Segredos, certificado e volume devem continuar consistentes.

## Alternativa: API pelo Kestrel

Mantenha somente SQL no Compose; pare a API do mesmo ambiente para liberar 5443. O host precisa de .NET SDK e das configurações geradas. Não carregue credenciais administrativas no processo normal da API.

```powershell
docker compose stop api
docker compose up -d --wait sqlserver
& .\scripts\Use-LocalEnvironment.ps1 -Mode DatabaseTools
dotnet run --project src/FinanceFlow.Api --no-launch-profile -- --provision-database
dotnet run --project src/FinanceFlow.Api --no-launch-profile -- --migrate
dotnet run --project src/FinanceFlow.Api --no-launch-profile -- --provision-database
& .\scripts\Use-LocalEnvironment.ps1 -Mode Api
dotnet run --project src/FinanceFlow.Api --no-launch-profile --urls https://localhost:5443
```

O modo `Api` remove do processo as variáveis administrativas/migradoras. Use `Ctrl+C` para encerrar o Kestrel e feche o terminal para descartar suas variáveis. Se o banco já foi provisionado/migrado, não é necessário repetir as operações administrativas para cada boot.

## Ambientes descartáveis de validação

Os procedimentos abaixo são distintos do Compose persistente. Leia seus pré-requisitos; não precisa executá-los todos para explorar a API.

| Procedimento | Finalidade |
|---|---|
| `scripts/Test-DockerSuite.ps1` | Solução completa em Docker, SQL real, três XMLs e exigência 900/900 |
| `scripts/Test-DependencyAuditRegression.ps1` | 40 cenários offline de integridade do auditor |
| `scripts/Test-DependencyAudit.ps1` | Consulta real oficial de diretas/transitivas e validação dos relatórios |
| `scripts/Test-OperationalImage.ps1` | Build/HTTPS/banco/segurança com imagem e recursos exclusivos |
| `scripts/Test-QueryPerformance.ps1` | Duas escalas sintéticas e métricas diagnósticas |
| `scripts/Test-CleanClone.ps1` | Clone real externo, configuração independente e ciclo completo isolado |

```powershell
& .\scripts\Test-CleanClone.ps1 -SelfTest
& .\scripts\Test-CleanClone.ps1 -ExpectedCommit 1a9eac056f0ff4f1a2b56eea3ffcada4f6bb1b4f
```

SelfTest esperado: 22 controles; não executa reprodução. O segundo comando é um **procedimento disponível para nova reprodução**, não uma execução alegada nesta documentação. A comprovação histórica da 8B clonou `7f448b33` e foi aceita por evidências compostas, preservando o resultado original 1/`completed=false` e a recuperação de limpeza separada. [Registro completo](etapa-8/entrega-8b-validacao.md).

Não se declara suporte do orquestrador a Linux, macOS ou UNC. Requer daemon Docker Desktop local, diretório externo novo e recursos exclusivos; não reutiliza a imagem/volume persistentes. Históricos continuam em `.local/8a-*`, `.local/7c-*` e `.local/8b-*`, conforme cada script, mesmo após a conclusão das etapas.

## Troubleshooting

| Sintoma | Verificação e ação delimitada |
|---|---|
| Docker indisponível | Verifique Docker Desktop em Linux containers e `docker info`; testes SQL obrigatórios devem falhar claramente, sem skips |
| 5443/14333 ocupadas | Identifique o processo/ambiente existente; não inicie outra instalação sobre as mesmas portas. Para validação isolada, use o orquestrador |
| Certificado expirado | Confira validade. Renovação exige novo par PFX/CRT e senha correspondente, preservando JWT/SQL; siga o procedimento operacional. Não apague `.env` nem reinicialize todos os segredos |
| `.env` já existe / login SQL falha | Preserve arquivos/volume e confira se pertencem ao mesmo ambiente. Inicializador não é ferramenta de rotação. Não regenere credenciais automaticamente |
| NuGet indisponível / NU1900 | Verifique rede/fonte oficial e repita somente a etapa afetada quando restabelecida. Auditoria inconclusiva não equivale a ausência de advisories |
| Readiness 503 | Confira saúde do SQL e conclusão de provisionamento/migrations/grants/Snapshot. Não devolva sucesso artificial nem exponha logs privados |
| HTTP 400 no `/api` | Use HTTPS desde a primeira requisição; não há redirecionamento de corpo sensível |
| 401 após logout/senha/desativação | Revogação global é esperada; autentique novamente quando a conta permanecer ativa |
| Limpeza com caminho longo | A versão atual do orquestrador usa caminho Windows estendido após validar propriedade. Preserve o resumo/manifesto e não remova árvores sem conferir caminho, dono e reparse points |

Não altere políticas de segurança do Windows ou mate processos indiscriminadamente. Requisitos de hospedagem, backups, proxy/TLS e rotação estão em [segurança e operação](etapa-8/seguranca-e-operacao.md).
