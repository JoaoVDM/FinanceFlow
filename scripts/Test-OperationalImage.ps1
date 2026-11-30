# Builds a unique diagnostic image and uses only its own disposable containers/network.
# Never reads .env, starts Compose, uses financeflow-api:local, or removes existing volumes.
$ErrorActionPreference = 'Stop'
$workspaceRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$runId = (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
$results = Join-Path $workspaceRoot ('.local/8a-operational-results/' + $runId)
$private = Join-Path $results 'private'
$null = New-Item -ItemType Directory -Path $private -Force
$prefix = 'financeflow-8a-' + $runId.ToLowerInvariant()
$image = 'financeflow-api:8a-' + $runId.ToLowerInvariant()
$network = $prefix + '-net'
$sql = $prefix + '-sql'
$api = $prefix + '-api'
$volume = $prefix + '-data'
$created = New-Object 'System.Collections.Generic.List[string]'
$networkCreated = $false
$volumeCreated = $false
$imageCreated = $false
$exitCode = 1
$saved = @{}
$encoding = New-Object Text.UTF8Encoding($false)

function Random-Secret {
    $bytes = New-Object byte[] 32
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    try { $rng.GetBytes($bytes); return [Convert]::ToBase64String($bytes) + 'Aa1!' } finally { $rng.Dispose() }
}
function Set-TemporaryEnvironment([string]$Name, [string]$Value) {
    if (-not $saved.ContainsKey($Name)) { $saved[$Name] = [Environment]::GetEnvironmentVariable($Name, 'Process') }
    [Environment]::SetEnvironmentVariable($Name, $Value, 'Process')
}
function Docker-Step([string]$Stage, [string[]]$Arguments) {
    $log = Join-Path $results ($Stage + '.log')
    $previous = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        & docker @Arguments *> $log
        $rc = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous }
    [IO.File]::WriteAllText((Join-Path $results ($Stage + '.exitcode')), [string]$rc, $encoding)
    if ($rc -ne 0) { throw "Stage $Stage failed, exit $rc. Log: $log" }
}
function Curl-Value([string]$Value) { return '"' + $Value.Replace('\', '\\').Replace('"', '\"') + '"' }
function Check-Http([string]$Path, [int]$Expected, [string]$Method = 'GET', [string]$Body = '') {
    $lines = @(
        ('url = ' + (Curl-Value ($script:baseUrl + $Path))),
        ('request = ' + (Curl-Value $Method))
    )
    if ($Body) { $lines += 'header = "Content-Type: application/json"'; $lines += 'data = ' + (Curl-Value $Body) }
    $previous = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        # curl validates the generated localhost certificate; no -k / global callback bypass.
        $output = ($lines -join "`n") | & $script:curlCommand --disable --config - --silent --show-error --cacert (Join-Path $private 'api.crt') --proto '=https' --connect-timeout 3 --max-time 30 --write-out "`n%{http_code}"
        $rc = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous }
    if ($rc -ne 0) { throw "HTTPS transport failed for $Path, curl exit $rc. No response/token was logged." }
    $raw = $output -join "`n"
    $split = $raw.LastIndexOf("`n")
    $status = [int]$raw.Substring($split + 1)
    if ($status -ne $Expected) { throw "$Path expected $Expected, received $status. No response/token was logged." }
    Add-Content -LiteralPath (Join-Path $results 'http-checks.log') -Value "$Method $Path -> $status"
    return $raw.Substring(0, $split)
}

Push-Location $workspaceRoot
try {
    Docker-Step 'docker-version' @('version', '--format', '{{.Server.Version}}')
    $script:curlCommand = if (Get-Command curl.exe -ErrorAction SilentlyContinue) { 'curl.exe' } else { 'curl' }
    $null = Get-Command $script:curlCommand -ErrorAction Stop
    # A synthetic env file prevents Compose validation from reading the user's .env.
    $certPassword = Random-Secret
    $saPassword = Random-Secret
    $migrationPassword = Random-Secret
    $apiPassword = Random-Secret
    $jwtKey = (Random-Secret).Substring(0, 44)
    $synthetic = @("MSSQL_SA_PASSWORD=$saPassword", "MIGRATION_DB_PASSWORD=$migrationPassword", "API_DB_PASSWORD=$apiPassword",
        "JWT_SIGNING_KEY_BASE64=$jwtKey", "HTTPS_CERTIFICATE_PASSWORD=$certPassword")
    [IO.File]::WriteAllText((Join-Path $private 'compose.env'), ($synthetic -join "`n"), $encoding)
    Docker-Step 'compose-config' @('compose', '--env-file', (Join-Path $private 'compose.env'), '-f', 'compose.yaml', 'config', '--quiet')
    Remove-Item -LiteralPath (Join-Path $private 'compose.env')

    $rsa = if ($env:OS -eq 'Windows_NT') { [Security.Cryptography.RSACng]::new(2048) } else { [Security.Cryptography.RSA]::Create(2048) }
    try {
        $request = [Security.Cryptography.X509Certificates.CertificateRequest]::new('CN=localhost', $rsa, [Security.Cryptography.HashAlgorithmName]::SHA256, [Security.Cryptography.RSASignaturePadding]::Pkcs1)
        $names = [Security.Cryptography.X509Certificates.SubjectAlternativeNameBuilder]::new()
        $names.AddDnsName('localhost')
        $names.AddIpAddress([Net.IPAddress]::Loopback)
        $request.CertificateExtensions.Add($names.Build())
        $certificate = $request.CreateSelfSigned([DateTimeOffset]::UtcNow.AddMinutes(-5), [DateTimeOffset]::UtcNow.AddHours(2))
        try {
            [IO.File]::WriteAllBytes((Join-Path $private 'api.pfx'), $certificate.Export([Security.Cryptography.X509Certificates.X509ContentType]::Pkcs12, $certPassword))
            $pem = "-----BEGIN CERTIFICATE-----`n" + [Convert]::ToBase64String($certificate.Export([Security.Cryptography.X509Certificates.X509ContentType]::Cert), [Base64FormattingOptions]::InsertLineBreaks) + "`n-----END CERTIFICATE-----`n"
            [IO.File]::WriteAllText((Join-Path $private 'api.crt'), $pem, $encoding)
        } finally { $certificate.Dispose() }
    } finally { $rsa.Dispose() }
    Docker-Step 'image-build' @('build', '--tag', $image, '.')
    $imageCreated = $true
    Docker-Step 'image-user' @('image', 'inspect', '--format', '{{.Config.User}}', $image)
    $user = [IO.File]::ReadAllText((Join-Path $results 'image-user.log')).Trim()
    if (-not $user -or $user -in @('0', 'root')) { throw 'Runtime image does not declare a non-root user.' }
    # id -u emits a single numeric token. Avoid embedded double quotes here: Windows
    # PowerShell 5.1's native argument serialization splits the shell program at $(id -u).
    Docker-Step 'image-runtime' @('run', '--rm', '--entrypoint', 'sh', $image, '-c',
        'test $(id -u) -ne 0 && test ! -d /usr/share/dotnet/sdk && test ! -d /app/src && test ! -d /app/.git && test ! -d /app/.local && test ! -f /app/.env && test ! -f /app/appsettings.Local.json && dotnet --list-runtimes')

    Docker-Step 'network-create' @('network', 'create', $network)
    $networkCreated = $true
    $ErrorActionPreference = 'Continue'
    & docker volume inspect $volume *> (Join-Path $results 'volume-absence.log')
    $existsCode = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($existsCode -eq 0) { throw 'Diagnostic volume name already exists; existing volume preserved.' }
    if ($existsCode -ne 1) { throw 'Could not verify absence of the diagnostic volume.' }
    Docker-Step 'volume-create' @('volume', 'create', '--label', "com.financeflow.operational-run=$runId", $volume)
    Docker-Step 'volume-owner' @('volume', 'inspect', '--format', '{{json .Labels}}', $volume)
    $labels = Get-Content -LiteralPath (Join-Path $results 'volume-owner.log') -Raw | ConvertFrom-Json
    if ($labels.'com.financeflow.operational-run' -ne $runId) { throw 'Volume creation ownership cannot be confirmed; it will not be removed.' }
    $volumeCreated = $true
    Set-TemporaryEnvironment 'MSSQL_SA_PASSWORD' $saPassword
    Docker-Step 'sql-create' @('create', '--name', $sql, '--network', $network, '--mount', "type=volume,source=$volume,target=/var/opt/mssql", '-e', 'ACCEPT_EULA=Y', '-e', 'MSSQL_PID=Developer', '-e', 'MSSQL_SA_PASSWORD', 'mcr.microsoft.com/mssql/server:2022-CU22-GDR1-ubuntu-22.04')
    $created.Add($sql)
    Docker-Step 'sql-start' @('start', $sql)
    $sqlReady = $false
    for ($attempt = 0; $attempt -lt 60; $attempt++) {
        $ErrorActionPreference = 'Continue'
        & docker exec $sql sh -c 'SQLCMDPASSWORD=$MSSQL_SA_PASSWORD /opt/mssql-tools18/bin/sqlcmd -S localhost -U sa -C -b -Q ''SELECT 1'' -o /dev/null' *> (Join-Path $results 'sql-wait.log')
        $rc = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'
        if ($rc -eq 0) { $sqlReady = $true; break }
        Start-Sleep -Seconds 2
    }
    [IO.File]::WriteAllText((Join-Path $results 'sql-wait.exitcode'), [string]$rc, $encoding)
    if (-not $sqlReady) { throw 'Disposable SQL Server did not become available.' }
    $database = 'FinanceFlowOperational'
    Set-TemporaryEnvironment 'Provisioning__AdminConnectionString' "Server=$sql;Database=master;User ID=sa;Password=$saPassword;Encrypt=True;TrustServerCertificate=True"
    Set-TemporaryEnvironment 'Migration__ConnectionString' "Server=$sql;Database=$database;User ID=FinanceFlowMigrator;Password=$migrationPassword;Encrypt=True;TrustServerCertificate=True"
    Set-TemporaryEnvironment 'Database__ConnectionString' "Server=$sql;Database=$database;User ID=FinanceFlowApi;Password=$apiPassword;Encrypt=True;TrustServerCertificate=True;Connect Timeout=2"
    foreach ($mode in @('provision-database', 'migrate', 'provision-database')) {
        $stage = if ($mode -eq 'migrate') { 'migration' } elseif (Test-Path (Join-Path $results 'migration.exitcode')) { 'provision-after' } else { 'provision-before' }
        $toolName = $prefix + '-' + $stage
        Docker-Step ($stage + '-create') @('create', '--name', $toolName, '--network', $network, '-e', 'Provisioning__AdminConnectionString', '-e', 'Migration__ConnectionString', '-e', 'Database__ConnectionString', $image, "--$mode")
        $created.Add($toolName)
        Docker-Step ($stage + '-attach') @('start', '--attach', $toolName)
        Docker-Step ($stage + '-state') @('inspect', '--format', '{{json .State}}', $toolName)
        $state = Get-Content -LiteralPath (Join-Path $results ($stage + '-state.log')) -Raw | ConvertFrom-Json
        [IO.File]::WriteAllText((Join-Path $results ($stage + '.exitcode')), [string]$state.ExitCode, $encoding)
        if ($state.Status -ne 'exited' -or $state.ExitCode -ne 0 -or $state.OOMKilled) { throw "Disposable tool $stage failed; inspect its state and attach logs." }
    }
    Set-TemporaryEnvironment 'Jwt__SigningKeyBase64' $jwtKey
    Set-TemporaryEnvironment 'ASPNETCORE_Kestrel__Certificates__Default__Password' $certPassword
    Docker-Step 'api-create' @('create', '--name', $api, '--network', $network, '-p', '127.0.0.1::8443', '--mount', "type=bind,source=$private,target=/https,readonly",
        '-e', 'ASPNETCORE_ENVIRONMENT=Production', '-e', 'ASPNETCORE_Kestrel__Certificates__Default__Path=/https/api.pfx', '-e', 'ASPNETCORE_Kestrel__Certificates__Default__Password',
        '-e', 'Database__ConnectionString', '-e', 'Jwt__Issuer=FinanceFlow.Operational', '-e', 'Jwt__Audience=FinanceFlow.Operational.Client', '-e', 'Jwt__SigningKeyBase64', $image)
    $created.Add($api)
    Docker-Step 'api-start' @('start', $api)
    Docker-Step 'api-port' @('port', $api, '8443/tcp')
    $port = [IO.File]::ReadAllText((Join-Path $results 'api-port.log')).Trim()
    if ($port -notmatch '^127\.0\.0\.1:(\d+)$') { throw 'Diagnostic API port was not bound exclusively to loopback.' }
    $script:baseUrl = 'https://localhost:' + $Matches[1]
    $ready = $false
    for ($attempt = 0; $attempt -lt 40; $attempt++) {
        $ErrorActionPreference = 'Continue'
        & docker exec $api dotnet FinanceFlow.Api.dll --probe-readiness https://localhost:8443/health/ready /https/api.crt *> (Join-Path $results 'probe-wait.log')
        $rc = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'
        if ($rc -eq 0) { $ready = $true; break }
        Start-Sleep -Seconds 2
    }
    [IO.File]::WriteAllText((Join-Path $results 'probe-wait.exitcode'), [string]$rc, $encoding)
    if (-not $ready) { throw 'Diagnostic API readiness did not become healthy.' }
    foreach ($path in @('/health', '/health/live', '/health/ready')) { $null = Check-Http $path 200 }
    $null = Check-Http '/openapi/v1.json' 404
    $null = Check-Http '/swagger/index.html' 404
    $null = Check-Http '/api/v1/users/me' 401
    $null = Check-Http '/api/v1/auth/login' 413 'POST' ('{"email":"' + ('a' * 17000) + '","password":"synthetic"}')
    Docker-Step 'sql-stop' @('stop', '--time', '10', $sql)
    $null = Check-Http '/health/live' 200
    $null = Check-Http '/health/ready' 503
    Docker-Step 'sql-restart' @('start', $sql)
    $recovered = $false
    for ($attempt = 0; $attempt -lt 60; $attempt++) {
        try { $null = Check-Http '/health/ready' 200; $recovered = $true; break }
        catch { if ($attempt -eq 59) { throw }; Start-Sleep -Seconds 2 }
    }
    if (-not $recovered) { throw 'Readiness did not recover.' }
    [IO.File]::WriteAllText((Join-Path $results 'completion.json'), '{"completed":true,"productionImage":true,"restrictedReadiness":true,"recovery":true}', $encoding)
    $exitCode = 0
}
catch { Write-Output "Operational validation failed: $($_.Exception.Message)" }
finally {
    $ErrorActionPreference = 'Continue'
    # Retrieve only application logs, never docker inspect's environment or the SQL startup log.
    if ($created.Contains($api)) {
        & docker logs $api *> (Join-Path $results 'api.log')
        [IO.File]::WriteAllText((Join-Path $results 'api-log.exitcode'), [string]$LASTEXITCODE, $encoding)
        if ($LASTEXITCODE -ne 0) { $exitCode = 3 }
    }
    foreach ($name in @($created.ToArray()) | Sort-Object -Descending) {
        & docker rm -f $name *> (Join-Path $results ($name + '-cleanup.log'))
        $rc = $LASTEXITCODE
        [IO.File]::WriteAllText((Join-Path $results ($name + '-cleanup.exitcode')), [string]$rc, $encoding)
        if ($rc -ne 0) { $exitCode = 3 }
    }
    if ($networkCreated) {
        & docker network rm $network *> (Join-Path $results 'network-cleanup.log')
        [IO.File]::WriteAllText((Join-Path $results 'network-cleanup.exitcode'), [string]$LASTEXITCODE, $encoding)
        if ($LASTEXITCODE -ne 0) { $exitCode = 3 }
    }
    if ($volumeCreated) {
        # Only this procedure's newly created, unique data volume. Never an existing volume.
        & docker volume rm $volume *> (Join-Path $results 'volume-cleanup.log')
        [IO.File]::WriteAllText((Join-Path $results 'volume-cleanup.exitcode'), [string]$LASTEXITCODE, $encoding)
        if ($LASTEXITCODE -ne 0) { $exitCode = 3 }
    }
    if ($imageCreated) {
        & docker image rm $image *> (Join-Path $results 'image-cleanup.log')
        [IO.File]::WriteAllText((Join-Path $results 'image-cleanup.exitcode'), [string]$LASTEXITCODE, $encoding)
        if ($LASTEXITCODE -ne 0) { $exitCode = 3 }
    }
    foreach ($key in $saved.Keys) { [Environment]::SetEnvironmentVariable($key, $saved[$key], 'Process') }
    foreach ($leaf in @('compose.env', 'api.pfx', 'api.crt')) {
        Remove-Item -LiteralPath (Join-Path $private $leaf) -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath (Join-Path $private $leaf)) { $exitCode = 3 }
    }
    Pop-Location
    [IO.File]::WriteAllText((Join-Path $results 'procedure.exitcode'), [string]$exitCode, $encoding)
    Write-Output "Operational procedure exit code: $exitCode; artifacts: $results"
}
exit $exitCode
