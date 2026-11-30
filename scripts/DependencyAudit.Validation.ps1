# Format-specific integrity checks for dotnet package list --output-version 1.
# No network, restores, builds or mutations are performed by these functions.
function Read-AuditJson([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Required audit artifact is missing: $Path" }
    try {
        $text = [IO.File]::ReadAllText($Path)
        if ([string]::IsNullOrWhiteSpace($text)) { throw 'empty' }
        $value = ConvertFrom-Json -InputObject $text -ErrorAction Stop
        # PS7 enumerates root arrays; PS5.1 retains them. Preserve JSON shape in both.
        if ($text.TrimStart().StartsWith('[')) {
            if ($null -eq $value) { $value = @() } else { $value = @($value) }
        }
    } catch { throw "Invalid or empty JSON artifact: $Path" }
    return ,$value
}

function Assert-AuditObject($Value, [string]$Label) {
    if ($null -eq $Value -or $Value -isnot [pscustomobject]) { throw "$Label must be a JSON object." }
}

function Get-AuditArray($Object, [string]$Property, [string]$Label, [switch]$Optional) {
    $field = $Object.PSObject.Properties[$Property]
    if ($null -eq $field -and $Optional) { return ,@() }
    if ($null -eq $field -or $null -eq $field.Value -or $field.Value -isnot [Array]) {
        throw "$Label.$Property must be an array."
    }
    return ,$field.Value
}

function Get-AuditString($Object, [string]$Property, [string]$Label) {
    $field = $Object.PSObject.Properties[$Property]
    if ($null -eq $field -or $field.Value -isnot [string] -or [string]::IsNullOrWhiteSpace($field.Value)) {
        throw "$Label.$Property must be a nonempty string."
    }
    return $field.Value
}

function Get-AuditPath([string]$Path, [string]$BaseDirectory) {
    if ([string]::IsNullOrWhiteSpace($Path)) { throw 'Project path is missing.' }
    $normalized = $Path.Replace('\', [IO.Path]::DirectorySeparatorChar).Replace('/', [IO.Path]::DirectorySeparatorChar)
    if (-not [IO.Path]::IsPathRooted($normalized)) { $normalized = Join-Path $BaseDirectory $normalized }
    return [IO.Path]::GetFullPath($normalized)
}

function New-AuditPathMap {
    $comparer = if ([IO.Path]::DirectorySeparatorChar -eq '\') { [StringComparer]::OrdinalIgnoreCase } else { [StringComparer]::Ordinal }
    return ,([Collections.Generic.Dictionary[string,object]]::new($comparer))
}

function Get-AuditExpectedProjects([string]$SolutionPath, [string]$ToolPath) {
    $document = [xml][IO.File]::ReadAllText($SolutionPath)
    $baseDirectory = Split-Path -Parent $SolutionPath
    $projects = New-AuditPathMap
    foreach ($node in $document.SelectNodes('/Solution//Project')) {
        $path = Get-AuditPath $node.GetAttribute('Path') $baseDirectory
        if (-not (Test-Path -LiteralPath $path -PathType Leaf) -or $projects.ContainsKey($path)) {
            throw "Missing or duplicate project in solution: $path"
        }
        $projects.Add($path, $null)
    }
    if ($projects.Count -eq 0) { throw 'The solution does not declare any projects.' }
    $tool = Get-AuditPath $ToolPath $baseDirectory
    if (-not (Test-Path -LiteralPath $tool -PathType Leaf)) { throw "Independent tool project is missing: $tool" }
    return [pscustomobject]@{ Solution = $projects; Tool = $tool }
}

function Get-AuditProjectMetadata([string]$Path, [string]$ProjectPath) {
    $data = Read-AuditJson $Path
    Assert-AuditObject $data 'MSBuild metadata'
    Assert-AuditObject $data.Properties 'MSBuild properties'
    $single = $data.Properties.TargetFramework
    $multiple = $data.Properties.TargetFrameworks
    $frameworks = if (-not [string]::IsNullOrWhiteSpace($multiple)) { @($multiple.Split(';')) } else { @($single) }
    if ($frameworks.Count -eq 0 -or @($frameworks | Where-Object { [string]::IsNullOrWhiteSpace($_) }).Count -gt 0 -or
        @($frameworks | Sort-Object -Unique).Count -ne $frameworks.Count) { throw "Invalid target frameworks: $ProjectPath" }
    $assets = Get-AuditString $data.Properties 'ProjectAssetsFile' 'MSBuild properties'
    return [pscustomobject]@{ Frameworks = $frameworks; AssetsPath = (Get-AuditPath $assets (Split-Path $ProjectPath)) }
}

function Assert-AuditIndex([string]$Path) {
    $data = Read-AuditJson $Path
    if ($data -isnot [Array] -or $data.Count -eq 0) { throw 'Vulnerability index must be a nonempty array.' }
    foreach ($entry in $data) {
        Assert-AuditObject $entry 'Vulnerability index entry'
        $null = Get-AuditString $entry '@name' 'Vulnerability index entry'
        $address = Get-AuditString $entry '@id' 'Vulnerability index entry'
        Assert-AuditHttps $address 'Vulnerability index address'
        # ConvertFrom-Json retains strings on PS5.1, but PS7 can parse ISO timestamps.
        # Accept only those date types for this field; other JSON strings stay strict.
        $updated = $entry.PSObject.Properties['@updated']
        if ($null -ne $updated -and ($updated.Value -is [DateTime] -or $updated.Value -is [DateTimeOffset])) {
            $timestamp = $updated.Value.ToString('O', [Globalization.CultureInfo]::InvariantCulture)
        } else {
            $timestamp = Get-AuditString $entry '@updated' 'Vulnerability index entry'
        }
        $parsed = [DateTimeOffset]::MinValue
        if (-not [DateTimeOffset]::TryParse($timestamp, [ref]$parsed)) { throw 'Invalid vulnerability index update timestamp.' }
    }
}

function Assert-AuditHttps([string]$Address, [string]$Label) {
    $uri = $null
    if (-not [Uri]::TryCreate($Address, [UriKind]::Absolute, [ref]$uri) -or $uri.Scheme -ne 'https' -or
        [string]::IsNullOrWhiteSpace($uri.Host) -or $uri.UserInfo) { throw "$Label must be an absolute HTTPS URL without credentials." }
}

function Get-AuditAssetsPackages($Metadata, [string]$ProjectPath) {
    $assets = Read-AuditJson $Metadata.AssetsPath
    Assert-AuditObject $assets 'Restored assets'
    if (($assets.version -isnot [int] -and $assets.version -isnot [long]) -or $assets.version -ne 4) { throw "Unsupported restored assets format: $ProjectPath" }
    Assert-AuditObject $assets.targets 'Restored assets targets'
    $result = @{}
    foreach ($framework in $Metadata.Frameworks) {
        $target = $assets.targets.PSObject.Properties[$framework]
        if ($null -eq $target) { throw "Restored framework is missing: $ProjectPath ($framework)" }
        Assert-AuditObject $target.Value 'Restored framework'
        $packages = @{}
        foreach ($item in $target.Value.PSObject.Properties) {
            Assert-AuditObject $item.Value 'Restored library'
            if ($item.Value.type -notin @('package', 'project')) { throw "Invalid restored library type: $ProjectPath ($framework)" }
            if ($item.Value.type -eq 'package') {
                $split = $item.Name.LastIndexOf('/')
                if ($split -lt 1) { throw "Invalid restored package identity: $ProjectPath" }
                $id = $item.Name.Substring(0, $split)
                $version = $item.Name.Substring($split + 1)
                $packages.Add($id, $version)
            }
        }
        $result.Add($framework, $packages)
    }
    return ,$result
}

function Get-AuditReport([string]$Path, $ExpectedProjects, [string]$Mode, $Inventory, [string]$BaseDirectory) {
    $report = Read-AuditJson $Path
    Assert-AuditObject $report 'Package report'
    if (($report.version -isnot [int] -and $report.version -isnot [long]) -or $report.version -ne 1) {
        throw "Unsupported or missing report version: $Path"
    }
    $parameters = (Get-AuditString $report 'parameters' 'Package report').Trim() -split '\s+'
    $required = if ($Mode -eq 'inventory') { @('--include-transitive') } else { @('--include-transitive', '--vulnerable') }
    if (@(Compare-Object ($parameters | Sort-Object) ($required | Sort-Object)).Count -gt 0) { throw "Unexpected report parameters: $Path" }
    if ($Mode -eq 'vulnerable') {
        $sources = Get-AuditArray $report 'sources' 'Package report'
        if ($sources.Count -ne 1 -or $sources[0] -cne 'https://api.nuget.org/v3/index.json') { throw "Unexpected vulnerability source: $Path" }
    }
    # The official v1 renderer emits warnings/errors under "problems", not only "logs".
    $problems = Get-AuditArray $report 'problems' 'Package report' -Optional
    if ($problems.Count -gt 0) { throw "Package query reported problems; no complete audit can be inferred: $Path" }
    foreach ($log in (Get-AuditArray $report 'logs' 'Package report' -Optional)) {
        Assert-AuditObject $log 'Report diagnostic'
        $level = Get-AuditString $log 'level' 'Report diagnostic'
        if ($level -notin @('Information', 'Info', 'Debug', 'Trace')) { throw "Package query reported a warning/error or unknown diagnostic level: $Path" }
    }
    $projects = Get-AuditArray $report 'projects' 'Package report'
    $seen = New-AuditPathMap
    $vulnerabilities = @()
    $count = 0
    $versions = @()
    foreach ($project in $projects) {
        Assert-AuditObject $project 'Project report'
        $rawPath = Get-AuditString $project 'path' 'Project report'
        $projectPath = Get-AuditPath $rawPath $BaseDirectory
        if (-not $ExpectedProjects.ContainsKey($projectPath)) { throw "Unexpected project: $projectPath" }
        if ($seen.ContainsKey($projectPath)) { throw "Duplicate project: $projectPath" }
        $metadata = $ExpectedProjects[$projectPath]
        $frameworks = Get-AuditArray $project 'frameworks' "Project $projectPath" -Optional:($Mode -eq 'vulnerable')
        $projectPackages = @{}
        foreach ($framework in $frameworks) {
            Assert-AuditObject $framework "Framework in $projectPath"
            $name = Get-AuditString $framework 'framework' "Framework in $projectPath"
            if ($name -cnotin $metadata.Frameworks) { throw "Unexpected framework: $projectPath ($name)" }
            if ($projectPackages.ContainsKey($name)) { throw "Duplicate framework: $projectPath ($name)" }
            $allPackages = @{}
            foreach ($bucket in @('topLevelPackages', 'transitivePackages')) {
                foreach ($package in (Get-AuditArray $framework $bucket "Packages in $projectPath ($name)" -Optional)) {
                    Assert-AuditObject $package 'Package'
                    $id = Get-AuditString $package 'id' 'Package'
                    $version = Get-AuditString $package 'resolvedVersion' 'Package'
                    if ($bucket -eq 'topLevelPackages') { $null = Get-AuditString $package 'requestedVersion' 'Package' }
                    if ($id -notmatch '^[A-Za-z0-9_.-]{1,100}$' -or $version -notmatch '^\d+(\.\d+){1,3}(-[0-9A-Za-z][0-9A-Za-z.-]*)?(\+[0-9A-Za-z][0-9A-Za-z.-]*)?$') { throw "Invalid package identity/version: $projectPath ($name)" }
                    if ($allPackages.ContainsKey($id)) { throw "Duplicate package: $projectPath ($name) $id" }
                    $allPackages.Add($id, [pscustomobject]@{ Version = $version; Bucket = $bucket })
                    if ($Mode -eq 'inventory') { $count++; $versions += $id.ToLowerInvariant() + '@' + $version }
                    if ($Mode -eq 'vulnerable') {
                        $known = $Inventory.Projects[$projectPath][$name][$id]
                        if ($null -eq $known -or $known.Version -cne $version -or $known.Bucket -ne $bucket) { throw "Vulnerability package differs from inventory: $projectPath ($name) $id" }
                    }
                    $advisories = Get-AuditArray $package 'vulnerabilities' "Package $id" -Optional:($Mode -eq 'inventory')
                    if ($Mode -eq 'vulnerable' -and $advisories.Count -eq 0) { throw "Vulnerable package has no advisories: $projectPath ($name) $id" }
                    foreach ($advisory in $advisories) {
                        Assert-AuditObject $advisory "Advisory for $id"
                        $severity = Get-AuditString $advisory 'severity' "Advisory for $id"
                        if ($severity -notin @('Low', 'Moderate', 'High', 'Critical')) { throw "Invalid advisory severity: $projectPath ($name) $id" }
                        $url = Get-AuditString $advisory 'advisoryurl' "Advisory for $id"
                        Assert-AuditHttps $url 'Advisory'
                        $vulnerabilities += [pscustomobject]@{ project = $projectPath; package = $id; version = $version; severity = $severity; advisory = $url }
                    }
                }
            }
            $projectPackages.Add($name, $allPackages)
        }
        if ($Mode -eq 'inventory') {
            $graph = Get-AuditAssetsPackages $metadata $projectPath
            foreach ($name in $metadata.Frameworks) {
                if (-not $projectPackages.ContainsKey($name)) { throw "Required framework missing: $projectPath ($name)" }
                $packages = $projectPackages[$name]
                if ($packages.Count -ne $graph[$name].Count) { throw "Inventory package coverage differs from restored graph: $projectPath ($name)" }
                foreach ($id in $graph[$name].Keys) {
                    if (-not $packages.ContainsKey($id) -or $packages[$id].Version -cne $graph[$name][$id]) { throw "Inventory package missing or changed: $projectPath ($name) $id" }
                }
            }
        }
        $seen.Add($projectPath, $projectPackages)
    }
    foreach ($projectPath in $ExpectedProjects.Keys) {
        if (-not $seen.ContainsKey($projectPath)) { throw "Required project missing: $projectPath" }
    }
    return [pscustomobject]@{ Projects = $seen; PackageOccurrences = $count; PackageVersions = $versions; Vulnerabilities = $vulnerabilities }
}
