# Demonstração financeira fictícia

[README](../README.md) · [Instalação](guia-de-instalacao.md) · [Referência da API](referencia-api.md)

Use um ambiente local destinado à demonstração, com API e SQL prontos, certificado próprio e dados exclusivamente fictícios. Este guia **não foi executado contra o ambiente persistente durante a 8C**. Os resultados esperados vêm do cenário já comprovado na reprodução da 8B.

## Sequência no Swagger

Abra `https://localhost:5443/swagger/index.html` em Development e siga a sequência. Use uma senha nova de 12–128 caracteres, sem reutilizar credenciais pessoais; não compartilhe tokens, senhas ou capturas do login.

| Etapa | Operação e dados |
|---|---|
| Cadastro/login | POST `/api/v1/auth/register` e `/api/v1/auth/login`; Authorize com o accessToken retornado |
| Conta A | POST `/api/v1/accounts`: name Conta A, type checking, currency BRL, openingBalance 5000, openingDate válida |
| Conta B | Mesma rota: Conta B, checking, BRL, 2000, mesma abertura |
| Categorias | POST `/api/v1/categories`: Salário/income, Academia/expense e Alimentação/expense |
| Receita | POST `/api/v1/transactions`: conta A, categoria Salário, income, 4500 |
| Despesas | Mesma rota: conta A, Academia/expense/150 e Alimentação/expense/350 |
| Transferência | POST `/api/v1/transfers`: origem A, destino B, amount 1000 |
| Consultas | Listagens, balance, statement, summary e by-category usando o mesmo período |

Todas as criações de conta/lançamento/transferência exigem `Idempotency-Key` própria, sem espaços. Mantenha a chave para repetir a mesma intenção após uma falha; não reutilize para outra operação. Datas não podem ser futuras nem anteriores à abertura. Para executar em qualquer dia, use **hoje financeiro em America/Sao_Paulo** como abertura, movimentação e período de um dia.

## Exemplo PowerShell 5.1 com TLS validado

Execute na raiz do clone. O exemplo usa `curl.exe --cacert` e envia senha, token e corpo por stdin, sem colocá-los em argumentos do processo ou imprimir respostas de login. A senha existe temporariamente na memória para montar o JSON; não execute sob transcrição/debug que capture dados privados.

```powershell
$ErrorActionPreference = 'Stop'
$baseUrl = 'https://localhost:5443'
$certificate = (Resolve-Path .local/certs/api.crt).Path
$previousEncoding = $OutputEncoding
$OutputEncoding = [Text.UTF8Encoding]::new($false)

function Quote-DemoValue([string]$Value) {
    return '"' + $Value.Replace('\', '\\').Replace('"', '\"').Replace("`r", '\r').Replace("`n", '\n') + '"'
}

function Invoke-Demo([string]$Method, [string]$Path, [int]$Expected,
    $Body = $null, [string]$Token = '', [string]$Key = '') {
    $config = @(
        ('url = ' + (Quote-DemoValue ($baseUrl + $Path))),
        ('request = ' + (Quote-DemoValue $Method)),
        'header = "Accept: application/json"'
    )
    if ($Token) { $config += 'header = ' + (Quote-DemoValue ('Authorization: Bearer ' + $Token)) }
    if ($Key) { $config += 'header = ' + (Quote-DemoValue ('Idempotency-Key: ' + $Key)) }
    if ($null -ne $Body) {
        $config += 'header = "Content-Type: application/json"'
        $config += 'data = ' + (Quote-DemoValue ($Body | ConvertTo-Json -Depth 8 -Compress))
    }
    $output = @(($config -join "`n") | & curl.exe --disable --config - --silent --show-error --cacert $certificate --proto '=https' --connect-timeout 5 --max-time 30 --write-out "`n%{http_code}")
    if ($LASTEXITCODE -ne 0) { throw 'Falha de transporte HTTPS; resposta omitida.' }
    $raw = $output -join "`n"
    $separator = $raw.LastIndexOf("`n")
    if ($separator -lt 0) { throw 'Resposta sem status HTTP.' }
    $status = [int]$raw.Substring($separator + 1)
    if ($status -ne $Expected) { throw "HTTP $status; esperado $Expected. Corpo omitido; interrompa e confira o estado antes de repetir." }
    if ($status -ne 204) { return ($raw.Substring(0, $separator) | ConvertFrom-Json) }
}

