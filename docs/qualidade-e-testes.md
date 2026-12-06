# Qualidade, testes e evidências

[README](../README.md) · [Arquitetura](arquitetura.md) · [Segurança e operação](etapa-8/seguranca-e-operacao.md)

## Estratégia

| Projeto | Casos aprovados | Responsabilidade |
|---|---:|---|
| FinanceFlow.Domain.Tests | 116 | Invariantes, centavos, datas e mudanças permitidas |
| FinanceFlow.Application.Tests | 189 | Casos de uso, identidade atual, filtros, resultados e falhas com doubles específicos |
| FinanceFlow.IntegrationTests | 595 | Contratos HTTP/OpenAPI, JWT, modelo, SQL Server real, concorrência e operação |
| Total funcional | **900** | Zero falhas, ignorados e erros do runner nos relatórios aprovados |

Integração combina testes HTTP sem banco quando apropriado e fixtures **SQL Server 2022 com Testcontainers**, sem EF InMemory/SQLite como substitutos. A ausência de Docker falha os testes SQL obrigatórios. Não há percentual de cobertura alegado.

As garantias exercitadas incluem isolamento por proprietário em itens/contagens/totais, JWT e revogação reais, idempotência persistida, RowVersion/If-Match, rollback, exclusão/cancelamento lógico, retroativos, inatividade, reconciliação, decimal exato, overflow, deadlock, timeout e recuperação. Concorrência financeira utiliza sincronização coordenada; sleeps arbitrários não são a prova do estado crítico.

## Execução local e CI

```powershell
dotnet restore FinanceFlow.slnx --configfile NuGet.Config
dotnet build FinanceFlow.slnx --configuration Release --no-restore
dotnet test FinanceFlow.slnx --configuration Release --no-build --no-restore
dotnet build tools/FinanceFlow.QueryAnalysis/FinanceFlow.QueryAnalysis.csproj --configuration Release
```

Docker precisa estar acessível aos testes. O runner é **Microsoft.Testing.Platform**, com xUnit v3. A ferramenta QueryAnalysis é um projeto independente da solução, abrangido explicitamente pelo auditor de dependências.

