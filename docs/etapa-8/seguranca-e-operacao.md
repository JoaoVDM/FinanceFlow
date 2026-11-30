# Segurança e operação — limites do MVP

Este documento descreve a configuração local e os requisitos ainda necessários para uma eventual hospedagem. Não é certificação, conformidade regulatória, auditoria exaustiva ou autorização para dados financeiros reais.

## Identidade, autorização e respostas

JWT HS256 com chave aleatória de pelo menos 32 bytes, issuer/audience, assinatura, expiração e claims obrigatórias. Tokens duram 15 minutos e têm tolerância de 30 segundos. ASP.NET Core Identity mantém somente hashes de senha; bloqueio após cinco falhas por 15 minutos. Logout é global, alteração de senha incrementa TokenVersion e desativação impede uso; estado atual é consultado no SQL em cada token. Banco indisponível durante essa validação falha fechado com 401, não dá acesso e não é convertido genericamente em 503. Indisponibilidade conhecida durante a operação financeira conserva seu contrato 503. Senha inválida, bloqueio e usuário inativo usam resposta de login genérica.

Cadastro duplicado retorna 409 por contrato publicado; isso permite inferência da existência de e-mail e deve ser revisto com confirmação/recuperação antes de uso público. Não foram adicionados refresh tokens, MFA, e-mail, OAuth ou sessões por dispositivo. O uso de JWT próprio está delimitado pelo [ADR-002](../etapa-1/adr/002-autenticacao-e-autorizacao.md).

Autorização MVC padrão, somente register/login e health explicitamente anônimos entre as rotas publicadas. Proprietário vem da identidade; DTOs não recebem UserId. Contas, categorias, transações, transferências, saldos, extratos e relatórios filtram por proprietário no SQL; referências alheias são 404. Essa revisão preserva a regressão anterior de filtros/contagens/totais, RowVersion, If-Match e idempotência.

Toda resposta em `/api`, inclusive login/perfil, validação, 401 e 429, recebe `Cache-Control: no-store`. É uma diretiva ao cliente/intermediário, não garantia contra um cliente malicioso que copie os dados. Problem Details mantém código e TraceId e não devolve stack, mensagem SQL ou connection string. O trace identifica a falha, não o usuário ou o corpo financeiro.

## Logs e privacidade

Não há HTTP body logging, log de Authorization ou sensitive data logging do EF habilitado. Além de Command/Update, Query/Connection/Transaction do EF são suprimidos porque podem emitir a exceção bruta antes do handler. Hosting.Diagnostics fica no mínimo Warning para impedir request-start/finish com query string em Development. O handler continua emitindo **tipo da exceção + TraceId**, e SnapshotReadSession mantém seu aviso seguro sobre retirada do pool. Não foram suprimidos todos os logs ou avisos de Data Protection.

