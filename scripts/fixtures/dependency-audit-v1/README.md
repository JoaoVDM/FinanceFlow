# Fixtures da regressão de integridade NuGet

Os quatro relatórios são da execução real `20261128-004426-299-7adc0079`, SDK10.0.404, `dotnet package list --output-version 1`. Somente os caminhos dos projetos foram tornados relativos à raiz para permitir replay em Windows e Linux. O worker os transforma em caminhos absolutos antes de entregar o JSON ao procedimento real. Não há tokens, senhas ou dados financeiros nestes metadados públicos de pacote.

`restored-graphs.json` guarda projeções dos grafos `project.assets.json` **v4** correspondentes: frameworks, identidades de bibliotecas e tipo package/project. São os campos que o validador usa para conferir completude do inventário, preservados independentemente das mutações dos relatórios nos testes. Essas projeções são dados de teste para o subprocesso restore simulado, não arquivos para alimentar um restore NuGet. Metadados de framework no fluxo real são avaliados pelo MSBuild, incluindo imports; não são derivados dos relatórios que serão validados.

`vulnerability-index.json` é o índice oficial registrado naquela execução. O replay não o baixa, não visita seus links e não representa uma consulta nova de vulnerabilidades. Os números/versões da fixture não são limites permanentes do procedimento: projetos vêm da solução e da ferramenta, frameworks do MSBuild e pacotes do grafo restaurado.

O teste injeta respostas somente nas fronteiras `dotnet`/`Invoke-WebRequest`, em processos filhos. Executa o script de auditoria e o validador reais, inclusive os códigos de saída, leitura dos arquivos, comparações e emissão do resumo. Advisories de teste usam example.invalid; não são declarações de que os pacotes da fixture têm vulnerabilidades reais.

```powershell
& C:\FinanceFlow\scripts\Test-DependencyAuditRegression.ps1
```

Para repetir o replay com os JSONs históricos completos, sem consulta externa:

```powershell
& C:\FinanceFlow\scripts\Test-DependencyAuditRegression.ps1 -ReferenceDirectory C:\FinanceFlow\.local\8a-nuget-results\20261128-004426-299-7adc0079
```

As fixtures devem ser atualizadas de forma explícita se os projetos/frameworks/grafos mudarem. Não há geração automática que possa ajustar os resultados esperados à implementação incorreta.
