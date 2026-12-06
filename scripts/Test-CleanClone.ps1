# Development orchestrator: the application and installation scripts come from GitHub.
# Windows PowerShell 5.1. Never operates the original Compose project or its secrets.
param(
    [ValidatePattern('^[0-9a-f]{40}$')]
    [string]$ExpectedCommit = '7f448b33aef7a1dd4dc0c5fb794537b5f370ffd2',
    [string]$CloneParent = [IO.Path]::GetTempPath(),
    [switch]$SelfTest
)
$ErrorActionPreference = 'Stop'
$originRoot = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$encoding = [Text.UTF8Encoding]::new($false)

function Require-8B([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw "8B: $Message" }
}
function Assert-CloneLocation([string]$Path, [string]$Original) {
    $target = [IO.Path]::GetFullPath($Path).TrimEnd('\', '/')
    $originalPath = [IO.Path]::GetFullPath($Original).TrimEnd('\', '/')
    $separator = [IO.Path]::DirectorySeparatorChar
    Require-8B ($target -ne $originalPath -and
        -not $target.StartsWith($originalPath + $separator, [StringComparison]::OrdinalIgnoreCase) -and
        -not $originalPath.StartsWith($target + $separator, [StringComparison]::OrdinalIgnoreCase)) 'Clone must be outside and must not contain the original working tree.'
    Require-8B (-not (Test-Path -LiteralPath $target)) 'Execution directory already exists; it will not be reused.'
}
function Assert-OwnedDirectory([string]$Path, [string]$ExpectedPath, [string]$Owner) {
    $absolute = [IO.Path]::GetFullPath($Path).TrimEnd('\', '/')
    Require-8B ($absolute -eq [IO.Path]::GetFullPath($ExpectedPath).TrimEnd('\', '/')) 'Cleanup path differs from the owned execution directory.'
    Require-8B ((Split-Path $absolute -Leaf) -eq ('financeflow-8b-' + $Owner)) 'Cleanup directory name does not identify this execution.'
    $marker = Join-Path $absolute '.financeflow-8b-owner'
    Require-8B ((Test-Path -LiteralPath $marker -PathType Leaf) -and [IO.File]::ReadAllText($marker).Trim() -ceq $Owner) 'Cleanup ownership marker is missing or invalid.'
    $reparse = @((Get-Item -LiteralPath $absolute -Force); Get-ChildItem -LiteralPath $absolute -Force -Recurse) |
        Where-Object { ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0 }
    Require-8B (@($reparse).Count -eq 0) 'Refusing recursive cleanup across reparse points; inspect the owned directory manually.'
}
function Remove-OwnedDirectory([string]$Path, [string]$ExpectedPath, [string]$Owner) {
    Assert-OwnedDirectory $Path $ExpectedPath $Owner
    $absolute = [IO.Path]::GetFullPath($Path).TrimEnd('\', '/')
    $deletionPath = $absolute
    if ([IO.Path]::DirectorySeparatorChar -eq '\') {
        # PS5.1 Remove-Item needs an extended-length path for restored NuGet files.
        $deletionPath = if ($absolute.StartsWith('\\')) { '\\?\UNC\' + $absolute.Substring(2) } else { '\\?\' + $absolute }
    }
    Remove-Item -LiteralPath $deletionPath -Recurse -Force -ErrorAction Stop
    Require-8B (-not (Test-Path -LiteralPath $absolute)) 'Owned workspace remains after cleanup.'
}
function Assert-OwnedLabels($Labels, [string]$Owner, [string]$Project = '') {
    Require-8B ($null -ne $Labels -and $Labels.'com.financeflow.clean-clone-run' -ceq $Owner) 'Docker resource ownership cannot be established; resource preserved.'
    if ($Project) { Require-8B ($Labels.'com.docker.compose.project' -ceq $Project) 'Compose project label differs; resource preserved.' }
}
function Set-8BProperty($Object, [string]$Name, $Value) {
    $Object | Add-Member -MemberType NoteProperty -Name $Name -Value $Value -Force
}
function Read-8BEnvironmentFile([string]$Path) {
    $values = @{}
    foreach ($line in [IO.File]::ReadAllLines($Path)) {
        # PowerShell splitting avoids ambiguous String.Split overloads on PS5.1.
        # Limit to two fields: Base64 padding and other '=' characters belong to the value.
        $parts = $line -split '=', 2
        if ($parts.Count -eq 2) { $values.Add($parts[0], $parts[1]) }
    }
    return $values
}
function Set-IsolatedCompose($Config, [string]$Clone, [string]$Project, [string]$Image, [int]$ApiPort, [int]$SqlPort, [string]$Owner) {
    Set-8BProperty $Config 'name' $Project
    $Config.PSObject.Properties.Remove('x-api-image')
    foreach ($name in @('api', 'provision', 'migrations', 'sqlserver')) {
        $service = $Config.services.PSObject.Properties[$name].Value
        Require-8B ($null -ne $service) "Required Compose service $name is missing."
        $labels = if ($service.labels) { $service.labels } else { [pscustomobject]@{} }
        Set-8BProperty $labels 'com.financeflow.clean-clone-run' $Owner
        Set-8BProperty $service 'labels' $labels
        if ($name -ne 'sqlserver') {
            Set-8BProperty $service 'image' $Image
            Require-8B ($service.build.context -eq $Clone) 'Build context must be the actual clone.'
            $buildLabels = [pscustomobject]@{ 'com.financeflow.clean-clone-run' = $Owner }
            Set-8BProperty $service.build 'labels' $buildLabels
        }
    }
    # Replace entire arrays. No YAML merge can retain 5443 or 14333.
    Set-8BProperty $Config.services.api 'ports' @([pscustomobject]@{ target = 8443; published = [string]$ApiPort; host_ip = '127.0.0.1'; protocol = 'tcp' })
    Set-8BProperty $Config.services.sqlserver 'ports' @([pscustomobject]@{ target = 1433; published = [string]$SqlPort; host_ip = '127.0.0.1'; protocol = 'tcp' })
    foreach ($entry in @($Config.networks.default, $Config.volumes.'sql-data')) {
        Require-8B ($null -ne $entry -and -not $entry.external) 'External or missing Compose storage/network is not supported.'
        Set-8BProperty $entry 'labels' ([pscustomobject]@{ 'com.financeflow.clean-clone-run' = $Owner })
    }
    Set-8BProperty $Config.networks.default 'name' ($Project + '-network')
    Set-8BProperty $Config.volumes.'sql-data' 'name' ($Project + '-data')
    return $Config
}
function Assert-IsolatedCompose($Config, [string]$Clone, [string]$Project, [string]$Image, [int]$ApiPort, [int]$SqlPort, [string]$Owner) {
    Require-8B ($Project.StartsWith('financeflow-8b-') -and $Config.name -ceq $Project -and $Image.StartsWith('financeflow-api:8b-')) 'Unsafe project or image identity.'
    Require-8B ($ApiPort -ne $SqlPort -and $ApiPort -notin @(5443, 14333) -and $SqlPort -notin @(5443, 14333)) 'Original or duplicate host port selected.'
    Require-8B (@($Config.services.PSObject.Properties).Count -eq 4) 'Unexpected Compose services.'
    foreach ($name in @('api', 'provision', 'migrations', 'sqlserver')) {
        $service = $Config.services.PSObject.Properties[$name].Value
        Assert-OwnedLabels $service.labels $Owner
        Require-8B (-not $service.container_name -and -not $service.network_mode) 'Explicit container name or host/shared network is forbidden.'
        Require-8B (@($service.networks.PSObject.Properties.Name).Count -eq 1 -and 'default' -in $service.networks.PSObject.Properties.Name) 'Service must use only the isolated default network.'
        if ($name -ne 'sqlserver') { Require-8B ($service.image -ceq $Image -and $service.build.context -eq $Clone) 'Unexpected image or build context.' }
        if ($name -in @('provision', 'migrations')) { Require-8B (@($service.ports | Where-Object {$null -ne $_}).Count -eq 0) 'Tools must not publish host ports.' }
    }
    foreach ($pair in @(@('api', 8443, $ApiPort), @('sqlserver', 1433, $SqlPort))) {
        $ports = @($Config.services.PSObject.Properties[$pair[0]].Value.ports)
        Require-8B ($ports.Count -eq 1 -and $ports[0].host_ip -ceq '127.0.0.1' -and [int]$ports[0].target -eq $pair[1] -and [int]$ports[0].published -eq $pair[2]) 'Effective port mapping is not the isolated loopback mapping.'
    }
    Require-8B (@($Config.networks.PSObject.Properties).Count -eq 1 -and -not $Config.networks.default.external -and $Config.networks.default.name -ceq ($Project + '-network')) 'Unexpected network.'
    Require-8B (@($Config.volumes.PSObject.Properties).Count -eq 1 -and -not $Config.volumes.'sql-data'.external -and $Config.volumes.'sql-data'.name -ceq ($Project + '-data')) 'Unexpected volume.'
    Assert-OwnedLabels $Config.networks.default.labels $Owner
    Assert-OwnedLabels $Config.volumes.'sql-data'.labels $Owner
    $mount = @($Config.services.api.volumes)
    Require-8B ($mount.Count -eq 1 -and $mount[0].type -eq 'bind' -and $mount[0].read_only -and $mount[0].source -eq (Join-Path $Clone '.local/certs') -and $mount[0].target -eq '/https') 'Certificate mount must come only from the clone, read-only.'
    $dataMount = @($Config.services.sqlserver.volumes)
    Require-8B ($dataMount.Count -eq 1 -and $dataMount[0].type -eq 'volume' -and $dataMount[0].source -eq 'sql-data' -and $dataMount[0].target -eq '/var/opt/mssql') 'Unexpected SQL storage mount.'
}
function Invoke-8BNative([string]$Stage, [string]$Command, [string[]]$Arguments, [switch]$PrivateOutput) {
    $script:currentStage = $Stage
    Write-Host "8B: $Stage"
    $previous = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $lines = @(& $Command @Arguments 2>&1)
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous }
    Require-8B ($null -ne $code) "No subprocess exit code for $Stage."
    [IO.File]::WriteAllText((Join-Path $results ($Stage + '.exitcode')), [string]$code, $encoding)
    $text = ($lines | ForEach-Object { $_.ToString() }) -join "`n"
    $log = if ($PrivateOutput) { 'Private output withheld; only validation results are recorded.' } else { $text }
    [IO.File]::WriteAllText((Join-Path $results ($Stage + '.log')), $log, $encoding)
    $stages.Add([pscustomobject]@{ stage = $Stage; exitCode = $code })
    Require-8B ($code -eq 0) "Stage $Stage failed, exit $code; inspect its log."
    return [pscustomobject]@{ Code = $code; Text = $text }
}
function Invoke-8BCompose([string]$Stage, [string[]]$Arguments) {
    return Invoke-8BNative $Stage 'docker' ($composeArguments + $Arguments)
}
function Test-8BResourcePresent([string]$Stage, [string]$Kind, [string]$Name) {
    # A successful list with no exact match proves absence; inspect exit 1 alone does not.
    $arguments = if($Kind -eq 'image') {@('image','ls','--filter',('reference='+$Name),'--format','{{.Repository}}:{{.Tag}}')}
        else {@($Kind,'ls','--filter',('name='+$Name),'--format','{{.Name}}')}
    $listed = (Invoke-8BNative $Stage 'docker' $arguments).Text -split '\r?\n'
    return @($listed | Where-Object {$_ -ceq $Name}).Count -gt 0
}
function Get-Free8BPort {
    $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
    try { $listener.Start(); return $listener.LocalEndpoint.Port } finally { $listener.Stop() }
}
function Wait-8BHealthy([string]$Service, [string]$Stage) {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    $attempt = 0
    do {
        $attempt++
        $id = (Invoke-8BCompose ($Stage + '-' + $attempt + '-id') @('ps', '-q', $Service)).Text.Trim()
        if ($id) {
            $labels = (Invoke-8BNative ($Stage + '-' + $attempt + '-owner') 'docker' @('inspect','--format','{{json .Config.Labels}}',$id)).Text | ConvertFrom-Json
            Assert-OwnedLabels $labels $runId $project
            $health = (Invoke-8BNative ($Stage + '-' + $attempt + '-poll') 'docker' @('inspect', '--format', '{{.State.Health.Status}}', $id)).Text.Trim()
            if ($health -eq 'healthy') { return $id }
        }
        Start-Sleep -Seconds 2
    } while ($watch.Elapsed.TotalSeconds -lt 240)
    throw "8B: $Service did not become healthy within 240 seconds."
}
function Invoke-8BSql([string]$Stage, [string]$Query) {
    # Password stays in the container environment; no password in argv, input SQL or logs.
    $shell = 'export SQLCMDPASSWORD=$MSSQL_SA_PASSWORD; exec /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -b -h -1 -W'
    $previous = $ErrorActionPreference
    try { $ErrorActionPreference = 'Continue'; $output = @($Query | & docker exec -i $sqlId sh -c $shell 2>&1); $code = $LASTEXITCODE }
    finally { $ErrorActionPreference = $previous }
    [IO.File]::WriteAllText((Join-Path $results ($Stage + '.exitcode')), [string]$code, $encoding)
    [IO.File]::WriteAllText((Join-Path $results ($Stage + '.log')), (($output | ForEach-Object {$_.ToString()}) -join "`n"), $encoding)
    $stages.Add([pscustomobject]@{stage=$Stage;exitCode=$code})
    Require-8B ($code -eq 0) "SQL assertion $Stage failed; no financial success can be inferred."
}
function Quote-8BCurl([string]$Value) {
    return '"' + $Value.Replace('\', '\\').Replace('"', '\"').Replace("`r", '\r').Replace("`n", '\n') + '"'
}
function Send-8BApi([string]$Method, [string]$Path, [int]$Expected, $Body = $null, [string]$Token = '', [string]$Key = '') {
    $config = @(('url = ' + (Quote-8BCurl ($baseUrl + $Path))), ('request = ' + (Quote-8BCurl $Method)), 'header = "Accept: application/json"')
    if ($Token) { $config += 'header = ' + (Quote-8BCurl ('Authorization: Bearer ' + $Token)) }
    if ($Key) { $config += 'header = ' + (Quote-8BCurl ('Idempotency-Key: ' + $Key)) }
    if ($null -ne $Body) { $config += 'header = "Content-Type: application/json"'; $config += 'data = ' + (Quote-8BCurl ($Body | ConvertTo-Json -Compress -Depth 10)) }
    $previous = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $output = @(($config -join "`n") | & curl.exe --disable --config - --silent --show-error --cacert $certificatePath --proto '=https' --connect-timeout 5 --max-time 30 --write-out "`n%{http_code}")
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous }
    Require-8B ($code -eq 0) "TLS transport failed for $Method $Path; response withheld."
    $raw = $output -join "`n"
    $separator = $raw.LastIndexOf("`n")
    Require-8B ($separator -ge 0) 'Missing curl status trailer.'
    $status = [int]$raw.Substring($separator + 1)
    Require-8B ($status -eq $Expected) "$Method $Path expected $Expected, received $status; response withheld."
    Add-Content -LiteralPath (Join-Path $results 'https-checks.log') -Value "$Method $Path -> $status"
    $bodyText = $raw.Substring(0, $separator)
    if ($bodyText -and $Expected -ne 204) { return ConvertFrom-Json -InputObject $bodyText }
}
function Assert-8BMoney($Actual, [decimal]$Expected, [string]$Label) {
    Require-8B ($null -ne $Actual -and [decimal]$Actual -eq $Expected) "Financial assertion failed: $Label."
}
function Check-8BFinance([string]$Label) {
    $aBalance = Send-8BApi GET ('/api/v1/accounts/' + $accountA.id + '/balance?asOf=' + $date) 200 -Token $token
    $bBalance = Send-8BApi GET ('/api/v1/accounts/' + $accountB.id + '/balance?asOf=' + $date) 200 -Token $token
    Assert-8BMoney $aBalance.balance 8000 'A balance'
    Assert-8BMoney $bBalance.balance 3000 'B balance'
    Assert-8BMoney ([decimal]$aBalance.balance + [decimal]$bBalance.balance) 11000 'consolidated balances'
    $period = 'from=' + $date + '&to=' + $date
    $summary = Send-8BApi GET ('/api/v1/reports/summary?' + $period) 200 -Token $token
    Assert-8BMoney $summary.income 4500 'income'
    Assert-8BMoney $summary.expense 500 'expense'
    Assert-8BMoney $summary.result 4000 'result, excluding opening balances and transfers'
    $groups = @(Send-8BApi GET ('/api/v1/reports/by-category?' + $period) 200 -Token $token)
    if ($groups.Count -eq 1 -and $groups[0] -is [Array]) { $groups = $groups[0] }
    Require-8B ($groups.Count -eq 3) 'Expected exactly three category groups.'
    foreach ($pair in @(@($salary.id, 4500, 'income'), @($gym.id, 150, 'expense'), @($food.id, 350, 'expense'))) {
        $group = @($groups | Where-Object {$_.categoryId -eq $pair[0]})
        Require-8B ($group.Count -eq 1) 'Expected category identity is missing or duplicated.'
        Assert-8BMoney $group[0].total $pair[1] 'category total'
        Require-8B ($group[0].kind -eq $pair[2]) 'Category kind differs from the original transaction.'
    }
    foreach ($pair in @(@($accountA.id, 5000, 8000, 4500, 500, 0, 1000, 4), @($accountB.id, 2000, 3000, 0, 0, 1000, 0, 1))) {
        $statement = Send-8BApi GET ('/api/v1/accounts/' + $pair[0] + '/statement?' + $period + '&pageSize=1') 200 -Token $token
        foreach ($field in @(@('openingBalance',1), @('closingBalance',2), @('income',3), @('expense',4), @('transferIn',5), @('transferOut',6))) {
            Assert-8BMoney $statement.PSObject.Properties[$field[0]].Value $pair[$field[1]] ('statement ' + $field[0])
        }
        Require-8B ($statement.totalCount -eq $pair[7] -and @($statement.items).Count -eq 1) 'Statement totals must be independent of the single-item page.'
        $full = Send-8BApi GET ('/api/v1/accounts/' + $pair[0] + '/statement?' + $period + '&pageSize=100') 200 -Token $token
        Require-8B (@($full.items).Count -eq $pair[7]) 'Complete statement movement count differs.'
        $movement = @($full.items | Where-Object {$_.operationId -eq $transfer.id})
        Require-8B ($movement.Count -eq 1 -and $movement[0].operationType -eq 'transfer' -and $null -eq $movement[0].categoryId) 'Statement must reference the original transfer without a category.'
        $isSource = $pair[0] -eq $accountA.id
        $expectedNature = if($isSource) {'transferOut'} else {'transferIn'}
        $counterparty = if($isSource) {$accountB.id} else {$accountA.id}
        $signedAmount = if($isSource) {-1000} else {1000}
        Require-8B ($movement[0].nature -eq $expectedNature -and $movement[0].counterpartyAccountId -eq $counterparty) 'Transfer direction or counterparty is incorrect.'
        Assert-8BMoney $movement[0].amount $signedAmount 'signed transfer projection'
        $filtered = Send-8BApi GET ('/api/v1/reports/summary?' + $period + '&accountId=' + $pair[0]) 200 -Token $token
        Assert-8BMoney $filtered.income $pair[3] 'filtered income'
        Assert-8BMoney $filtered.expense $pair[4] 'filtered expense'
    }
    foreach ($pair in @(@('accounts',2), @('categories',3), @('transactions',3), @('transfers',1))) {
        $page = Send-8BApi GET ('/api/v1/' + $pair[0] + '?pageSize=100') 200 -Token $token
        Require-8B ($page.totalCount -eq $pair[1] -and @($page.items).Count -eq $pair[1]) ('Unexpected owner-scoped list: ' + $pair[0])
    }
    # Only independently expected public synthetic totals are persisted, never tokens/bodies.
    [pscustomobject]@{verified=$true;date=$date;income=4500;expense=500;result=4000;balanceA=8000;balanceB=3000;consolidated=11000;categories=@(4500,150,350)} |
        ConvertTo-Json -Depth 4 | Set-Content (Join-Path $results ($Label + '.json')) -Encoding UTF8
}

function Assert-8BComposeOwners {
    $ids = (Invoke-8BNative 'owned-containers' 'docker' @('ps', '-aq', '--filter', ('label=com.docker.compose.project=' + $project))).Text -split '\r?\n' | Where-Object {$_}
    foreach ($id in $ids) {
        $labels = (Invoke-8BNative ('owner-' + $id) 'docker' @('inspect', '--format', '{{json .Config.Labels}}', $id)).Text | ConvertFrom-Json
        Assert-OwnedLabels $labels $runId $project
    }
    foreach ($pair in @(@('network', $network), @('volume', $volume))) {
        if(Test-8BResourcePresent ('owner-presence-'+$pair[0]) $pair[0] $pair[1]) {
            $inspection = Invoke-8BNative ('owner-' + $pair[0]) 'docker' @($pair[0], 'inspect', '--format', '{{json .Labels}}', $pair[1])
            Assert-OwnedLabels ($inspection.Text | ConvertFrom-Json) $runId $project
        }
    }
}
function Remove-8BDockerResources {
    # Never use down -v, prune, a global pool/list or identifiers from the original project.
    Assert-8BComposeOwners
    $ids = (Invoke-8BNative 'cleanup-list' 'docker' @('ps', '-aq', '--filter', ('label=com.docker.compose.project=' + $project))).Text -split '\r?\n' | Where-Object {$_}
    foreach ($id in $ids) {
        $labels = (Invoke-8BNative ('cleanup-owner-' + $id) 'docker' @('inspect', '--format', '{{json .Config.Labels}}', $id)).Text | ConvertFrom-Json
        Assert-OwnedLabels $labels $runId $project
        $null = Invoke-8BNative ('cleanup-container-' + $id) 'docker' @('rm', '--force', $id)
    }
    foreach ($pair in @(@('network', $network), @('volume', $volume))) {
        if(Test-8BResourcePresent ('cleanup-presence-'+$pair[0]) $pair[0] $pair[1]) {
            $inspection = Invoke-8BNative ('cleanup-inspect-' + $pair[0]) 'docker' @($pair[0], 'inspect', '--format', '{{json .Labels}}', $pair[1])
            Assert-OwnedLabels ($inspection.Text | ConvertFrom-Json) $runId $project
            $null = Invoke-8BNative ('cleanup-' + $pair[0]) 'docker' @($pair[0], 'rm', $pair[1])
        }
        Require-8B (-not (Test-8BResourcePresent ('cleanup-absent-'+$pair[0]) $pair[0] $pair[1])) 'Disposable network/volume is still present.'
    }
    if(Test-8BResourcePresent 'cleanup-presence-image' 'image' $image) {
        $inspection = Invoke-8BNative 'cleanup-inspect-image' 'docker' @('image', 'inspect', '--format', '{{json .Config.Labels}}', $image)
        Assert-OwnedLabels ($inspection.Text | ConvertFrom-Json) $runId
        $null = Invoke-8BNative 'cleanup-image' 'docker' @('image', 'rm', $image)
    }
    Require-8B (-not (Test-8BResourcePresent 'cleanup-absent-image' 'image' $image)) 'Disposable image is still present.'
    $left = (Invoke-8BNative 'cleanup-container-absence' 'docker' @('ps', '-aq', '--filter', ('label=com.docker.compose.project=' + $project))).Text.Trim()
    Require-8B (-not $left) 'Disposable containers are still present.'
}

if ($SelfTest) {
    # Offline checks exercise the real isolation guards, not Docker or application tests.
    $owner = [Guid]::NewGuid().ToString('N')
    $cloneFixture = Join-Path $originRoot '.local/8b-fixture/source'
    $fixture = @'
{"name":"financeflow","services":{"api":{"image":"financeflow-api:local","build":{},"ports":[{"published":"5443"}],"networks":{"default":null},"volumes":[]},"provision":{"image":"financeflow-api:local","build":{},"networks":{"default":null}},"migrations":{"image":"financeflow-api:local","build":{},"networks":{"default":null}},"sqlserver":{"ports":[{"published":"14333"}],"networks":{"default":null},"volumes":[{"type":"volume","source":"sql-data","target":"/var/opt/mssql"}]}},"networks":{"default":{"name":"financeflow_default"}},"volumes":{"sql-data":{"name":"financeflow_sql-data"}}}
'@ | ConvertFrom-Json
    foreach ($name in @('api','provision','migrations')) { Set-8BProperty $fixture.services.PSObject.Properties[$name].Value.build 'context' $cloneFixture }
    $fixture.services.api.volumes = @([pscustomobject]@{type='bind';source=(Join-Path $cloneFixture '.local/certs');target='/https';read_only=$true})
    $fixture = Set-IsolatedCompose $fixture $cloneFixture ('financeflow-8b-' + $owner) ('financeflow-api:8b-' + $owner) 55001 55002 $owner
    $argsFixture = @($fixture,$cloneFixture,('financeflow-8b-' + $owner),('financeflow-api:8b-' + $owner),55001,55002,$owner)
    Assert-IsolatedCompose @argsFixture
    $checks = 1
    function Must-Reject8B([scriptblock]$Action) {
        $rejected = $false
        try { & $Action } catch { $rejected = $true }
        Require-8B $rejected 'Offline safety regression unexpectedly accepted an unsafe input.'
    }
    Must-Reject8B { Assert-CloneLocation $originRoot $originRoot }; $checks++
    Must-Reject8B { Assert-CloneLocation (Join-Path $originRoot 'nested') $originRoot }; $checks++
    Must-Reject8B { Assert-CloneLocation (Split-Path $originRoot) $originRoot }; $checks++
    Must-Reject8B { Assert-OwnedLabels ([pscustomobject]@{'com.financeflow.clean-clone-run'='other'}) $owner }; $checks++
    Must-Reject8B { Assert-OwnedLabels ([pscustomobject]@{'com.financeflow.clean-clone-run'=$owner;'com.docker.compose.project'='financeflow'}) $owner ('financeflow-8b-' + $owner) }; $checks++
    $fixture.services.api.ports += [pscustomobject]@{target=8443;published='5443';host_ip='127.0.0.1'}
    Must-Reject8B { Assert-IsolatedCompose @argsFixture }; $checks++
    $fixture.services.api.ports = @($fixture.services.api.ports[0])
    $fixture.services.api.ports[0].host_ip = '0.0.0.0'
    Must-Reject8B { Assert-IsolatedCompose @argsFixture }; $checks++
    $fixture.services.api.ports[0].host_ip = '127.0.0.1'
    $fixture.services.api.image = 'financeflow-api:local'
    Must-Reject8B { Assert-IsolatedCompose @argsFixture }; $checks++
    $fixture.services.api.image = 'financeflow-api:8b-' + $owner
    $fixture.volumes.'sql-data'.name = 'financeflow_sql-data'
    Must-Reject8B { Assert-IsolatedCompose @argsFixture }; $checks++
    $fixture.volumes.'sql-data'.name = 'financeflow-8b-' + $owner + '-data'
    Set-8BProperty $fixture.volumes.'sql-data' 'external' $true
    Must-Reject8B { Assert-IsolatedCompose @argsFixture }; $checks++
    $selfTestRoot = Join-Path $originRoot ('.local/8b-self-tests/financeflow-8b-' + $owner)
    $null = New-Item -ItemType Directory -Path $selfTestRoot
    [IO.File]::WriteAllText((Join-Path $selfTestRoot '.financeflow-8b-owner'), $owner, $encoding)
    try {
        Assert-OwnedDirectory $selfTestRoot $selfTestRoot $owner; $checks++
        Must-Reject8B { Assert-OwnedDirectory $selfTestRoot $originRoot $owner }; $checks++
        Must-Reject8B { Assert-OwnedDirectory $selfTestRoot $selfTestRoot 'different-owner' }; $checks++
        $syntheticEnvironment = Join-Path $selfTestRoot 'synthetic.env'
        [IO.File]::WriteAllLines($syntheticEnvironment, @('MSSQL_SA_PASSWORD=synthetic-sa=padding!', 'MIGRATION_DB_PASSWORD=synthetic-migration', 'API_DB_PASSWORD=synthetic-api', 'JWT_SIGNING_KEY_BASE64=QUJDRA==', 'HTTPS_CERTIFICATE_PASSWORD=synthetic-cert=padding=='), $encoding)
        $parsed = Read-8BEnvironmentFile $syntheticEnvironment
        Require-8B ($parsed.Count -eq 5 -and $parsed.MSSQL_SA_PASSWORD -ceq 'synthetic-sa=padding!' -and $parsed.JWT_SIGNING_KEY_BASE64 -ceq 'QUJDRA==' -and $parsed.HTTPS_CERTIFICATE_PASSWORD -ceq 'synthetic-cert=padding==') 'Environment parsing must preserve the complete value after the first equals sign.'
        $checks++
        [IO.File]::WriteAllLines($syntheticEnvironment, @('API_DB_PASSWORD=synthetic-first', 'API_DB_PASSWORD=synthetic-second'), $encoding)
        Must-Reject8B { Read-8BEnvironmentFile $syntheticEnvironment }; $checks++
        Must-Reject8B { Remove-OwnedDirectory $selfTestRoot $originRoot $owner }
        Require-8B (Test-Path -LiteralPath $syntheticEnvironment) 'Rejected cleanup must preserve the unrelated target.'
        $checks++
        $results = $selfTestRoot
        $baseUrl = 'https://localhost:55001'
        $certificatePath = Join-Path $selfTestRoot 'synthetic-public.crt'
        function curl.exe {
            $script:lastCurlInput = $input -join "`n"
            $script:lastCurlArgs = @($args)
            $global:LASTEXITCODE = 0
            '{"verified":true}'
            '200'
        }
        $response = Send-8BApi POST '/api/synthetic' 200 @{description='synthetic-only'} 'synthetic-bearer' 'synthetic-key'
        Require-8B ($response.verified -and $lastCurlInput -match '(?m)^url = "https://localhost:55001/api/synthetic"$' -and $lastCurlInput -match '(?m)^request = "POST"$') 'Curl configuration lines were not kept separate.'
        $checks++
        Require-8B ($lastCurlInput -match 'Authorization: Bearer synthetic-bearer' -and 'synthetic-bearer' -notin $lastCurlArgs -and '--cacert' -in $lastCurlArgs -and '--insecure' -notin $lastCurlArgs -and '-k' -notin $lastCurlArgs) 'TLS verification or stdin-only credentials changed.'
        $checks++
        Must-Reject8B { Send-8BApi GET '/api/synthetic' 201 }; $checks++
        $longParent = Join-Path $selfTestRoot ('a' * 70)
        $null = [IO.Directory]::CreateDirectory($longParent)
        $leafLength = 262 - $longParent.Length - 1
        Require-8B ($leafLength -gt 4) 'Synthetic long-path fixture root is unexpectedly long.'
        $longFile = Join-Path $longParent (('b' * ($leafLength - 4)) + '.txt')
        [IO.File]::WriteAllText(('\\?\' + $longFile), 'synthetic-only')
        [IO.File]::SetAttributes(('\\?\' + $longFile), [IO.FileAttributes]::ReadOnly)
        Require-8B ($longFile.Length -eq 262 -and [IO.File]::Exists('\\?\' + $longFile)) 'Long-path regression fixture was not created.'
    } finally {
        Remove-OwnedDirectory $selfTestRoot $selfTestRoot $owner
    }
    Require-8B (-not (Test-Path -LiteralPath $selfTestRoot)) 'Synthetic owned-directory cleanup failed.'
    $checks++
    # Includes actual removal of the read-only file whose ordinary path exceeds MAX_PATH.
    $checks++
    Write-Output "8B offline isolation guards: $checks/$checks. No clean-clone reproduction was executed."
    exit 0
}

$runId = (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 12)
$project = 'financeflow-8b-' + $runId.ToLowerInvariant()
$image = 'financeflow-api:8b-' + $runId.ToLowerInvariant()
$network = $project + '-network'
$volume = $project + '-data'
$results = Join-Path $originRoot ('.local/8b-clean-clone-results/' + $runId)
$work = [IO.Path]::GetFullPath((Join-Path $CloneParent ('financeflow-8b-' + $runId)))
$clone = Join-Path $work 'source'
$workspaceCreated = $false
$dockerTouched = $false
$currentStage = 'initialization'
$stages = [Collections.Generic.List[object]]::new()
$facts = [ordered]@{clone=$false;configuration=$false;restore=$false;build=$false;suite=$false;queryAnalysis=$false;regression=$false;audit=$false;image=$false;database=$false;https=$false;finance=$false;persistence=$false;cleanup=$false}
$exitCode = 1
$failure = $null
$savedEnvironment = @{}
$previousEncoding = $OutputEncoding
$locationPushed = $false
$null = New-Item -ItemType Directory -Path $results
try {
    Assert-CloneLocation $work $originRoot
    $null = Get-Command git,docker,dotnet,curl.exe -ErrorAction Stop
    Require-8B ($env:OS -eq 'Windows_NT') 'The published initializer requires Windows; use Windows PowerShell 5.1.'
    foreach ($item in Get-ChildItem Env:) {
        if ($item.Name -match '^(COMPOSE_|ASPNETCORE_|DOTNET_ENVIRONMENT$|Jwt__|Database__|Migration__|Provisioning__|MSSQL_SA_PASSWORD$|MIGRATION_DB_PASSWORD$|API_DB_PASSWORD$|JWT_SIGNING_KEY_BASE64$|HTTPS_CERTIFICATE_PASSWORD$|NUGET_PACKAGES$|GIT_TERMINAL_PROMPT$)') {
            $savedEnvironment[$item.Name] = $item.Value
            [Environment]::SetEnvironmentVariable($item.Name, $null, 'Process')
        }
    }
    if (-not $savedEnvironment.ContainsKey('GIT_TERMINAL_PROMPT')) { $savedEnvironment['GIT_TERMINAL_PROMPT'] = $null }
    $env:GIT_TERMINAL_PROMPT = '0'
    $savedEnvironment['MSBUILDDISABLENODEREUSE'] = [Environment]::GetEnvironmentVariable('MSBUILDDISABLENODEREUSE','Process')
    $env:MSBUILDDISABLENODEREUSE = '1'
    $OutputEncoding = $encoding
    $null = New-Item -ItemType Directory -Path $work
    $workspaceCreated = $true
    [IO.File]::WriteAllText((Join-Path $work '.financeflow-8b-owner'), $runId, $encoding)
    $null = Invoke-8BNative 'git-clone' 'git' @('clone', '--no-checkout', '--origin', 'origin', 'https://github.com/JoaoVDM/FinanceFlow.git', $clone)
    $null = Invoke-8BNative 'git-checkout' 'git' @('-C', $clone, 'checkout', '--detach', $ExpectedCommit)
    $actualHead = (Invoke-8BNative 'git-head' 'git' @('-C', $clone, 'rev-parse', 'HEAD')).Text.Trim()
    Require-8B ($actualHead -ceq $ExpectedCommit) 'Cloned HEAD is not the expected baseline.'
    $remote = (Invoke-8BNative 'git-origin' 'git' @('-C', $clone, 'remote', 'get-url', 'origin')).Text.Trim()
    Require-8B ($remote -ceq 'https://github.com/JoaoVDM/FinanceFlow.git') 'Clone origin is not the official GitHub repository.'
    Require-8B (-not (Invoke-8BNative 'clone-initial-status' 'git' @('-C', $clone, 'status', '--porcelain')).Text.Trim()) 'Clone is not initially clean.'
    $inherited = @(Get-ChildItem -LiteralPath $clone -Recurse -Force | Where-Object {$_.Name -in @('.local','.env','bin','obj') -or $_.Extension -in @('.pfx','.p12','.key','.pem')})
    Require-8B ($inherited.Count -eq 0) 'Clone contains inherited private files or build artifacts.'
    $tracked = (Invoke-8BNative 'clone-tracked-files' 'git' @('-C', $clone, 'ls-files')).Text -split '\r?\n' | Where-Object {$_}
    $sourceHashes = @(foreach($path in $tracked) {[pscustomobject]@{path=$path;hash=(Get-FileHash -LiteralPath (Join-Path $clone $path) -Algorithm SHA256).Hash}})
    $sourceHashes | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $results 'clone-source-hashes.json') -Encoding UTF8
    $facts.clone = $true
    Push-Location $clone
    $locationPushed = $true
    $hostExecutable = (Get-Process -Id $PID).Path
    $null = Invoke-8BNative 'initialize-local-environment' $hostExecutable @('-NoProfile','-File',(Join-Path $clone 'scripts/Initialize-LocalEnvironment.ps1'))
    $currentStage = 'read-generated-environment'
    $values = Read-8BEnvironmentFile (Join-Path $clone '.env')
    Require-8B ($values.Count -eq 5 -and @($values.Values | Sort-Object -Unique).Count -eq 5) 'Fresh secrets are missing or reused within the new environment.'
    foreach ($key in $values.Keys) { Require-8B ($values[$key].Length -ge 32) 'Generated secret is too short.' }
    $certificatePath = Join-Path $clone '.local/certs/api.crt'
    $certificate = [Security.Cryptography.X509Certificates.X509Certificate2]::new((Join-Path $clone '.local/certs/api.pfx'),$values.HTTPS_CERTIFICATE_PASSWORD,[Security.Cryptography.X509Certificates.X509KeyStorageFlags]::EphemeralKeySet)
    try {
        Require-8B ($certificate.HasPrivateKey -and $certificate.GetNameInfo([Security.Cryptography.X509Certificates.X509NameType]::DnsName,$false) -eq 'localhost' -and $certificate.NotBefore -lt [DateTime]::Now -and $certificate.NotAfter -gt [DateTime]::Now) 'Fresh localhost certificate is not valid.'
        [pscustomobject]@{localhost=$true;thumbprint=$certificate.Thumbprint;expires=$certificate.NotAfter.ToUniversalTime().ToString('O');trustStoreModified=$false} | ConvertTo-Json | Set-Content (Join-Path $results 'certificate-check.json') -Encoding UTF8
    } finally { $certificate.Dispose() }
    foreach($pair in @(@('env','.env'),@('pfx','.local/certs/api.pfx'),@('crt','.local/certs/api.crt'))) {
        $null = Invoke-8BNative ('secret-ignored-'+$pair[0]) 'git' @('check-ignore','--quiet',$pair[1])
    }
    $dockerIgnore = [IO.File]::ReadAllLines((Join-Path $clone '.dockerignore'))
    Require-8B ('.local' -in $dockerIgnore -and '.env' -in $dockerIgnore -and '**/*.pfx' -in $dockerIgnore) 'Clone Docker context lacks the published private-file exclusions.'
    Require-8B (-not $env:DOCKER_HOST -or $env:DOCKER_HOST -match '^npipe:/{2,4}\./pipe/[A-Za-z0-9_.-]+$') 'A remote Docker host is not allowed by this Windows procedure.'
    $endpoint=(Invoke-8BNative 'docker-context-endpoint' 'docker' @('context','inspect','--format','{{.Endpoints.docker.Host}}') -PrivateOutput).Text.Trim()
    Require-8B ($endpoint -match '^npipe:/{2,4}\./pipe/[A-Za-z0-9_.-]+$') 'Use a local Docker Desktop named-pipe context.'
    $null = Invoke-8BNative 'docker-version' 'docker' @('version','--format','{{.Server.Version}}')
    Require-8B ((Invoke-8BNative 'docker-os' 'docker' @('info','--format','{{.OSType}}')).Text.Trim() -ceq 'linux') 'Docker must use Linux containers.'
    $null = Invoke-8BNative 'compose-version' 'docker' @('compose','version','--short')
    $rendered = (Invoke-8BNative 'compose-original-config' 'docker' @('compose','--profile','tools','--env-file',(Join-Path $clone '.env'),'-f',(Join-Path $clone 'compose.yaml'),'config','--format','json') -PrivateOutput).Text | ConvertFrom-Json
    $apiPort = Get-Free8BPort
    do { $sqlPort = Get-Free8BPort } while ($sqlPort -eq $apiPort)
    $rendered = Set-IsolatedCompose $rendered $clone $project $image $apiPort $sqlPort $runId
    Assert-IsolatedCompose $rendered $clone $project $image $apiPort $sqlPort $runId
    $private = Join-Path $clone '.local/8b-private'
    $null = New-Item -ItemType Directory -Path $private
    $composeFile = Join-Path $private 'compose.json'
    [IO.File]::WriteAllText($composeFile,($rendered | ConvertTo-Json -Depth 35),$encoding)
    $null = Invoke-8BNative 'private-compose-ignored' 'git' @('check-ignore','--quiet',$composeFile)
    $composeArguments = @('compose','--profile','tools','--project-name',$project,'--project-directory',$clone,'--env-file',(Join-Path $clone '.env'),'-f',$composeFile)
    $effective = (Invoke-8BNative 'compose-effective-config' 'docker' ($composeArguments + @('config','--format','json')) -PrivateOutput).Text | ConvertFrom-Json
    Assert-IsolatedCompose $effective $clone $project $image $apiPort $sqlPort $runId
    foreach($pair in @(@('network',$network),@('volume',$volume),@('image',$image))) {
        Require-8B (-not (Test-8BResourcePresent ('initial-absence-'+$pair[0]) $pair[0] $pair[1])) 'Execution would reuse an existing Docker resource.'
    }
    Require-8B (-not (Invoke-8BNative 'initial-absence-containers' 'docker' @('ps','-aq','--filter',('label=com.docker.compose.project='+$project))).Text.Trim()) 'Compose project is not new.'
    [pscustomobject]@{run=$runId;commit=$ExpectedCommit;remote=$remote;clone=$clone;project=$project;image=$image;network=$network;volume=$volume;apiPort=$apiPort;sqlPort=$sqlPort;hostIp='127.0.0.1';privateConfigArchived=$false;originalPortsRetained=$false;globalCachesMayBeUsed=$true} | ConvertTo-Json | Set-Content (Join-Path $results 'isolation.json') -Encoding UTF8
    Require-8B (-not (Invoke-8BNative 'clone-configured-status' 'git' @('status','--porcelain')).Text.Trim()) 'Configuration changed clone source or introduced nonignored private files.'
    $facts.configuration = $true
    $null = Invoke-8BNative 'sdk-version' 'dotnet' @('--version')
    $null = Invoke-8BNative 'restore' 'dotnet' @('restore','FinanceFlow.slnx','--configfile','NuGet.Config')
    $facts.restore = $true
    $null = Invoke-8BNative 'build-release' 'dotnet' @('build','FinanceFlow.slnx','--configuration','Release','--no-restore','--disable-build-servers')
    $facts.build = $true
    $null = Invoke-8BNative 'functional-suite' $hostExecutable @('-NoProfile','-File',(Join-Path $clone 'scripts/Test-DockerSuite.ps1'))
    $suite = @(Get-ChildItem (Join-Path $clone '.local/8a-docker-results') -Directory)
    Require-8B ($suite.Count -eq 1) 'Functional suite evidence is missing or ambiguous.'
    foreach($pair in @(@('FinanceFlow.Domain.Tests',116),@('FinanceFlow.Application.Tests',189),@('FinanceFlow.IntegrationTests',595))) {
        [xml]$xml = [IO.File]::ReadAllText((Join-Path $suite[0].FullName ($pair[0]+'.xml')))
        $assembly = @($xml.SelectNodes('/assemblies/assembly'))
        Require-8B ($assembly.Count -eq 1 -and [int]$assembly[0].total -eq $pair[1] -and [int]$assembly[0].passed -eq $pair[1] -and [int]$assembly[0].failed -eq 0 -and [int]$assembly[0].skipped -eq 0 -and $assembly[0].SelectNodes('errors/error').Count -eq 0) 'Functional XML counts do not establish 900/900.'
    }
    foreach($code in Get-ChildItem $suite[0].FullName -Filter '*.exitcode') {Require-8B ([IO.File]::ReadAllText($code.FullName).Trim() -eq '0') 'Functional stage failed.'}
    $facts.suite = $true
    $null = Invoke-8BNative 'query-analysis-restore' 'dotnet' @('restore','tools/FinanceFlow.QueryAnalysis/FinanceFlow.QueryAnalysis.csproj','--configfile','NuGet.Config')
    $null = Invoke-8BNative 'query-analysis-build' 'dotnet' @('build','tools/FinanceFlow.QueryAnalysis/FinanceFlow.QueryAnalysis.csproj','--configuration','Release','--no-restore','--disable-build-servers')
    $facts.queryAnalysis = $true
    $null = Invoke-8BNative 'dependency-regression' $hostExecutable @('-NoProfile','-File',(Join-Path $clone 'scripts/Test-DependencyAuditRegression.ps1'))
    $regression = @(Get-ChildItem (Join-Path $clone '.local/8a-nuget-regression-results') -Filter 'regression-summary.json' -Recurse)
    Require-8B ($regression.Count -eq 1) 'Dependency regression evidence is missing or ambiguous.'
    $regressionSummary = Get-Content $regression[0].FullName -Raw | ConvertFrom-Json
    Require-8B ($regressionSummary.total -eq 40 -and $regressionSummary.passed -eq 40 -and $regressionSummary.failed -eq 0) 'Dependency regression did not establish 40/40.'
    $facts.regression = $true
    $null = Invoke-8BNative 'dependency-audit' $hostExecutable @('-NoProfile','-File',(Join-Path $clone 'scripts/Test-DependencyAudit.ps1'))
    $audit = @(Get-ChildItem (Join-Path $clone '.local/8a-nuget-results') -Filter 'summary.json' -Recurse)
    Require-8B ($audit.Count -eq 1) 'Real dependency audit evidence is missing or ambiguous.'
    $auditSummary = Get-Content $audit[0].FullName -Raw | ConvertFrom-Json
    Require-8B ($auditSummary.completed -and $auditSummary.reportsValidated -and $auditSummary.restoreSucceeded -and @($auditSummary.vulnerabilities).Count -eq 0) 'Real dependency audit is incomplete or found advisories.'
    $facts.audit = $true
    $dockerTouched = $true
    $null = Invoke-8BCompose 'image-build' @('build','api')
    $imageLabels = (Invoke-8BNative 'image-owner' 'docker' @('image','inspect','--format','{{json .Config.Labels}}',$image)).Text | ConvertFrom-Json
    Assert-OwnedLabels $imageLabels $runId
    $user = (Invoke-8BNative 'image-user' 'docker' @('image','inspect','--format','{{.Config.User}}',$image)).Text.Trim()
    Require-8B ($user -and $user -notin @('root','0')) 'Image is not configured for a non-root user.'
    $facts.image = $true
    $null = Invoke-8BCompose 'sql-start' @('up','-d','--no-build','sqlserver')
    $sqlId = Wait-8BHealthy 'sqlserver' 'sql-ready'
    Invoke-8BSql 'empty-server' "SET NOCOUNT ON; IF DB_ID(N'FinanceFlow') IS NOT NULL THROW 51000, 'Database must not preexist', 1; SELECT 'new-empty-server';"
    foreach($tool in @(@('provision-before','provision'),@('migrations','migrations'),@('provision-after','provision'))) {
        $null = Invoke-8BCompose $tool[0] @('run','--rm','--no-deps',$tool[1])
    }
    $migrationIds = @(foreach($file in Get-ChildItem (Join-Path $clone 'src/FinanceFlow.Infrastructure/Persistence/Migrations') -Filter '*.cs') {
        foreach($match in [regex]::Matches([IO.File]::ReadAllText($file.FullName),'Migration\("([0-9]{14}_[A-Za-z0-9_]+)"\)')) { $match.Groups[1].Value }
    })
    Require-8B ($migrationIds.Count -gt 0 -and @($migrationIds | Sort-Object -Unique).Count -eq $migrationIds.Count) 'Missing or duplicate migration identifiers in clone.'
    $expectedMigrations = $migrationIds.Count
    $migrationList = ($migrationIds | ForEach-Object {"N'$_'"}) -join ','
    $sqlChecks = @"
SET NOCOUNT ON;
USE FinanceFlow;
IF (SELECT COUNT(*) FROM dbo.__EFMigrationsHistory) <> $expectedMigrations THROW 51000, 'Migration history mismatch', 1;
IF EXISTS (SELECT 1 FROM dbo.__EFMigrationsHistory WHERE MigrationId NOT IN ($migrationList)) THROW 51000, 'Unexpected migration', 1;
IF (SELECT snapshot_isolation_state FROM sys.databases WHERE database_id=DB_ID()) <> 1 THROW 51000, 'Snapshot required', 1;
IF (SELECT is_read_committed_snapshot_on FROM sys.databases WHERE database_id=DB_ID()) <> 0 THROW 51000, 'RCSI must remain off', 1;
IF SUSER_ID(N'FinanceFlowApi') IS NULL OR SUSER_ID(N'FinanceFlowMigrator') IS NULL THROW 51000, 'Dedicated logins missing', 1;
EXECUTE AS LOGIN = 'FinanceFlowApi';
IF SUSER_SNAME() <> N'FinanceFlowApi' OR IS_SRVROLEMEMBER('sysadmin') <> 0 THROW 51000, 'Restricted identity failed', 1;
IF HAS_PERMS_BY_NAME(DB_NAME(),'DATABASE','ALTER') <> 0 OR HAS_PERMS_BY_NAME(DB_NAME(),'DATABASE','CREATE TABLE') <> 0 THROW 51000, 'API must not have DDL', 1;
IF HAS_PERMS_BY_NAME('dbo.Transfers','OBJECT','DELETE') <> 0 OR HAS_PERMS_BY_NAME('dbo.Transfers','OBJECT','UPDATE','Amount','COLUMN') <> 0 THROW 51000, 'Financial permissions too broad', 1;
SELECT TOP (0) * FROM dbo.FinancialAccounts;
SELECT TOP (0) * FROM dbo.FinancialTransactions;
SELECT TOP (0) * FROM dbo.Transfers;
REVERT;
SELECT 'migrations-snapshot-restricted-principals-ok';
"@
    Invoke-8BSql 'database-contracts' $sqlChecks
    $facts.database = $true
    $null = Invoke-8BCompose 'api-start' @('up','-d','--no-build','api')
    $apiId = Wait-8BHealthy 'api' 'api-ready'
    $baseUrl = 'https://localhost:' + $apiPort
    $actualApiPort = (Invoke-8BNative 'actual-api-port' 'docker' @('port',$apiId,'8443/tcp')).Text.Trim()
    $actualSqlPort = (Invoke-8BNative 'actual-sql-port' 'docker' @('port',$sqlId,'1433/tcp')).Text.Trim()
    Require-8B ($actualApiPort -ceq ('127.0.0.1:'+$apiPort) -and $actualSqlPort -ceq ('127.0.0.1:'+$sqlPort)) 'Actual port binding differs from isolation evidence.'
    $runtimeUser=(Invoke-8BNative 'runtime-user' 'docker' @('exec',$apiId,'id','-u')).Text.Trim()
    Require-8B ($runtimeUser -match '^\d+$' -and $runtimeUser -ne '0') 'API process is not running as a non-root user.'
    $null = Invoke-8BNative 'https-local-api' $hostExecutable @('-NoProfile','-File',(Join-Path $clone 'scripts/Test-LocalApi.ps1'),'-BaseUrl',$baseUrl)
    # That published identity script consumes five logins. Respect its fixed 60s window.
    Write-Host '8B: waiting 61 seconds for the published login rate-limit window; no limiter is disabled.'
    for($second=0; $second -lt 61; $second++) { Start-Sleep -Seconds 1 }
    $null = Invoke-8BNative 'https-local-accounts' $hostExecutable @('-NoProfile','-File',(Join-Path $clone 'scripts/Test-LocalAccounts.ps1'),'-BaseUrl',$baseUrl)
    $facts.https = $true
    $zone = [TimeZoneInfo]::FindSystemTimeZoneById('E. South America Standard Time')
    $date = [TimeZoneInfo]::ConvertTimeFromUtc([DateTime]::UtcNow,$zone).ToString('yyyy-MM-dd')
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try {$bytes=New-Object byte[] 32; $rng.GetBytes($bytes); $password=[Convert]::ToBase64String($bytes)+'Aa1!'} finally {$rng.Dispose()}
    $email = 'clean-clone-' + [Guid]::NewGuid().ToString('N') + '@example.invalid'
    $null = Send-8BApi POST '/api/v1/auth/register' 201 @{displayName='Fictional Clean Clone';email=$email;password=$password}
    $login = Send-8BApi POST '/api/v1/auth/login' 200 @{email=$email;password=$password}
    $token = $login.accessToken
    Require-8B (-not [string]::IsNullOrWhiteSpace($token)) 'No real JWT was issued.'
    $profile = Send-8BApi GET '/api/v1/users/me' 200 -Token $token
    Require-8B ($profile.email -ceq $email) 'JWT owner differs from the fictional scenario user.'
    $accountA = Send-8BApi POST '/api/v1/accounts' 201 @{name='Nubank';type='checking';currency='BRL';openingBalance=[decimal]5000;openingDate=$date} -Token $token -Key ([Guid]::NewGuid().ToString('N'))
    $accountB = Send-8BApi POST '/api/v1/accounts' 201 @{name='Itau';type='checking';currency='BRL';openingBalance=[decimal]2000;openingDate=$date} -Token $token -Key ([Guid]::NewGuid().ToString('N'))
    $salary = Send-8BApi POST '/api/v1/categories' 201 @{name='Salario';kind='income'} -Token $token
    $gym = Send-8BApi POST '/api/v1/categories' 201 @{name='Academia';kind='expense'} -Token $token
    $food = Send-8BApi POST '/api/v1/categories' 201 @{name='Alimentacao';kind='expense'} -Token $token
    foreach($pair in @(@($salary.id,'income',4500),@($gym.id,'expense',150),@($food.id,'expense',350))) {
        $null = Send-8BApi POST '/api/v1/transactions' 201 @{accountId=$accountA.id;categoryId=$pair[0];kind=$pair[1];amount=[decimal]$pair[2];occurredOn=$date} -Token $token -Key ([Guid]::NewGuid().ToString('N'))
    }
    $transfer = Send-8BApi POST '/api/v1/transfers' 201 @{sourceAccountId=$accountA.id;destinationAccountId=$accountB.id;amount=[decimal]1000;occurredOn=$date} -Token $token -Key ([Guid]::NewGuid().ToString('N'))
    Check-8BFinance 'finance-initial'
    $facts.finance = $true
    $null = Invoke-8BCompose 'api-restart' @('restart','--no-deps','api')
    $null = Wait-8BHealthy 'api' 'api-restart-ready'
    Check-8BFinance 'finance-after-api-restart'
    Assert-8BComposeOwners
    $null = Invoke-8BCompose 'services-down-keep-volume' @('down','--timeout','15')
    $retained = (Invoke-8BNative 'retained-volume-owner' 'docker' @('volume','inspect','--format','{{json .Labels}}',$volume)).Text | ConvertFrom-Json
    Assert-OwnedLabels $retained $runId $project
    $null = Invoke-8BCompose 'services-recreate' @('up','-d','--no-build','sqlserver','api')
    $sqlId = Wait-8BHealthy 'sqlserver' 'recreated-sql-ready'
    $null = Wait-8BHealthy 'api' 'recreated-api-ready'
    Check-8BFinance 'finance-after-services-recreation'
    $facts.persistence = $true
    Require-8B (-not (Invoke-8BNative 'clone-final-status' 'git' @('status','--porcelain')).Text.Trim()) 'Clone tracked files were changed.'
    foreach($entry in $sourceHashes) {Require-8B ((Get-FileHash -LiteralPath (Join-Path $clone $entry.path) -Algorithm SHA256).Hash -ceq $entry.hash) 'A published source file changed during reproduction.'}
    $exitCode = 0
} catch {
    $message = $_.Exception.Message
    $failure = if($message.StartsWith('8B:')) {$message} else {"8B: $($_.Exception.GetType().Name) in stage $currentStage; no private exception details recorded."}
    Write-Host $failure
} finally {
    $cleanupOk = $true
    if($locationPushed) {Pop-Location}
    if($workspaceCreated -and (Test-Path -LiteralPath (Join-Path $clone '.local'))) {
        try {
            $destination=Join-Path $results 'clone-evidence'
            $null=New-Item -ItemType Directory -Path $destination
            foreach($name in @('8a-docker-results','8a-docker-tests.log','8a-nuget-regression-results','8a-nuget-results')) {
                $source=Join-Path $clone ('.local/'+$name)
                if(Test-Path -LiteralPath $source) {Copy-Item -LiteralPath $source -Destination $destination -Recurse}
            }
        } catch {$cleanupOk=$false; Write-Host '8B: public evidence archival failed.'}
    }
    if($dockerTouched) {
        try {Remove-8BDockerResources} catch {$cleanupOk=$false; Write-Host '8B: Docker cleanup not proved; inspect cleanup logs and the isolated names in isolation.json.'}
    }
    if($workspaceCreated) {
        try {
            Remove-OwnedDirectory $work $work $runId
        } catch {
            $cleanupOk=$false
            # Structural diagnostics only: never serialize an exception/message with private data.
            [pscustomobject]@{exceptionType=$_.Exception.GetType().FullName;errorId=$_.FullyQualifiedErrorId;hresult=$_.Exception.HResult} |
                ConvertTo-Json | Set-Content (Join-Path $results 'filesystem-cleanup-error.json') -Encoding UTF8
            Write-Host '8B: clone/private-file cleanup not proved; inspect the owned workspace manually.'
        }
    }
    foreach($name in $savedEnvironment.Keys) {[Environment]::SetEnvironmentVariable($name,$savedEnvironment[$name],'Process')}
    $OutputEncoding=$previousEncoding
    $values=$null; $password=$null; $login=$null; $token=$null; $rendered=$null; $effective=$null
    $facts.cleanup=$cleanupOk
    if(-not $cleanupOk -or @($facts.Values | Where-Object {$_ -ne $true}).Count -gt 0) {$exitCode=1}
    [pscustomobject]@{completed=($exitCode -eq 0);expectedCommit=$ExpectedCommit;orchestrator='local development; not part of the cloned baseline';run=$runId;clone=$clone;facts=$facts;failure=$failure;cleanupVerified=$cleanupOk;stages=@($stages.ToArray())} |
        ConvertTo-Json -Depth 8 | Set-Content (Join-Path $results 'summary.json') -Encoding UTF8
    [IO.File]::WriteAllText((Join-Path $results 'procedure.exitcode'),[string]$exitCode,$encoding)
    Write-Host "Clean-clone procedure exit code: $exitCode; artifacts: $results"
}
exit $exitCode
