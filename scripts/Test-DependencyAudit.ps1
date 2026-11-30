# Audits the restored graph using nuget.org only; failures and unavailable data are not success.
param([string]$ResultsDirectory)
$ErrorActionPreference = 'Stop'
$workspaceRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
. (Join-Path $PSScriptRoot 'DependencyAudit.Validation.ps1')
if (-not $ResultsDirectory) {
    $runId = (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $ResultsDirectory = Join-Path $workspaceRoot ('.local/8a-nuget-results/' + $runId)
}
if ((Test-Path -LiteralPath $ResultsDirectory) -and @(Get-ChildItem -LiteralPath $ResultsDirectory -Force).Count -gt 0) {
    Write-Output 'Audit results directory must be new or empty; existing evidence was preserved.'
    exit 1
}
$null = New-Item -ItemType Directory -Path $ResultsDirectory -Force
$ResultsDirectory = (Resolve-Path $ResultsDirectory).Path
$encoding = New-Object Text.UTF8Encoding($false)
$exitCode = 1
$summary = [ordered]@{
    utc = [DateTimeOffset]::UtcNow.ToString('O')
    source = 'https://api.nuget.org/v3/index.json'
    packageOccurrences = 0
    uniquePackageVersions = 0
    vulnerabilities = @()
    restoreSucceeded = $false
    reportsValidated = $false
    completed = $false
    failure = $null
}
Push-Location $workspaceRoot
try {
    # No exception/provider text from runtime or secrets is needed in these package-only artifacts.
    & dotnet --version > (Join-Path $ResultsDirectory 'sdk.txt')
    if ($LASTEXITCODE -ne 0) { throw 'SDK inspection failed.' }
    if ([string]::IsNullOrWhiteSpace([IO.File]::ReadAllText((Join-Path $ResultsDirectory 'sdk.txt')))) { throw 'SDK version artifact is empty.' }
    $expected = Get-AuditExpectedProjects (Join-Path $workspaceRoot 'FinanceFlow.slnx') (Join-Path $workspaceRoot 'tools/FinanceFlow.QueryAnalysis/FinanceFlow.QueryAnalysis.csproj')
    $allProjects = New-AuditPathMap
    foreach ($path in $expected.Solution.Keys) { $allProjects.Add($path, $null) }
    if (-not $allProjects.ContainsKey($expected.Tool)) { $allProjects.Add($expected.Tool, $null) }
    $projectNumber = 0
    foreach ($path in @($allProjects.Keys | Sort-Object)) {
        $projectNumber++
        $metadataFile = Join-Path $ResultsDirectory ("project-$projectNumber-metadata.json")
        $ErrorActionPreference = 'Continue'
        & dotnet msbuild $path -nologo -getProperty:TargetFramework,TargetFrameworks,ProjectAssetsFile 1> $metadataFile 2> (Join-Path $ResultsDirectory "project-$projectNumber-metadata.stderr.log")
        $rc = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'
        [IO.File]::WriteAllText((Join-Path $ResultsDirectory "project-$projectNumber-metadata.exitcode"), [string]$rc, $encoding)
        if ($rc -ne 0) { throw "Project metadata failed, exit ${rc}: $path" }
        $allProjects[$path] = Get-AuditProjectMetadata $metadataFile $path
    }
    foreach ($path in @($expected.Solution.Keys)) { $expected.Solution[$path] = $allProjects[$path] }
    $toolProjects = New-AuditPathMap
    $toolProjects.Add($expected.Tool, $allProjects[$expected.Tool])
    $index = Invoke-WebRequest -UseBasicParsing -Uri 'https://api.nuget.org/v3/vulnerabilities/index.json' -TimeoutSec 30
    [IO.File]::WriteAllText((Join-Path $ResultsDirectory 'vulnerability-index.json'), $index.Content, $encoding)
    Assert-AuditIndex (Join-Path $ResultsDirectory 'vulnerability-index.json')
    $restoreFailed = $false
    $vulnerabilities = @()
    $packageCount = 0
    $versions = @()
    foreach ($target in @(
        @{ Name = 'solution'; Path = 'FinanceFlow.slnx'; Projects = $expected.Solution },
        @{ Name = 'query-analysis'; Path = 'tools/FinanceFlow.QueryAnalysis/FinanceFlow.QueryAnalysis.csproj'; Projects = $toolProjects }
    )) {
        $name = $target.Name
        $ErrorActionPreference = 'Continue'
        & dotnet restore $target.Path --configfile NuGet.Config --force --no-http-cache -p:NuGetAudit=true -p:NuGetAuditMode=all -p:NuGetAuditLevel=low '-p:WarningsAsErrors=NU1900%3BNU1901%3BNU1902%3BNU1903%3BNU1904%3BNU1905' *> (Join-Path $ResultsDirectory "$name-restore.log")
        $rc = $LASTEXITCODE
        [IO.File]::WriteAllText((Join-Path $ResultsDirectory "$name-restore.exitcode"), [string]$rc, $encoding)
        if ($rc -ne 0) { $restoreFailed = $true }
        foreach ($mode in @('inventory', 'vulnerable')) {
            $arguments = @('package', 'list', '--project', $target.Path, '--no-restore', '--include-transitive', '--format', 'json', '--output-version', '1')
            if ($mode -eq 'vulnerable') { $arguments += @('--vulnerable', '--source', 'https://api.nuget.org/v3/index.json') }
            $jsonPath = Join-Path $ResultsDirectory "$name-$mode.json"
            & dotnet @arguments 1> $jsonPath 2> (Join-Path $ResultsDirectory "$name-$mode.stderr.log")
            $rc = $LASTEXITCODE
            [IO.File]::WriteAllText((Join-Path $ResultsDirectory "$name-$mode.exitcode"), [string]$rc, $encoding)
            $ErrorActionPreference = 'Stop'
            if ($rc -ne 0) { throw "Package $mode failed ($name), exit $rc. Inspect $ResultsDirectory" }
        }
        $inventory = Get-AuditReport (Join-Path $ResultsDirectory "$name-inventory.json") $target.Projects 'inventory' $null $workspaceRoot
        $vulnerable = Get-AuditReport (Join-Path $ResultsDirectory "$name-vulnerable.json") $target.Projects 'vulnerable' $inventory $workspaceRoot
        $packageCount += $inventory.PackageOccurrences
        $versions += $inventory.PackageVersions
        $vulnerabilities += @($inventory.Vulnerabilities) + @($vulnerable.Vulnerabilities)
    }
    # Recheck the required index artifact before emitting a success marker.
    Assert-AuditIndex (Join-Path $ResultsDirectory 'vulnerability-index.json')
    $summary.packageOccurrences = $packageCount
    $summary.uniquePackageVersions = @($versions | Sort-Object -Unique).Count
    $summary.vulnerabilities = @($vulnerabilities)
    $summary.restoreSucceeded = -not $restoreFailed
    $summary.reportsValidated = $true
    if ($restoreFailed -or $vulnerabilities.Count -gt 0) { throw 'Audit did not pass: inspect restore logs and advisory reports. Dependencies were not changed.' }
    $summary.completed = $true
    $exitCode = 0
}
catch {
    # Messages generated by this procedure / NuGet contain no supplied application credentials.
    $summary.failure = $_.Exception.Message
    Write-Output "Dependency audit incomplete or failed: $($summary.failure)"
}
finally {
    Pop-Location
    $summary | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $ResultsDirectory 'summary.json') -Encoding UTF8
    [IO.File]::WriteAllText((Join-Path $ResultsDirectory 'audit.exitcode'), [string]$exitCode, $encoding)
    Write-Output "Dependency audit exit code: $exitCode; artifacts: $ResultsDirectory"
}
exit $exitCode