O [comportamento padrão do .NET 10](https://learn.microsoft.com/en-us/aspnet/core/fundamentals/error-handling?view=aspnetcore-10.0#iexceptionhandler) suprime diagnósticos de exceções tratadas por IExceptionHandler. O projeto já retorna true no handler; não foi necessário trocar essa política. Os testes capturam mensagem formatada **e** Exception dos providers de logging, usando somente marcadores fictícios em query/header/body/exceção. Isso cobre os caminhos exercitados e os níveis padrão, não toda combinação de log possível. Alterar níveis para Debug/Trace, habilitar LogTo/HTTP logging/IdentityModel PII ou incluir request scopes com dados requer nova revisão. Quem opera o host deve restringir acesso e retenção dos logs.

A ferramenta QueryAnalysis aceita apenas seu SQL descartável prefixado, gera dados fictícios e registra etapa/tipo/número SQL sem mensagem bruta. Seus comandos/planos contêm parâmetros sintéticos e ficam em `.local`, não são documentação publicável. Nenhum artefato de diagnóstico deve ser tratado automaticamente como isento de dados sensíveis se a ferramenta for alterada para aceitar dados externos.

## HTTPS, certificados, CORS e proxy

Compose publica API **127.0.0.1:5443 → HTTPS8443** e SQL **127.0.0.1:14333**. Não há listener HTTP publicado. No pipeline, `/api` em HTTP é rejeitado com 400 **sem redirecionar/retransmitir corpo com credenciais**. Essa rejeição não desfaz a exposição de uma senha que um cliente já enviou em HTTP; clientes devem usar HTTPS desde a primeira requisição. HSTS é ativado fora de Development; o middleware exclui loopback por padrão. A regressão usa host fictício não loopback para verificar essa distinção.

O certificado local é autoassinado para localhost/loopback, válido por 30 dias, montado somente leitura. A ferramenta de readiness aceita somente HTTPS loopback, exige igualdade do certificado apresentado, nome correto e validade; não instala confiança global nem ignora qualquer certificado. O HttpClient do probe tem timeout de cinco segundos. Certificados de desenvolvimento não substituem TLS apropriado para hospedagem.

**Renovação local:** verificar a validade com antecedência; quando autorizado, gerar novo par PFX/CRT em diretório isolado, protegendo a chave privada, e substituir administrativamente os dois arquivos montados. Atualizar a senha do PFX apenas se a nova exportação exigir, sem trocar JWT ou senhas SQL. Reinício somente da API exige autorização e nova verificação HTTPS/readiness com o CRT novo. `Initialize-LocalEnvironment.ps1` é uma inicialização única e recusa `.env`/PFX existentes; **não apagar `.env` para renovar certificado**. Nenhuma renovação foi executada na 8A.

Sem frontend, CORS não concede origens. Uma interface futura exige lista explícita de origens autorizadas; CORS não é autorização. Não há forwarded headers habilitados: X-Forwarded-For/Proto de clientes não mudam protocolo nem IP do limiter. AllowedHosts aceita localhost/loopback. Antes de proxy público, definir hosts, terminação TLS, KnownProxies/KnownNetworks e processamento/ordem dos headers conforme a topologia; não usar confiança irrestrita. Validar também a identidade do IP usado para limitar tentativas.

## Segredos e configurações

`.env`, `.local`, PFX/P12/PEM/KEY, appsettings.Local.json e arquivos de IDE/dumps não devem entrar no Git nem no contexto Docker. Nenhuma chave/senha é gerada no Dockerfile. A API recebe somente sua senha SQL, chave JWT e senha do certificado no ambiente em execução; administrador/migrador são reservados às ferramentas explícitas. Variáveis de ambiente são legíveis por quem administra o host/Docker: não são um cofre. Não imprimir `docker inspect` completo ou `docker compose config` interpolado, nem anexar `.env`, PFX, snapshots de processos ou dumps a issues.

Options inválidas impedem startup com mensagens estruturais seguras; connection string rejeita sa, segurança integrada e PersistSecurityInfo. Em local, Encrypt=True/TrustServerCertificate=True é intencional para o SQL descartável/local. Em eventual hospedagem, usar rede privada, certificado SQL com cadeia/nome verificáveis e TrustServerCertificate=False, além de TLS externo adequado e gestão de segredos específica do provedor.

Se um segredo real for descoberto, registrar caminho/tipo sem valor, revogar e substituir mediante autorização, identificar usos/logs/imagens e revisar impacto. Apagar o arquivo atual não revoga segredo nem remove o histórico. Não reescrever Git ou rotacionar o ambiente persistente implicitamente.

## SQL, Snapshot e saúde

Admin provisiona; migrador aplica migrations explicitamente; API tem grants por objeto/coluna e não faz DDL. Normal startup não provisiona nem migra. `ALLOW_SNAPSHOT_ISOLATION ON` pertence ao provisionamento administrativo explícito, sem RCSI global. SnapshotReadSession preservado: transação consistente, restauração ReadCommitted na mesma sessão, limpeza independente do token cancelado/timeout limitado e retirada só do pool correspondente se necessário. Não há fallback inconsistente.

`/health` e `/health/live` verificam processo; `/health/ready` verifica conexão, migrations, Snapshot e SELECT mínimo nos objetos financeiros com a identidade restrita. Corpo de falha é somente notReady/503. Há connect timeout da connection string e command timeout SQL de 15 segundos; **não há deadline total único do endpoint**, que executa vários comandos. O probe de contêiner limita sua própria chamada a cinco segundos, e o Compose controla intervalo/retries. Não se confunde um 503 de readiness com processo morto. Conectividade restabelecida permite nova avaliação, sem alterar schema automaticamente. Health checks não substituem monitoramento, backup ou testes de restauração.

## Limites e disponibilidade

Kestrel e endpoints de escrita limitam corpo a **16384 bytes**; campos/JSON desconhecidos e sintaxe inválida têm validação própria. A verificação de 413 precisa do Kestrel real (TestServer não comprova esse limite). Registro 3/min/IP, login 5/min/IP, senha 5/15min/usuário e API autenticada 120/min/usuário; filas zero, 429 + Retry-After. A ordem é autenticação → autorização → limiter, permitindo limitar por identidade validada. JWT inválido em rota protegida retorna 401 antes da política autenticada; não é uma proteção para volume ilimitado de tráfego anônimo. Estado dos limiters é local à instância e reinicia com ela, sem proteção distribuída/volumétrica alegada.

## Imagem e CI

Dockerfile multi-stage, SDK apenas no build, runtime ASP.NET 10.0.15, APP_UID não root e porta8443. Tag de SDK 10.0.404 e pacotes existentes foram mantidos; nenhuma imagem foi atualizada por existir versão mais nova. O Compose de desenvolvimento usa certificado ro, loopback e perfis tools. A revisão de texto/contexto não substitui o build e execução da imagem ou análise de CVEs do sistema operacional.

CI mantém contents:read, checkout/setup oficiais, Docker obrigatório, restore/build e suíte SQL completa. Acrescenta auditoria NuGet de diretas/transitivas e build de imagem com tag de CI, sem publicação/deploy. Falha de fonte ou advisory faz a auditoria falhar; ausência de fonte não é aprovação. O workflow modificado só terá resultado real após publicação autorizada e nova execução no GitHub.

## Antes de hospedagem pública

Ainda definir provedor/custos, domínio/hosts, TLS/proxy confiável, banco privado e dimensionamento; selecionar licenciamento adequado. [SQL Server 2022 Developer](https://download.microsoft.com/download/9/3/d/93d32de6-f268-45ed-ba25-2f9a6756b6af/SQL_Server_2022_Licensing_guide.pdf) é destinado a desenvolvimento/teste/demonstração, não produção. Rever licenças e atualizações das imagens e pacotes para o uso escolhido.

Preparar backups protegidos **e restauração testada**, rotação e custódia de segredos, monitoramento/alertas, incidentes/recuperação, retenção/privacidade, confirmação/recuperação de conta e revisão de segurança específica do ambiente. Esses requisitos não foram implementados nem contratados nesta entrega. Refresh/MFA/OIDC permanecem backlog. Não há prontidão bancária, teste de penetração completo ou declaração de conformidade.