$securePassword = Read-Host 'Senha fictícia exclusiva, de 12 a 128 caracteres' -AsSecureString
$pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($securePassword)
try {
    $password = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
} finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
    $securePassword.Dispose()
}

try {
    # O inicializador e este exemplo são destinados ao Windows.
    $zone = [TimeZoneInfo]::FindSystemTimeZoneById('E. South America Standard Time')
    $date = [TimeZoneInfo]::ConvertTime([DateTimeOffset]::UtcNow, $zone).ToString('yyyy-MM-dd')
    $email = 'demo-' + [Guid]::NewGuid().ToString('N') + '@example.invalid'
    $null = Invoke-Demo POST '/api/v1/auth/register' 201 @{displayName='Demo FinanceFlow';email=$email;password=$password}
    $login = Invoke-Demo POST '/api/v1/auth/login' 200 @{email=$email;password=$password}
    $token = $login.accessToken
    $password = $null
    $login = $null
    $profile = Invoke-Demo GET '/api/v1/users/me' 200 -Token $token
    if ($profile.email -ne $email) { throw 'Identidade inesperada.' }

    # Uma chave fica guardada para cada intenção de criação.
    $keys = @{}
    foreach ($name in @('a','b','salary','gym','food','transfer')) {
        $keys[$name] = [Guid]::NewGuid().ToString('N')
    }
    $a = Invoke-Demo POST '/api/v1/accounts' 201 @{name='Conta A';type='checking';currency='BRL';openingBalance=[decimal]5000;openingDate=$date} -Token $token -Key $keys.a
    $b = Invoke-Demo POST '/api/v1/accounts' 201 @{name='Conta B';type='checking';currency='BRL';openingBalance=[decimal]2000;openingDate=$date} -Token $token -Key $keys.b
    $salary = Invoke-Demo POST '/api/v1/categories' 201 @{name='Salário';kind='income'} -Token $token
    $gym = Invoke-Demo POST '/api/v1/categories' 201 @{name='Academia';kind='expense'} -Token $token
    $food = Invoke-Demo POST '/api/v1/categories' 201 @{name='Alimentação';kind='expense'} -Token $token

    $null = Invoke-Demo POST '/api/v1/transactions' 201 @{accountId=$a.id;categoryId=$salary.id;kind='income';amount=[decimal]4500;occurredOn=$date} -Token $token -Key $keys.salary
    $null = Invoke-Demo POST '/api/v1/transactions' 201 @{accountId=$a.id;categoryId=$gym.id;kind='expense';amount=[decimal]150;occurredOn=$date} -Token $token -Key $keys.gym
    $null = Invoke-Demo POST '/api/v1/transactions' 201 @{accountId=$a.id;categoryId=$food.id;kind='expense';amount=[decimal]350;occurredOn=$date} -Token $token -Key $keys.food
    $transfer = Invoke-Demo POST '/api/v1/transfers' 201 @{sourceAccountId=$a.id;destinationAccountId=$b.id;amount=[decimal]1000;occurredOn=$date} -Token $token -Key $keys.transfer

    $period = 'from=' + $date + '&to=' + $date
    $summary = Invoke-Demo GET ('/api/v1/reports/summary?' + $period) 200 -Token $token
    $groups = @(Invoke-Demo GET ('/api/v1/reports/by-category?' + $period) 200 -Token $token)
    $balanceA = Invoke-Demo GET ('/api/v1/accounts/' + $a.id + '/balance?asOf=' + $date) 200 -Token $token
    $balanceB = Invoke-Demo GET ('/api/v1/accounts/' + $b.id + '/balance?asOf=' + $date) 200 -Token $token
    $statementA = Invoke-Demo GET ('/api/v1/accounts/' + $a.id + '/statement?' + $period + '&pageSize=100') 200 -Token $token
    $statementB = Invoke-Demo GET ('/api/v1/accounts/' + $b.id + '/statement?' + $period + '&pageSize=100') 200 -Token $token
    foreach ($resource in @('accounts','categories','transactions','transfers')) {
        $page = Invoke-Demo GET ('/api/v1/' + $resource + '?pageSize=100') 200 -Token $token
        [pscustomobject]@{resource=$resource;totalCount=$page.totalCount}
    }
    if ([decimal]$summary.income -ne 4500 -or [decimal]$summary.expense -ne 500 -or [decimal]$summary.result -ne 4000) { throw 'Resumo não reconciliado.' }
    if ([decimal]$balanceA.balance -ne 8000 -or [decimal]$balanceB.balance -ne 3000) { throw 'Saldos não reconciliados.' }
    if ([decimal]$statementA.closingBalance -ne 8000 -or [decimal]$statementB.closingBalance -ne 3000) { throw 'Extratos não reconciliados.' }
    $summary
    $groups | Select-Object name,kind,total
    [pscustomobject]@{balanceA=$balanceA.balance;balanceB=$balanceB.balance;sum=([decimal]$balanceA.balance+[decimal]$balanceB.balance)}
    $null = Invoke-Demo POST '/api/v1/auth/logout' 204 -Token $token
} finally {
    $password = $null
    $token = $null
    $login = $null
    $OutputEncoding = $previousEncoding
}
```

O exemplo cria um usuário fictício distinto em cada execução e conserva os dados no ambiente escolhido; não é rotina de limpeza. Em erro, interrompa e confira o estado/chave antes de repetir. Não execute o bloco inteiro novamente para tentar repetir uma única criação. Os scripts operacionais publicados oferecem validações mais abrangentes que este exemplo de uso.

## Resultados esperados

| Indicador | Resultado |
|---|---:|
| Contas / categorias / transações / transferências | 2 / 3 / 3 / 1 |
| Receitas | R$ 4.500,00 |
| Despesas | R$ 500,00 |
| Resultado | R$ 4.000,00 |
| Saldo da conta A | R$ 8.000,00 |
| Saldo da conta B | R$ 3.000,00 |
| Soma dos saldos | R$ 11.000,00 |

By-category retorna Alimentação/expense/350, Academia/expense/150 e Salário/income/4500, nessa ordem. Filtrando a conta A, os mesmos grupos; conta B, `[]`; `kind=expense`, somente as duas despesas. Summary da conta B retorna zeros: receber uma transferência não é receita.

Extrato A: receita +4500, despesas -150/-350, transferência -1000, fechamento 8000; B: transferência +1000, fechamento 3000. Movimentos do mesmo dia têm desempate por identidade, sem ordem de horário intradiário prometida. Os saldos iniciais entram na posição financeira, sem grupo de receita ou movimento fictício.

O patrimônio de 11000 é calculado **somando os dois saldos**, sem endpoint consolidado. Os 4000 representam fluxo do período. Compare requisições independentes somente sem escritas concorrentes.

## Explorações adicionais

Use os filtros da [referência](referencia-api.md) para comparar listas e relatórios. Para editar, obtenha o recurso individual e seu ETag e envie If-Match. Não adicione PUT de transferência: cancele com DELETE/If-Match e crie outra. Não execute alterações se quiser manter os totais de referência acima.

Uma demonstração de persistência pode repetir somente as consultas após reiniciar a API e após `docker compose down`/`up` **sem remover o volume**. A evidência histórica já comprova essas três fases; não foram repetidas na entrega documental. [Reprodução 8B e limpeza complementar](etapa-8/entrega-8b-validacao.md).
