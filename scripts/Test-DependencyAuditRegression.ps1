# Offline subprocess replay. The actual audit script and its validator are never mocked.
param([string]$ReferenceDirectory, [string]$ResultsDirectory, [string]$Scenario)
$ErrorActionPreference = 'Stop'
$workspace = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$fixtures = Join-Path $PSScriptRoot 'fixtures/dependency-audit-v1'
if (-not $ReferenceDirectory) { $ReferenceDirectory = $fixtures }
$ReferenceDirectory = (Resolve-Path $ReferenceDirectory).Path
if (-not $ResultsDirectory) {
    $run = (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $ResultsDirectory = Join-Path $workspace ('.local/8a-nuget-regression-results/' + $run)
}

if ($Scenario) {
    # A fresh child process isolates function replacements and global state on PS5.1 and PS7.
    $state = [pscustomobject]@{
        Scenario = $Scenario; Results = $ResultsDirectory; Workspace = $workspace
        Reports = @{}; Graphs = @(); MetadataCalls = 0; RestoreCalls = 0; QueryCalls = 0
        Index = [IO.File]::ReadAllText((Join-Path $fixtures 'vulnerability-index.json'))
    }
    foreach ($file in @('solution-inventory.json', 'solution-vulnerable.json', 'query-analysis-inventory.json', 'query-analysis-vulnerable.json')) {
        $report = Get-Content -LiteralPath (Join-Path $ReferenceDirectory $file) -Raw | ConvertFrom-Json
        foreach ($project in $report.projects) {
            $path = $project.path.Replace('\', '/')
            # Versioned fixtures use relative paths; historical reports use their recorded root.
            if ($path.StartsWith('C:/FinanceFlow/', [StringComparison]::OrdinalIgnoreCase)) { $path = $path.Substring('C:/FinanceFlow/'.Length) }
            if ([IO.Path]::IsPathRooted($path)) { throw 'Reference reports must use the fixture root or the recorded FinanceFlow root.' }
            $project.path = [IO.Path]::GetFullPath((Join-Path $workspace $path))
        }
        $state.Reports.Add($file, $report)
    }
    $state.Graphs = @(Get-Content (Join-Path $fixtures 'restored-graphs.json') -Raw | ConvertFrom-Json)
    # PS5.1 does not enumerate the root JSON array through the pipeline.
    if ($state.Graphs.Count -eq 1 -and $state.Graphs[0] -is [Array]) { $state.Graphs = $state.Graphs[0] }
    $inventory = $state.Reports['solution-inventory.json']
    $vulnerable = $state.Reports['solution-vulnerable.json']
    $packageProject = $inventory.projects | Where-Object { $_.frameworks[0].topLevelPackages.Count -gt 0 } | Select-Object -First 1
    $emptyProject = $inventory.projects | Where-Object { -not $_.frameworks[0].topLevelPackages -and -not $_.frameworks[0].transitivePackages } | Select-Object -First 1
    if ($null -eq $packageProject -or $null -eq $emptyProject) { throw 'Offline reference requires both packaged and dependency-free projects.' }

    switch ($Scenario) {
        'missing-projects' { $vulnerable.PSObject.Properties.Remove('projects') }
        'missing-project' { $vulnerable.projects = @($vulnerable.projects | Select-Object -Skip 1) }
        'partial-projects' { $vulnerable.projects = @($vulnerable.projects | Select-Object -First 1) }
        'duplicate-project' { $vulnerable.projects = @($vulnerable.projects) + @($vulnerable.projects[0]) }
        'unexpected-project' { $vulnerable.projects[0].path = Join-Path $workspace 'unexpected/FinanceFlow.Api/FinanceFlow.Api.csproj' }
        'missing-framework' { $packageProject.PSObject.Properties.Remove('frameworks') }
        'invalid-packages' { $packageProject.frameworks[0].topLevelPackages = [pscustomobject]@{ id = 'Not.An.Array' } }
        'omitted-package' { $packageProject.frameworks[0].transitivePackages = @($packageProject.frameworks[0].transitivePackages | Select-Object -Skip 1) }
        'unsupported-version' { $vulnerable.version = 99 }
        'invalid-source' { $vulnerable.sources = @('https://example.invalid/not-a-feed') }
        'query-warning' { $vulnerable | Add-Member problems @([pscustomobject]@{ level = 'warning'; text = 'NU1900 synthetic query warning' }) -Force }
        'empty-project-array' { $vulnerable.projects = @() }
        'duplicate-framework' { $packageProject.frameworks = @($packageProject.frameworks) + @($packageProject.frameworks[0]) }
        'unexpected-framework' { $packageProject.frameworks[0].framework = 'net999.0' }
        'duplicate-package' { $packageProject.frameworks[0].topLevelPackages = @($packageProject.frameworks[0].topLevelPackages) + @($packageProject.frameworks[0].topLevelPackages[0]) }
        'missing-requested-version' { $packageProject.frameworks[0].topLevelPackages[0].PSObject.Properties.Remove('requestedVersion') }
        'tool-incomplete' { $state.Reports['query-analysis-vulnerable.json'].projects = @() }
        'relative-paths' {
            foreach ($report in $state.Reports.Values) {
                foreach ($project in $report.projects) { $project.path = $project.path.Substring($workspace.Length + 1).Replace('\', '/') }
            }
        }
        'legitimate-empty-project' {
            $emptyProject.frameworks[0] | Add-Member topLevelPackages @() -Force
            $emptyProject.frameworks[0] | Add-Member transitivePackages @() -Force
        }
    }
    if ($Scenario -in @('mismatched-vulnerability', 'known-vulnerability', 'invalid-advisory', 'missing-advisory-url')) {
        $original = $packageProject.frameworks[0].topLevelPackages[0]
        $advisory = [pscustomobject]@{ severity = 'High'; advisoryurl = 'https://example.invalid/synthetic-advisory' }
        if ($Scenario -eq 'invalid-advisory') { $advisory.severity = 'unknown' }
        if ($Scenario -eq 'missing-advisory-url') { $advisory.PSObject.Properties.Remove('advisoryurl') }
        $package = [pscustomobject]@{ id = $original.id; requestedVersion = $original.requestedVersion; resolvedVersion = $original.resolvedVersion; vulnerabilities = @($advisory) }
        if ($Scenario -eq 'mismatched-vulnerability') { $package.resolvedVersion = '999.0.0' }
        $target = $vulnerable.projects | Where-Object { $_.path -eq $packageProject.path }
        $target | Add-Member frameworks @([pscustomobject]@{ framework = $packageProject.frameworks[0].framework; topLevelPackages = @($package) }) -Force
    }
    $global:FinanceFlowAuditReplay = $state
    function Invoke-WebRequest {
        if ($global:FinanceFlowAuditReplay.Scenario -eq 'source-unavailable') { throw 'Synthetic vulnerability source unavailable.' }
        if ($global:FinanceFlowAuditReplay.Scenario -eq 'invalid-index') { return [pscustomobject]@{ Content = '{}' } }
        if ($global:FinanceFlowAuditReplay.Scenario -in @('offset-index-timestamp', 'invalid-index-timestamp', 'numeric-index-timestamp')) {
            $entries = @($global:FinanceFlowAuditReplay.Index | ConvertFrom-Json)
            if ($entries.Count -eq 1 -and $entries[0] -is [Array]) { $entries = $entries[0] }
            $entries[0].'@updated' = switch ($global:FinanceFlowAuditReplay.Scenario) {
                'offset-index-timestamp' { '2026-11-27T23:35:11.2493577+03:00' }
                'invalid-index-timestamp' { 'not-a-timestamp' }
                'numeric-index-timestamp' { 123 }
            }
            # Enumerate elements to avoid PS5.1 serializing the JSON array's wrapper.
            return [pscustomobject]@{ Content = ($entries | ConvertTo-Json -Depth 8) }
        }
        if ($global:FinanceFlowAuditReplay.Scenario -eq 'single-entry-index') {
            $entry = ($global:FinanceFlowAuditReplay.Index | ConvertFrom-Json)[0]
            return [pscustomobject]@{ Content = ('[' + ($entry | ConvertTo-Json -Depth 8) + ']') }
        }
        return [pscustomobject]@{ Content = $global:FinanceFlowAuditReplay.Index }
    }
    function dotnet {
        $state = $global:FinanceFlowAuditReplay
        $global:LASTEXITCODE = 0
        if ($args[0] -eq '--version') {
            if ($state.Scenario -ne 'empty-sdk') { '10.0.404 (offline subprocess replay)' }
            return
        }
        if ($args[0] -eq 'msbuild') {
            $state.MetadataCalls++
            $projectPath = $args[1]
            $graph = $state.Graphs | Where-Object { [IO.Path]::GetFullPath((Join-Path $state.Workspace $_.path)) -eq $projectPath }
            if ($null -eq $graph) { throw 'Project metadata is not in the offline fixture.' }
            $assetPath = Join-Path $state.Results ("graph-$($state.MetadataCalls).json")
            [IO.File]::WriteAllText($assetPath, ($graph.assets | ConvertTo-Json -Depth 30), [Text.UTF8Encoding]::new($false))
            if ($state.Scenario -eq 'missing-assets') { Remove-Item -LiteralPath $assetPath }
            @{ Properties = @{ TargetFramework = $graph.frameworks[0]; TargetFrameworks = ($graph.frameworks -join ';'); ProjectAssetsFile = $assetPath } } | ConvertTo-Json -Depth 6
            return
        }
        if ($args[0] -eq 'restore') {
            $state.RestoreCalls++
            if ($state.Scenario -eq 'restore-failed') { $global:LASTEXITCODE = 17 }
            return
        }
        if ($args[0] -ne 'package' -or $args[1] -ne 'list') { throw 'Unexpected subprocess requested by audit.' }
        $state.QueryCalls++
        $projectArgument = [array]::IndexOf($args, '--project')
        $target = if ($args[$projectArgument + 1] -eq 'FinanceFlow.slnx') { 'solution' } else { 'query-analysis' }
        $mode = if ('--vulnerable' -in $args) { 'vulnerable' } else { 'inventory' }
        if ($state.Scenario -eq 'query-failed' -or ($state.Scenario -eq 'tool-query-failed' -and $target -eq 'query-analysis')) { $global:LASTEXITCODE = 18; return }
        if ($target -eq 'solution' -and $mode -eq 'vulnerable') {
            switch ($state.Scenario) {
                'empty-object' { '{}'; return }
                'null-report' { 'null'; return }
                'array-report' { '[' + ($state.Reports['solution-vulnerable.json'] | ConvertTo-Json -Depth 40) + ']'; return }
                'malformed-json' { '{'; return }
                'missing-artifact' { Remove-Item -LiteralPath (Join-Path $state.Results 'solution-inventory.json') }
            }
        }
        $state.Reports["$target-$mode.json"] | ConvertTo-Json -Depth 40
    }
    & (Join-Path $PSScriptRoot 'Test-DependencyAudit.ps1') -ResultsDirectory $ResultsDirectory
    exit $LASTEXITCODE
}

if ((Test-Path -LiteralPath $ResultsDirectory) -and @(Get-ChildItem $ResultsDirectory -Force).Count -gt 0) {
    throw 'Regression results directory must be new or empty; historical artifacts were preserved.'
}
$null = New-Item -ItemType Directory -Path $ResultsDirectory -Force
$ResultsDirectory = (Resolve-Path $ResultsDirectory).Path
$expectedPackageCount = 0
$expectedVersions = @()
foreach ($file in @('solution-inventory.json', 'query-analysis-inventory.json')) {
    $report = Get-Content -LiteralPath (Join-Path $ReferenceDirectory $file) -Raw | ConvertFrom-Json
    foreach ($project in $report.projects) {
        foreach ($framework in $project.frameworks) {
            foreach ($package in @($framework.topLevelPackages) + @($framework.transitivePackages)) {
                if ($null -ne $package) { $expectedPackageCount++; $expectedVersions += $package.id.ToLowerInvariant() + '@' + $package.resolvedVersion }
            }
        }
    }
}
$expectedUniqueVersions = @($expectedVersions | Sort-Object -Unique).Count
$cases = @(
    'real-complete', 'empty-object', 'malformed-json', 'missing-artifact', 'missing-projects',
    'missing-project', 'partial-projects', 'duplicate-project', 'unexpected-project', 'missing-framework',
    'invalid-packages', 'omitted-package', 'mismatched-vulnerability', 'known-vulnerability',
    'source-unavailable', 'restore-failed', 'query-failed', 'legitimate-empty-project', 'tool-query-failed',
    'unsupported-version', 'invalid-advisory', 'invalid-source', 'missing-assets', 'invalid-index',
    'null-report', 'empty-project-array', 'duplicate-framework', 'unexpected-framework', 'missing-advisory-url', 'duplicate-package',
    'relative-paths', 'single-entry-index', 'tool-incomplete', 'missing-requested-version', 'array-report', 'query-warning', 'empty-sdk',
    'offset-index-timestamp', 'invalid-index-timestamp', 'numeric-index-timestamp'
)
$diagnostics = @{
    'empty-object' = 'version'; 'malformed-json' = 'JSON'; 'missing-artifact' = 'missing'
    'missing-projects' = 'projects'; 'missing-project' = 'project missing'; 'partial-projects' = 'project missing'
    'duplicate-project' = 'Duplicate project'; 'unexpected-project' = 'Unexpected project'; 'missing-framework' = 'framework'
    'invalid-packages' = 'array'; 'omitted-package' = 'coverage'; 'mismatched-vulnerability' = 'differs from inventory'
    'known-vulnerability' = 'Audit did not pass'; 'source-unavailable' = 'source unavailable'; 'restore-failed' = 'Audit did not pass'
    'query-failed' = 'Package inventory failed'; 'tool-query-failed' = 'query-analysis'; 'unsupported-version' = 'version'
    'invalid-advisory' = 'severity'; 'invalid-source' = 'source'; 'missing-assets' = 'missing'; 'invalid-index' = 'index'
    'null-report' = 'object'; 'empty-project-array' = 'project missing'; 'duplicate-framework' = 'Duplicate framework'
    'unexpected-framework' = 'Unexpected framework'; 'missing-advisory-url' = 'advisoryurl'; 'duplicate-package' = 'Duplicate package'
    'tool-incomplete' = 'project missing'; 'missing-requested-version' = 'requestedVersion'; 'array-report' = 'object'
    'query-warning' = 'reported problems'
    'empty-sdk' = 'SDK version'
    'invalid-index-timestamp' = 'Invalid vulnerability index update timestamp'
    'numeric-index-timestamp' = '@updated must be a nonempty string'
}
$hostExecutable = (Get-Process -Id $PID).Path
Write-Output "Dependency audit regression runtime: PowerShell $($PSVersionTable.PSVersion); $([Environment]::OSVersion.Platform)"
$results = @()
foreach ($case in $cases) {
    $caseDirectory = Join-Path $ResultsDirectory $case
    $previous = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        & $hostExecutable -NoProfile -File $PSCommandPath -Scenario $case -ReferenceDirectory $ReferenceDirectory -ResultsDirectory $caseDirectory *> (Join-Path $ResultsDirectory ($case + '.log'))
        $code = $LASTEXITCODE
    } finally { $ErrorActionPreference = $previous }
    $successExpected = $case -in @('real-complete', 'legitimate-empty-project', 'relative-paths', 'single-entry-index', 'offset-index-timestamp')
    $summaryPath = Join-Path $caseDirectory 'summary.json'
    $summary = if (Test-Path -LiteralPath $summaryPath) { Get-Content $summaryPath -Raw | ConvertFrom-Json } else { $null }
    $recordedCode = Join-Path $caseDirectory 'audit.exitcode'
    $valid = $null -ne $summary -and (Test-Path -LiteralPath $recordedCode)
    if ($valid) { $valid = [int]([IO.File]::ReadAllText($recordedCode).Trim()) -eq $code }
    if ($successExpected) {
        $valid = $valid -and $code -eq 0 -and $summary.completed -eq $true -and $summary.reportsValidated -eq $true
        $valid = $valid -and $summary.packageOccurrences -eq $expectedPackageCount -and $summary.uniquePackageVersions -eq $expectedUniqueVersions
    } else {
        $valid = $valid -and $code -ne 0 -and $summary.completed -eq $false -and -not [string]::IsNullOrWhiteSpace($summary.failure)
        $valid = $valid -and $summary.failure -match $diagnostics[$case]
    }
    if ($case -eq 'known-vulnerability') { $valid = $valid -and @($summary.vulnerabilities).Count -gt 0 }
    $results += [pscustomobject]@{ scenario = $case; expectedSuccess = $successExpected; exitCode = $code; completed = $summary.completed; passed = [bool]$valid; diagnostic = $summary.failure }
    Write-Output "$case -> exit $code; regression passed=$valid"
    if (-not $valid) {
        $failure = if ($null -ne $summary -and $summary.failure) { $summary.failure } else { 'No audit failure diagnostic was recorded.' }
        Write-Output "  diagnostic: $failure"
        Write-Output "  expected success=$successExpected; completed=$($summary.completed); reportsValidated=$($summary.reportsValidated); log: $(Join-Path $ResultsDirectory ($case + '.log'))"
    }
}
$passed = @($results | Where-Object { $_.passed }).Count
[pscustomobject]@{ runtime = $PSVersionTable.PSVersion.ToString(); reference = $ReferenceDirectory; total = $cases.Count; passed = $passed; failed = $cases.Count - $passed; cases = $results } |
    ConvertTo-Json -Depth 10 | Set-Content (Join-Path $ResultsDirectory 'regression-summary.json') -Encoding UTF8
Write-Output "Offline dependency audit regression: $passed/$($cases.Count); artifacts: $ResultsDirectory"
if ($passed -ne $cases.Count) { exit 1 }
exit 0