O [workflow](../.github/workflows/build.yml) tem `contents: read` e executa Docker, restore, regressão offline de integridade, auditoria real de diretas/transitivas, build Release, suíte completa e build de imagem diagnóstica. Não usa continue-on-error, não publica imagem e não realiza deploy. A [CI #19 / 47684284457](https://github.com/JoaoVDM/FinanceFlow/actions/runs/47684284457) aprovou a baseline **5ad8348a803a2dcba5ef6a6ade83b9b1e31ea8a6**, encerrando a 8C. Status, SHA e etapas foram conferidos diretamente no GitHub; o autor confirmou nos logs **900/900**, zero falhas/ignorados, build Release com zero erros/warnings, **40/40** regressões NuGet, auditoria de dependências com saída zero e build da imagem aprovado. Não houve repetição local dessas validações. Essa CI não cobre os ajustes documentais posteriores de encerramento.

A [CI #18 / 47674419548](https://github.com/JoaoVDM/FinanceFlow/actions/runs/47674419548) continua sendo a evidência histórica de **1a9eac0** e da publicação da 8B. O autor informou revisão visual do repositório e dos diagramas sem problemas após a publicação da 8C; não se atribui essa revisão a um renderer executado no sandbox. A licença MIT está publicada e reconhecida pelo GitHub conforme confirmação do autor.

## Validações complementares

| Procedimento | Evidência consolidada | Limite da conclusão |
|---|---|---|
| Auditor de dependências | 40/40 regressões, cinco positivos e 35 negativos; Windows PS5.1 e PS7.6.10/Linux | Regressão offline testa integridade, não consulta vulnerabilidades |
| Auditoria NuGet real do clone | Oito projetos/net10.0, 259 ocorrências, 105 pares únicos; nenhum advisory identificado | Consulta oficial do grafo em 04/12/2026; não certificação ou garantia permanente |
| Imagem operacional 8A | 39 códigos zero e limpeza comprovada | Cenários locais/descartáveis exercitados, não auditoria completa de produção |
| HTTPS da 8B | 22 verificações de identidade + 14 de contas | Serviços exclusivos, certificado validado e dados fictícios |
| Guards do orquestrador 8B | 22/22 em Windows PowerShell 5.1 | Não comprova execução completa do orquestrador nem suporte Linux/macOS/UNC |

O auditor valida formato, projetos/frameworks esperados, inventário contra o grafo restaurado e advisories, além dos exit codes. Relatórios `{}`, incompletos, duplicados, fonte indisponível ou falhas de restore/consulta não podem resultar em `completed=true`. NU1900–NU1905 não são suprimidos.

## Reprodução por evidências compostas

A [8B](etapa-8/entrega-8b-validacao.md) clonou o GitHub em diretório externo novo no commit **7f448b33**, gerou segredos/certificado próprios, usou banco vazio e recursos Docker exclusivos, executou as validações e manteve os resultados financeiros após reinicializações. O código publicado e seus scripts de instalação vieram do clone; o orquestrador era local na ocasião.

A primeira tentativa falhou no parsing do `.env` no PowerShell 5.1. A segunda concluiu as etapas principais, com **184 registros de subprocessos zero**, mas manteve **saída final 1 e `completed=false`** por remoção de um caminho de 262 caracteres no Windows. O helper corrigido foi testado isoladamente e removeu o **mesmo workspace real**; a limpeza Docker já estava comprovada. O complemento não altera o resumo original.

A auditoria aceitou a reprodução e a recuperação complementar porque as correções não mudaram os componentes responsáveis pelos resultados. Isso não equivale a afirmar uma execução integral do orquestrador final com saída zero. A publicação da 8B em **1a9eac0**, com CI #18 Success, encerrou a entrega; não substitui nem reescreve a evidência composta original.

## Desempenho: escopo efetivamente medido

A [análise da 7C](etapa-7/analise-de-consultas-e-indices.md) avaliou os oito recursos financeiros em duas bases sintéticas: **200 transações + 50 transferências** e **40000 + 10000**, distribuídas entre usuários/contas/categorias. Foram **16 cenários por escala, dois aquecimentos e cinco repetições**: 32 cenários, 160 amostras e 64 planos reais de replay diagnóstico.

| Exemplo de cenário | Mediana do store, 250 movimentos | Mediana do store, 50000 movimentos |
|---|---:|---:|
| statement-unfiltered | 6,524 ms | 23,211 ms |
| transactions-unfiltered | 5,518 ms | 16,986 ms |
| summary-unfiltered | 3,086 ms | 7,389 ms |
| by-category-unfiltered | 3,132 ms | 8,427 ms |

Tempos de store medidos com identidade SQL restrita incluem coordenação EF/conexão/transação/limpeza, **não latência HTTP/JWT**. Leituras lógicas, CPU e duração SQL vêm de replays diagnósticos separados; planos reais foram obtidos administrativamente com SQL/parâmetros sintéticos capturados. Não se misturam essas métricas.

Os índices existentes foram mantidos: não houve gargalo bloqueante demonstrado para os cenários medidos. Scans/sorts e possíveis melhorias de cobertura estão documentados, sem promessa de ganho A/B. As medições não representam teste de carga de usuários simultâneos, páginas profundas, I/O frio, capacidade máxima, throughput ou p95/p99. Não extrapole para produção.

## Rastreabilidade das evidências

Os diretórios `.local` são **locais e ignorados pelo Git**; não estarão presentes em um clone público. Documentos versionados registram resultados, método e limitações; a CI oferece evidência pública adicional. Nenhum log bruto/plano privado deve ser publicado automaticamente.

| Evidência | Referência local preservada | Registro versionado |
|---|---|---|
| Desempenho completo | `.local/7c-performance-results/20261127-012104-056-56f46de6` | [Análise 7C](etapa-7/analise-de-consultas-e-indices.md) |
| Suíte 900/900 da 8A | `.local/8a-docker-results/20261128-002919-177-53f26d` | [Validação 8A](etapa-8/entrega-8a-validacao.md) |
| Operação Docker 8A | `.local/8a-operational-results/20261128-005826-715-6ba5644d` | [Validação 8A](etapa-8/entrega-8a-validacao.md) |
| Auditoria NuGet anterior | `.local/8a-nuget-results/20261129-230655-526-0c48487a` | [Validação 8A](etapa-8/entrega-8a-validacao.md) |
| Reprodução 8B | `.local/8b-clean-clone-results/20261204-000503-620-39a22940800a` | [Validação 8B](etapa-8/entrega-8b-validacao.md) |
| Limpeza complementar | `.local/8b-cleanup-fix/recovery-summary.json` | [Validação 8B](etapa-8/entrega-8b-validacao.md) |

O clone arquivou sua própria suíte/auditoria em `clone-evidence` dentro do diretório da reprodução; são execuções novas, distintas da 8A original. Manifestos SHA-256 preservam a associação entre arquivos e evidências. Nenhuma dessas validações foi repetida para a entrega documental 8C.

## Histórico e evolução

O README anterior acumulava resultados intermediários. Os registros técnicos já estão preservados nas [Etapas 1](etapa-1/README.md), [2](etapa-2/validacao.md), [3](etapa-3/validacao.md), [4](etapa-4/README.md), [5](etapa-5/README.md), [6](etapa-6/README.md), [7](etapa-7/README.md) e [8](etapa-8/README.md). O [README integral da baseline](https://github.com/JoaoVDM/FinanceFlow/blob/1a9eac056f0ff4f1a2b56eea3ffcada4f6bb1b4f/README.md) permanece acessível no Git, inclusive comandos/avisos e estados superados. Não foram apagados ADRs, contratos originais ou falhas históricas nem duplicados todos os registros em outro arquivo.
