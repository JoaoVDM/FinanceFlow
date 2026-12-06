# Material de portfólio — revisão e publicação manual

[README](../../README.md) · [Demonstração](../demonstracao.md) · [Qualidade](../qualidade-e-testes.md)

Conteúdo preparado para revisão e publicação manual pelo autor. A licença MIT está aplicada ao projeto e a primeira versão v1.0.0 foi aprovada; tag e GitHub Release continuam pendentes. Nada foi publicado na Vitrine.dev, LinkedIn ou configurações do GitHub nesta entrega. Use somente capturas reais com dados fictícios e não apresente a release como publicada.

## Vitrine.dev

### Título

**FinanceFlow — API de finanças pessoais com .NET 10 e SQL Server**

### Descrição curta

API REST de portfólio backend .NET para contas, receitas, despesas, transferências e relatórios, com JWT, precisão monetária e testes em SQL Server real.

### Descrição completa

FinanceFlow é uma API REST de gestão financeira pessoal criada para demonstrar desenvolvimento backend em C# e .NET 10. O projeto registra contas e categorias por usuário, permite lançar receitas e despesas, transferir valores entre contas próprias e consultar saldos, extratos e relatórios por período ou categoria.

A solução é um monólito modular em quatro camadas, com princípios de Clean Architecture. ASP.NET Core compõe o HTTP; Application coordena os casos de uso; Domain protege as invariantes; Infrastructure implementa Identity, JWT e persistência com EF Core e SQL Server.

Os principais desafios foram garantir centavos exatos sem arredondamento silencioso, impedir duplicação após repetição de requisições, coordenar edições concorrentes e manter contagens, páginas e totais consistentes. O projeto usa idempotência persistida, RowVersion/If-Match, transações e Snapshot Isolation, com restauração segura das sessões antes do retorno ao pool.

A qualidade foi verificada por 900 testes funcionais, incluindo integração com SQL Server real via Testcontainers, auditoria de dependências e procedimentos Docker isolados. A análise de consultas avaliou 32 cenários sintéticos em duas escalas, sem converter os resultados em promessa de capacidade de produção. A instalação foi comprovada a partir de clone real, com configuração independente e limpeza complementar documentada.

É um projeto demonstrativo com dados fictícios, sem integração bancária, frontend ou hospedagem pública. O objetivo é tornar decisões de engenharia verificáveis por código, testes, documentação e CI.

### Objetivo

Demonstrar capacidade de construir, testar e documentar uma API backend .NET com regras financeiras consistentes e limites operacionais explícitos.

### Funcionalidades para destacar

- Identidade JWT e autorização por proprietário.
- Contas/categorias com histórico inativo preservado.
- Receitas, despesas e transferências próprias.
- Idempotência, concorrência otimista e cancelamento/exclusão lógica.
- Saldos por data, extratos reconciliados e relatórios.
- Filtros, paginação e agregações SQL.

### Tecnologias e tags sugeridas

`csharp`, `dotnet`, `aspnet-core`, `entity-framework-core`, `sql-server`, `docker`, `rest-api`, `jwt`, `testcontainers`, `xunit`, `github-actions`, `clean-architecture`, `backend`.

GitHub: <https://github.com/JoaoVDM/FinanceFlow>.

### Diferenciais e aprendizados demonstrados

| Desafio | Decisão e aprendizado verificável |
|---|---|
| Dinheiro exato | Validar JSON antes da conversão e manter decimal até o SQL |
| Repetição de POST | Persistir intenção/resposta idempotente na mesma transação |
| Edição concorrente | Aplicar RowVersion como precondição real, sem retry cego |
| Relatórios multiquery | Compartilhar Snapshot e restaurar a sessão física no pool |
| Segurança operacional | Separar usuários SQL, evitar segredos em logs/build e rejeitar auditoria incompleta |
| Reprodutibilidade | Clonar a baseline real e comprovar instalação, persistência e limpeza por evidências rastreáveis |

### Resultados que podem ser citados

900 testes (116/189/595), 40 regressões do auditor, 22 controles do orquestrador, 36 verificações HTTPS da reprodução e 32 cenários/160 amostras/64 planos reais de desempenho. As quantidades são evidências de escopos distintos, não uma soma de testes funcionais. Não há número de usuários, clientes, receita, percentual de cobertura ou ganho comercial alegado.

## About do GitHub

> API REST de finanças pessoais em .NET 10 e SQL Server, com JWT, idempotência, concorrência otimista, extratos reconciliados e testes SQL reais. Portfólio backend.

Topics sugeridos: `csharp`, `dotnet`, `aspnet-core`, `ef-core`, `sql-server`, `docker`, `rest-api`, `jwt`, `testcontainers`, `xunit`, `clean-architecture`, `personal-finance`.

Não foram alterados About/topics remotamente.

## Texto para LinkedIn

Desenvolvi o FinanceFlow, uma API REST de gestão financeira pessoal, como projeto de portfólio backend em C# e .NET 10.

Além do cadastro de contas, receitas e despesas, trabalhei em problemas que exigem cuidado com consistência: transferências atômicas, idempotência persistida, edições concorrentes com If-Match e relatórios reconciliados sob Snapshot Isolation.

A solução usa ASP.NET Core, EF Core, SQL Server, Docker e Testcontainers. A baseline publicada passou por 900 testes funcionais e CI; também documentei a instalação a partir de clone limpo e os limites das medições sintéticas de desempenho.

O repositório reúne código, decisões arquiteturais, guias de execução e exemplos com dados fictícios. É um projeto demonstrativo, sem operação bancária ou dados financeiros reais.

Código e documentação: https://github.com/JoaoVDM/FinanceFlow

#DotNet #CSharp #Backend #ASPNETCore #SQLServer

## Capturas reais sugeridas

1. Após autorização para iniciar um ambiente de demonstração próprio, siga o [guia](../demonstracao.md). Não use a instalação persistente de outra pessoa nem dados pessoais.
2. Capture o Swagger com a lista de recursos; feche os blocos de cadastro/login e evite mostrar campos preenchidos de senha/Authorization.
3. Capture somente respostas sintéticas de summary e by-category com 4500/500/4000 e grupos reconciliados. Use recorte que exclua token, request headers, cookies e ferramentas de rede.
4. Use os diagramas Mermaid versionados para ilustrar a arquitetura; não acrescente componentes inexistentes.
5. Se mostrar CI, capture a execução pública aprovada com commit e data, sem sugerir aprovação de uma release ainda não publicada.

Nenhuma screenshot foi fabricada ou capturada nesta entrega. Revise cada imagem antes de publicação; não inclua `.env`, PFX, connection strings ou logs brutos. A decisão de publicar e o texto final são do autor.
