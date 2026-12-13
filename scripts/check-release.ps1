#Requires -Version 7.0

<#
.SYNOPSIS
Runs the non-destructive Big BiS List release gate.

.DESCRIPTION
Validates release metadata, the Python and Lua 5.1 toolchain, tests, generated
data, canonical data, and scrape coverage from the repository root. Pass
-FullData for the snapshot, requirements, item-corpus, suffix, and
recommendation audits required before publishing a release.

.PARAMETER Version
The plain numeric release version, for example 0.12.0.

.PARAMETER PythonPath
Optional Python executable path or command name. The interpreter must be
Python 3.10 or newer and have the dependencies declared in pyproject.toml.

.PARAMETER FullData
Runs every committed-snapshot and generated-recommendation audit for the client. This switch
is required by the release process before tagging.
.PARAMETER Flavor
The selected client. Anniversary data checks require an explicit selection.
.PARAMETER BaselineTag
A live-tested Forever tag for a data-only patch. Ordinary release candidates
require recorded live acceptance for their own artifacts.
.PARAMETER LocalForeverPrerelease
Runs the required Mac Forever FullData checks. Isolated numerical timing
misses are diagnostic. Executable and UI coverage continue independently.
.PARAMETER HostedForeverPrerelease
Runs the hosted Forever FullData checks for a local installation. Retains
strict timing results and defers exhaustive executable and UI coverage.
.PARAMETER ForeverWorker
GitHub Actions only. Collect one disjoint portion of FullData or evaluate
the verified aggregate. A worker never emits a release verdict.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$')]
    [string]$Version,

    [string]$PythonPath,

    [switch]$FullData,

    [ValidateSet("forever", "anniversary")]
    [string]$Flavor = "forever",

    [ValidatePattern('^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$')]
    [string]$BaselineTag,

    [switch]$LocalForeverPrerelease,

    [switch]$HostedForeverPrerelease,

    [ValidatePattern('^[a-z]+$')]
    [string]$ForeverWorker
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Get-ExecutablePath {
    param(
        [Parameter(Mandatory = $true)][string]$Candidate
    )

    if (Test-Path -LiteralPath $Candidate -PathType Leaf) {
        return [System.IO.Path]::GetFullPath($Candidate)
    }

    $command = Get-Command $Candidate -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -First 1
    if ($command) {
        return $command.Source
    }

    return $null
}

function Get-ReleasePython {
    param(
        [string]$RequestedPath
    )

    $candidates = if ($RequestedPath) {
        @($RequestedPath)
    } else {
        @("python", "python3", "py")
    }

    foreach ($candidate in $candidates) {
        $executable = Get-ExecutablePath -Candidate $candidate
        if (-not $executable) {
            continue
        }

        $versionText = & $executable -c "import sys; print('.'.join(map(str, sys.version_info[:3]))); raise SystemExit(0 if sys.version_info >= (3, 10) else 1)" 2>$null
        if ($LASTEXITCODE -eq 0) {
            Write-Host "Python: $executable ($versionText)"
            return $executable
        }
    }

    if ($RequestedPath) {
        throw "PythonPath '$RequestedPath' is unavailable or is older than Python 3.10."
    }
    throw "Python 3.10 or newer was not found. Pass -PythonPath with the release environment's Python executable."
}

function Get-LuaTool {
    param(
        [Parameter(Mandatory = $true)][string]$Label,
        [Parameter(Mandatory = $true)][string[]]$CommandNames,
        [Parameter(Mandatory = $true)][string[]]$KnownPaths,
        [Parameter(Mandatory = $true)][string[]]$ProbeArguments,
        [Parameter(Mandatory = $true)][string]$ExpectedPattern,
        [switch]$Optional
    )

    $candidates = [System.Collections.Generic.List[string]]::new()
    foreach ($name in $CommandNames) {
        $path = Get-ExecutablePath -Candidate $name
        if ($path -and -not $candidates.Contains($path)) {
            [void]$candidates.Add($path)
        }
    }
    foreach ($knownPath in $KnownPaths) {
        $path = Get-ExecutablePath -Candidate $knownPath
        if ($path -and -not $candidates.Contains($path)) {
            [void]$candidates.Add($path)
        }
    }

    foreach ($candidate in $candidates) {
        try { $probeOutput = & $candidate @ProbeArguments 2>&1 }
        catch { Write-Warning "${Label} could not launch at ${candidate}: $($_.Exception.Message)"; continue }
        $probeText = ($probeOutput | Out-String).Trim()
        if ($LASTEXITCODE -eq 0 -and $probeText -match $ExpectedPattern) {
            Write-Host "${Label}: $candidate"
            return $candidate
        }
    }

    if ($Optional) { return $null }
    throw "$Label for Lua 5.1 was not found. Install Lua 5.1 and ensure its runtime and compiler are available on PATH."
}

function Invoke-CheckedCommand {
    param(
        [Parameter(Mandatory = $true)][string]$Label,
        [Parameter(Mandatory = $true)][string]$Executable,
        [Parameter(Mandatory = $true)][string[]]$Arguments
    )

    Write-Host "`n== $Label =="
    & $Executable @Arguments
    $exitCode = $LASTEXITCODE
    if ($exitCode -ne 0) {
        throw "$Label failed with exit code $exitCode."
    }
}

function Get-DeclaredPythonRequirements {
    param(
        [Parameter(Mandatory = $true)][string]$PyprojectPath
    )

    $pyproject = Get-Content -Raw -LiteralPath $PyprojectPath
    $dependencyBlock = [regex]::Match(
        $pyproject,
        '(?ms)^\s*dependencies\s*=\s*\[(?<body>.*?)^\s*\]'
    )
    if (-not $dependencyBlock.Success) {
        throw "Could not read [project].dependencies from $PyprojectPath."
    }

    $requirements = [System.Collections.Generic.List[string]]::new()
    foreach ($match in [regex]::Matches($dependencyBlock.Groups['body'].Value, '"(?<requirement>[^"]+)"')) {
        [void]$requirements.Add($match.Groups['requirement'].Value)
    }
    return $requirements.ToArray()
}

function Test-PythonEnvironment {
    param(
        [Parameter(Mandatory = $true)][string]$PythonExecutable,
        [Parameter(Mandatory = $true)][string]$PyprojectPath
    )

    $requirements = @(Get-DeclaredPythonRequirements -PyprojectPath $PyprojectPath)
    if ($requirements.Count -gt 0) {
        $dependencyProbe = @'
import importlib.metadata as metadata
import sys

try:
    from packaging.requirements import Requirement
except ImportError:
    from pip._vendor.packaging.requirements import Requirement

problems = []
for requirement_text in sys.argv[1:]:
    requirement = Requirement(requirement_text)
    if requirement.marker and not requirement.marker.evaluate():
        continue
    try:
        installed = metadata.version(requirement.name)
    except metadata.PackageNotFoundError:
        problems.append(f"{requirement.name} is not installed")
        continue
    if requirement.specifier and not requirement.specifier.contains(installed, prereleases=True):
        problems.append(f"{requirement.name} {installed} does not satisfy {requirement.specifier}")
    else:
        print(f"{requirement.name}=={installed}")

if problems:
    print("Declared Python dependency preflight failed:", file=sys.stderr)
    for problem in problems:
        print(f"- {problem}", file=sys.stderr)
    raise SystemExit(1)
'@
        Invoke-CheckedCommand -Label "Declared Python dependency preflight" -Executable $PythonExecutable -Arguments (@("-c", $dependencyProbe) + $requirements)
    }

    Invoke-CheckedCommand -Label "Python dependency consistency" -Executable $PythonExecutable -Arguments @("-m", "pip", "check")
}

function Assert-GitReleaseState {
    param(
        [Parameter(Mandatory = $true)][string]$ReleaseVersion
    )

    $git = Get-ExecutablePath -Candidate "git"
    if (-not $git) {
        throw "Git was not found on PATH."
    }

    $insideWorkTree = & $git rev-parse --is-inside-work-tree
    if ($LASTEXITCODE -ne 0 -or $insideWorkTree.Trim() -ne "true") {
        throw "The release gate must run inside a Git worktree."
    }

    $statusLines = @(& $git status --porcelain=v1 --untracked-files=all)
    if ($LASTEXITCODE -ne 0) {
        throw "Could not inspect Git worktree state."
    }
    if ($statusLines.Count -gt 0) {
        $details = $statusLines -join [Environment]::NewLine
        throw "The release commit must have a clean worktree before running the gate:`n$details"
    }

    $prefixedTag = @(& $git tag --list "v$ReleaseVersion")
    if ($LASTEXITCODE -ne 0) {
        throw "Could not inspect Git tags."
    }
    if ($prefixedTag.Count -gt 0) {
        throw "Invalid prefixed release tag found: v$ReleaseVersion. Release tags must be plain numeric versions."
    }

    $existingTag = @(& $git tag --list $ReleaseVersion)
    if ($LASTEXITCODE -ne 0) {
        throw "Could not inspect Git tags."
    }
    if ($existingTag.Count -gt 0) {
        $tagCommit = (& $git rev-list -n 1 $ReleaseVersion).Trim()
        $headCommit = (& $git rev-parse HEAD).Trim()
        if ($LASTEXITCODE -ne 0 -or $tagCommit -ne $headCommit) {
            throw "Release tag $ReleaseVersion already exists on a different commit."
        }
        Write-Host "Release tag $ReleaseVersion already points at HEAD; validating the tagged commit."
    }
}

function Assert-VersionMetadata {
    param(
        [Parameter(Mandatory = $true)][string]$ReleaseVersion,
        [Parameter(Mandatory = $true)][string]$RepositoryRoot
    )

    $config = Get-Content -Raw -LiteralPath (Join-Path $RepositoryRoot "Config.lua")
    $configMatch = [regex]::Match($config, '(?m)^\s*version\s*=\s*"(?<version>\d+\.\d+\.\d+)"\s*$')
    if (-not $configMatch.Success -or $configMatch.Groups['version'].Value -ne $ReleaseVersion) {
        throw "Config.lua fallback version must be $ReleaseVersion."
    }

    $readme = Get-Content -Raw -LiteralPath (Join-Path $RepositoryRoot "README.md")
    $readmeVersions = @(
        @(
            [regex]::Matches($readme, '`(?<version>\d+\.\d+\.\d+)`')
            [regex]::Matches($readme, '(?m)-Version\s+(?<version>\d+\.\d+\.\d+)')
        ) |
            ForEach-Object { $_.Groups['version'].Value } |
            Sort-Object -Unique
    )
    if ($readmeVersions.Count -eq 0 -or $readmeVersions.Count -ne 1 -or $readmeVersions[0] -ne $ReleaseVersion) {
        $found = if ($readmeVersions.Count -gt 0) { $readmeVersions -join ", " } else { "none" }
        throw "README.md release references must consistently use $ReleaseVersion (found: $found)."
    }

    foreach ($tocName in @("BigBiSList.toc", "BigBiSList_Camelot.toc")) {
        $toc = Get-Content -Raw -LiteralPath (Join-Path $RepositoryRoot $tocName)
        if ($toc -notmatch '(?m)^##\s+Version:\s+@project-version@\s*$') {
            throw "$tocName must keep ## Version: @project-version@ for tag packaging."
        }
    }
}

function Assert-ReadmeDataCounts {
    param(
        [Parameter(Mandatory = $true)][object]$ValidationPayload,
        [Parameter(Mandatory = $true)][string]$ReadmePath
    )

    if (-not $ValidationPayload.ok) {
        throw "Canonical validation did not report an ok result."
    }

    $readme = Get-Content -Raw -LiteralPath $ReadmePath
    $countLabels = [ordered]@{
        classes = "classes"
        specs = "specs"
        phases = "phases"
        bis_lists = "BiS slot lists"
        items = "item records"
        item_stats = "item stat records"
        gems = "gem rows"
        enchants = "enchant rows"
        consumables = "consumable rows"
        leveling = "leveling rows"
        leveling_gear = "guide-backed leveling gear rows"
        leveling_recommendations = "computed leveling recommendations"
    }

    $errors = [System.Collections.Generic.List[string]]::new()
    foreach ($entry in $countLabels.GetEnumerator()) {
        $property = $ValidationPayload.summary.PSObject.Properties[$entry.Key]
        if (-not $property) {
            [void]$errors.Add("validator summary is missing '$($entry.Key)'")
            continue
        }

        $labelPattern = [regex]::Escape($entry.Value)
        $readmeMatch = [regex]::Match($readme, "(?m)^-\s+(?<count>[\d,]+)\s+$labelPattern\s*$")
        if (-not $readmeMatch.Success) {
            [void]$errors.Add("README is missing the '$($entry.Value)' count")
            continue
        }

        $publishedCount = [int64]::Parse($readmeMatch.Groups['count'].Value.Replace(",", ""))
        $canonicalCount = [int64]$property.Value
        if ($publishedCount -ne $canonicalCount) {
            [void]$errors.Add("$($entry.Value): README has $publishedCount, canonical data has $canonicalCount")
        }
    }

    if ($errors.Count -gt 0) {
        throw "README data counts do not match tools/validate_data.py --json:`n- $($errors -join "`n- ")"
    }
    Write-Host "README data counts match canonical validation."
}

function Invoke-CanonicalValidation {
    param(
        [Parameter(Mandatory = $true)][string]$PythonExecutable,
        [Parameter(Mandatory = $true)][string]$RepositoryRoot,
        [Parameter(Mandatory = $true)][string]$DataFlavor
    )

    Write-Host "`n== Canonical data validation =="
    $jsonText = & $PythonExecutable "tools/validate_data.py" "--flavor" $DataFlavor "--json" | Out-String
    $exitCode = $LASTEXITCODE
    Write-Host $jsonText.TrimEnd()
    if ($exitCode -ne 0) {
        throw "Canonical data validation failed with exit code $exitCode."
    }

    try {
        $payload = $jsonText | ConvertFrom-Json
    } catch {
        throw "Canonical validation did not return valid JSON: $($_.Exception.Message)"
    }
    if (-not $payload.ok) {
        throw "Canonical validation did not report success."
    }
    if ($DataFlavor -eq "anniversary") {
        Assert-ReadmeDataCounts -ValidationPayload $payload -ReadmePath (Join-Path $RepositoryRoot "README.md")
    }
}

function Invoke-LuaCompile {
    param(
        [AllowEmptyString()][string]$LuaCompiler,
        [Parameter(Mandatory = $true)][string]$LuaRuntime,
        [Parameter(Mandatory = $true)][string]$RepositoryRoot,
        [Parameter(Mandatory = $true)][string]$TocName
    )

    $tocPath = Join-Path $RepositoryRoot $TocName
    $luaFiles = [System.Collections.Generic.List[string]]::new()
    foreach ($tocLine in Get-Content -LiteralPath $tocPath) {
        $entry = $tocLine.Trim()
        if (-not $entry -or $entry.StartsWith("#") -or [System.IO.Path]::GetExtension($entry) -ine ".lua") {
            continue
        }
        $luaPath = Join-Path $RepositoryRoot $entry
        if (-not (Test-Path -LiteralPath $luaPath -PathType Leaf)) {
            throw "TOC Lua entry does not exist: $entry"
        }
        [void]$luaFiles.Add($luaPath)
    }
    if ($luaFiles.Count -eq 0) {
        throw "$TocName contains no Lua files to compile."
    }

    if ($LuaCompiler) {
        Invoke-CheckedCommand -Label "$TocName Lua 5.1 compilation" -Executable $LuaCompiler -Arguments (@("-p") + $luaFiles.ToArray())
    } else {
        Invoke-CheckedCommand -Label "$TocName Lua 5.1 compilation through loadfile" -Executable $LuaRuntime -Arguments (@("tools/check_lua.lua") + $luaFiles.ToArray())
    }
}

function Invoke-ReleaseStage {
    param([string]$Name, [scriptblock]$Check)
    if ($ForeverWorker -and ($ForeverWorker -eq "aggregate" -or $Name -notin $script:workerNames)) { return }
    $stage = $script:releaseStages[$Name]
    $stage.State, $stage.Detail = "running", ""
    try {
        & $Check $stage
        if ($stage.State -eq "running") {
            $stage.State = "passed"
            $stage.Detail = ""
        }
    } catch {
        $stage.State = "failed"
        $stage.Detail = $_.Exception.Message
        Write-Host "FAILED $Name - $($stage.Detail)"
    }
}

function Invoke-ForeverPublicationCheck {
    param($Stage, [string]$Python, [string[]]$Arguments, [switch]$Leveling)
    Write-Host "`n== $($Stage.Name) =="
    $PSNativeCommandUseErrorActionPreference = $false
    $output = & $Python @Arguments
    $code = $LASTEXITCODE
    $output | Write-Host
    $report = ($output -join "`n") | ConvertFrom-Json -AsHashtable
    if ($code -eq 0 -and $report["ok"] -eq $true) { return }
    if ($code -eq 1 -and $report["ok"] -eq $false) {
        if ($Leveling -and $report["release_exception"] -and -not $report["errors"] -and -not $report["review_issues"]) {
            $Stage.State = "blocked"
            $Stage.Detail = "Leveling coverage needs a reviewed release exception"
            return
        }
        if (-not $Leveling -and $report["status"] -eq "pending") {
            $Stage.State = "blocked"
            $Stage.Detail = "Player gameplay acceptance is pending for this artifact"
            return
        }
    }
    throw "$($Stage.Name) failed with exit code $code. See the audit output."
}

function Invoke-ForeverRegressionCheck {
    param($Stage, [string]$Python, [string]$LuaRuntime, [string]$Check)
    $PSNativeCommandUseErrorActionPreference = $false
    $arguments = @("-m", "tools.forever_regression", $Check, "--lua", $LuaRuntime)
    if ($Check -eq "host-controls" -and ($LocalForeverPrerelease -or $HostedForeverPrerelease)) {
        $arguments += @("--host-controls-scope", "focused")
    }
    $output = & $Python @arguments
    $code = $LASTEXITCODE
    $output | Write-Host
    if ($LocalForeverPrerelease -and $Check -in @("viewport", "hosts", "adaptive")) {
        $report = ($output -join "`n") | ConvertFrom-Json -AsHashtable
        $local = $report["local_prerelease"]
        if ($null -eq $local) { throw "The local $Check disposition is missing." }
        switch ($local["status"]) {
            "diagnostic" {
                $Stage.State = "diagnostic"
                $count = @($local["numerical_diagnostics"]).Count
                $Stage.Detail = "$count isolated threshold misses. See $Check report."
                return
            }
            "blocked" {
                $Stage.State = "blocked"
                $Stage.Detail = "Local $Check replay obligations remain incomplete."
                return
            }
            "failed" { throw "The local $Check behavior or scheduling evidence failed. See $Check report." }
            "passed" {
                if ($code -eq 0) { return }
            }
        }
        throw "The local $Check disposition conflicts with the recorded exit code $code."
    }
    if ($code -eq 2) {
        $Stage.State = "blocked"
        $Stage.Detail = "Exact-package regression obligations remain open. See $Check report."
    } elseif ($code -eq 3 -and $Check -in @("captures", "host-controls", "hosts", "viewport", "adaptive") -and $env:GITHUB_ACTIONS -eq "true") {
        $Stage.State = "skipped"
        $Stage.Detail = "Private replay inputs are exercised on the Mac."
    } elseif ($code -ne 0) {
        throw "The Forever $Check regression check exited with code $code."
    }
}

$foreverCoverageStages = @("Forever executable statements and branches", "Forever UI transition coverage")
$foreverPrivateStages = @("Forever captured player workflows", "Forever storage host controls",
    "Forever saved viewport timing", "Forever native and Baganator timing", "Forever dynamic comparison timing")
$foreverPublicHolds = @("Forever leveling coverage", "Forever gameplay acceptance")
$foreverPrerelease = $LocalForeverPrerelease -or $HostedForeverPrerelease

function Get-ForeverRequiredStages {
    param($Stages, [switch]$Prerelease, [switch]$Hosted)

    foreach ($stage in $Stages) {
        if ($Prerelease -and $stage.Name -in $foreverCoverageStages -and $stage.State -eq "deferred") { continue }
        if ($Prerelease -and $stage.Name -in $foreverPublicHolds -and $stage.State -eq "blocked") { continue }
        if ($Hosted -and $stage.Name -in $foreverPrivateStages -and $stage.State -eq "skipped" -and
            $stage.Detail -eq "Private replay inputs are exercised on the Mac.") { continue }
        $stage
    }
}

function Write-ForeverStageSummary {
    param([switch]$FunctionalOnly)
    $title = if ($FunctionalOnly) { "Forever functional stage summary" } else { "Forever release stage summary" }
    Write-Host ""
    Write-Host "== $title =="
    $preflightPassed = $script:releaseStages["Preflight and release metadata"].State -eq "passed"
    foreach ($stage in $script:releaseStages.Values) {
        if ($FunctionalOnly -and $stage.Name -in $foreverCoverageStages) { continue }
        $state, $detail = $stage.State, $stage.Detail
        if ($state -eq "running") {
            $state, $detail = "blocked", "Run interrupted before this stage recorded a result"
        } elseif ($preflightPassed -and $state -eq "skipped" -and $detail -eq "Preflight did not complete") {
            $detail = "The gate stopped before this stage ran"
        }
        if ($detail) { $detail = " - $($detail -replace '[\r\n]+', ' ')" }
        Write-Host "$($state.ToUpperInvariant()) $($stage.Name)$detail"
    }
}

$foreverFullDataStages = @("Forever packaged player controls") + $foreverPrivateStages + @(
    "Forever exact-item winners", "Forever equipment corpus fidelity",
    "Forever Guide index reproducibility", "Forever published and combined BiS coverage", "Forever leveling coverage",
    "Forever scoring verification", "Forever gameplay acceptance") + $foreverCoverageStages
$script:releaseStages = [ordered]@{}
if ($Flavor -eq "forever") {
    foreach ($stageName in @("Preflight and release metadata", "Forever release suite", "Forever Lua compilation",
            "Forever canonical validation", "Forever generated Lua consistency", "Forever canonical scrape audit",
            "Forever strict manifest coverage") + $foreverFullDataStages) {
        $detail = if (-not $FullData -and $stageName -in $foreverFullDataStages) { "-FullData was omitted" } else { "Preflight did not complete" }
        $script:releaseStages[$stageName] = [pscustomobject]@{ Name = $stageName; State = "skipped"; Detail = $detail }
    }
}

$repoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot ".."))
$originalPath = $env:PATH
Push-Location -LiteralPath $repoRoot
try {
    Write-Host "Big BiS List release gate for $Version"
    Write-Host "Repository: $repoRoot"

    $python = Get-ReleasePython -RequestedPath $PythonPath
    $luaRuntime = Get-LuaTool `
        -Label "Lua runtime" `
        -CommandNames @("lua", "lua5.1", "lua51") `
        -KnownPaths @("C:\Program Files (x86)\Lua\5.1\lua.exe", "C:\Program Files\Lua\5.1\lua.exe") `
        -ProbeArguments @("-e", "io.write(_VERSION)") `
        -ExpectedPattern '^Lua 5\.1$'
    $luaCompiler = Get-LuaTool `
        -Label "Lua compiler" `
        -CommandNames @("luac", "luac5.1", "luac51") `
        -KnownPaths @("C:\Program Files (x86)\Lua\5.1\luac.exe", "C:\Program Files\Lua\5.1\luac.exe") `
        -ProbeArguments @("-v") `
        -ExpectedPattern '\bLua 5\.1\b' -Optional

    $toolDirectories = @((Split-Path -Parent $luaRuntime))
    if ($luaCompiler) { $toolDirectories += Split-Path -Parent $luaCompiler }
    else { Write-Host "Using the verified Lua 5.1 runtime compiler (loadfile); compilation is required." }
    $toolDirectories = $toolDirectories | Sort-Object -Unique
    $env:PATH = (($toolDirectories + @($env:PATH)) -join [System.IO.Path]::PathSeparator)

    Test-PythonEnvironment -PythonExecutable $python -PyprojectPath (Join-Path $repoRoot "pyproject.toml")
    Assert-GitReleaseState -ReleaseVersion $Version
    Assert-VersionMetadata -ReleaseVersion $Version -RepositoryRoot $repoRoot
    Invoke-CheckedCommand -Label "Changelog history and generated release notes" -Executable $python -Arguments @("tools/generate_release_notes.py", "--version", $Version, "--check")

    if ($BaselineTag -and ($Flavor -ne "forever" -or -not $FullData)) {
        throw "-BaselineTag requires -Flavor forever and -FullData."
    }
    if ($LocalForeverPrerelease -and ($Flavor -ne "forever" -or -not $FullData -or $BaselineTag -or $env:GITHUB_ACTIONS -eq "true")) {
        throw "-LocalForeverPrerelease requires a local Forever FullData run."
    }
    if ($HostedForeverPrerelease -and ($Flavor -ne "forever" -or -not $FullData -or $BaselineTag -or $env:GITHUB_ACTIONS -ne "true")) {
        throw "-HostedForeverPrerelease requires a hosted Forever FullData run."
    }
    if ($ForeverWorker -and ($Flavor -ne "forever" -or -not $FullData -or $env:GITHUB_ACTIONS -ne "true")) {
        throw "-ForeverWorker requires a hosted Forever FullData run."
    }
    if ($Flavor -eq "forever") {
        $profile = if ($LocalForeverPrerelease) { "local-prerelease" }
            elseif ($HostedForeverPrerelease) { "hosted-prerelease" }
            else { "public" }
        Write-Host "Forever qualification profile $profile"
        $preflight = $script:releaseStages["Preflight and release metadata"]
        $preflight.State, $preflight.Detail = "passed", ""
        if ($ForeverWorker) {
            $groups = Get-Content -Raw (Join-Path $PSScriptRoot "forever-jobs.json") | ConvertFrom-Json -AsHashtable
            $mapped = @($groups.Keys | ForEach-Object { $groups[$_] })
            $expected = @($script:releaseStages.Keys | Where-Object { $_ -ne $preflight.Name })
            if ($mapped.Count -ne $expected.Count -or (Compare-Object $expected $mapped)) {
                throw "The Forever partition map must cover each release stage exactly once."
            }
            if ($ForeverWorker -eq "aggregate") {
                $report = Get-Content -Raw build/verified-stages.json | ConvertFrom-Json -AsHashtable
                foreach ($name in $expected) {
                    if ($foreverPrerelease -and $name -in $foreverCoverageStages) { continue }
                    if (-not $report.stages.Contains($name)) { throw "No verified result for $name" }
                    $script:releaseStages[$name].State = $report.stages[$name].State
                    $script:releaseStages[$name].Detail = $report.stages[$name].Detail
                }
                Write-Host ("Forever release suite timing disposition " + ($report.suite | ConvertTo-Json -Depth 20 -Compress))
            } else {
                if (-not $groups.Contains($ForeverWorker)) { throw "Unknown Forever worker." }
                $script:workerNames = $groups[$ForeverWorker]
            }
        }
        Invoke-ReleaseStage "Forever release suite" {
            $suiteArgs = @("-m", "tests.forever_release_suite")
            if ($LocalForeverPrerelease) { $suiteArgs += "--local-prerelease" }
            if ($ForeverWorker) { $suiteArgs += @("--receipt", "build/suite-timing.json") }
            Invoke-CheckedCommand -Label "Forever release suite" -Executable $python -Arguments $suiteArgs
        }
        Invoke-ReleaseStage "Forever Lua compilation" {
            Invoke-LuaCompile -LuaCompiler $luaCompiler -LuaRuntime $luaRuntime -RepositoryRoot $repoRoot -TocName "BigBiSList_Camelot.toc"
        }
        Invoke-ReleaseStage "Forever canonical validation" {
            Invoke-CanonicalValidation -PythonExecutable $python -RepositoryRoot $repoRoot -DataFlavor forever
        }
        Invoke-ReleaseStage "Forever generated Lua consistency" {
            Invoke-CheckedCommand -Label "Forever generated Lua consistency" -Executable $python -Arguments @("tools/generate_lua.py", "--flavor", "forever", "--check")
        }
        Invoke-ReleaseStage "Forever canonical scrape audit" {
            Invoke-CheckedCommand -Label "Forever canonical scrape audit" -Executable $python -Arguments @("tools/scrape_wowhead.py", "audit", "--flavor", "forever")
        }
        Invoke-ReleaseStage "Forever strict manifest coverage" {
            Invoke-CheckedCommand -Label "Forever strict manifest coverage" -Executable $python -Arguments @("tools/scrape_wowhead.py", "coverage", "--flavor", "forever", "--family", "bis_lists", "--summary", "--strict")
        }
        if ($FullData) {
            Invoke-ReleaseStage "Forever packaged player controls" {
                param($stage)
                Invoke-ForeverRegressionCheck -Stage $stage -Python $python -LuaRuntime $luaRuntime -Check controls
            }
            Invoke-ReleaseStage "Forever captured player workflows" {
                param($stage)
                Invoke-ForeverRegressionCheck -Stage $stage -Python $python -LuaRuntime $luaRuntime -Check captures
            }
            Invoke-ReleaseStage "Forever storage host controls" {
                param($stage)
                Invoke-ForeverRegressionCheck -Stage $stage -Python $python -LuaRuntime $luaRuntime -Check host-controls
            }
            Invoke-ReleaseStage "Forever saved viewport timing" {
                param($stage)
                Invoke-ForeverRegressionCheck -Stage $stage -Python $python -LuaRuntime $luaRuntime -Check viewport
            }
            Invoke-ReleaseStage "Forever native and Baganator timing" {
                param($stage)
                Invoke-ForeverRegressionCheck -Stage $stage -Python $python -LuaRuntime $luaRuntime -Check hosts
            }
            Invoke-ReleaseStage "Forever dynamic comparison timing" {
                param($stage)
                Invoke-ForeverRegressionCheck -Stage $stage -Python $python -LuaRuntime $luaRuntime -Check adaptive
            }
            Invoke-ReleaseStage "Forever exact-item winners" {
                Invoke-CheckedCommand -Label "Forever exact-item winners" -Executable $python -Arguments @("-m", "tools.forever_item_winners", "--lua", $luaRuntime, "--require-commit", "--self-test")
            }
            Invoke-ReleaseStage "Forever equipment corpus fidelity" {
                Invoke-CheckedCommand -Label "Forever equipment corpus fidelity" -Executable $python -Arguments @("tools/scrape_wowhead.py", "coverage", "--flavor", "forever", "--family", "item_corpus", "--summary", "--strict")
            }
            Invoke-ReleaseStage "Forever Guide index reproducibility" {
                $checkpoint = if ($env:BBL_FOREVER_REGRESSION_EVIDENCE) { $env:BBL_FOREVER_REGRESSION_EVIDENCE } else { "build/forever-regression" }
                $guideTool = "tools.forever_guide_index"
                if ($foreverPrerelease -and ($env:BBL_GUIDE_IMPORT -or $env:BBL_GUIDE_EXPORT)) {
                    $env:RELEASE_QUALIFICATION = $profile
                    $guideTool = "tools.forever_guide_reuse"
                }
                Invoke-CheckedCommand -Label "Forever Guide index reproducibility" -Executable $python -Arguments @("-m", $guideTool, "--verify", "--lua", $luaRuntime, "--checkpoint", $checkpoint)
            }
            Invoke-ReleaseStage "Forever published and combined BiS coverage" {
                Invoke-CheckedCommand -Label "Forever published and combined BiS coverage" -Executable $python -Arguments @("-m", "tools.forever_published_bis", "--lua", $luaRuntime)
            }
            Invoke-ReleaseStage "Forever leveling coverage" {
                param($stage)
                Invoke-ForeverPublicationCheck -Stage $stage -Python $python -Leveling -Arguments @("tools/scrape_wowhead.py", "coverage", "--flavor", "forever", "--family", "leveling", "--summary", "--strict", "--release-version", $Version)
            }
            Invoke-ReleaseStage "Forever scoring verification" {
                Invoke-CheckedCommand -Label "Forever scoring verification" -Executable $python -Arguments @("tools/scrape_wowhead.py", "scoring-audit", "--flavor", "forever", "--strict", "--lua", $luaRuntime)
            }
            Invoke-ReleaseStage "Forever gameplay acceptance" {
                param($stage)
                $acceptanceArgs = @("tools/scrape_wowhead.py", "live-acceptance-audit", "--flavor", "forever")
                if ($BaselineTag) { $acceptanceArgs += @("--baseline-tag", $BaselineTag) }
                Invoke-ForeverPublicationCheck -Stage $stage -Python $python -Arguments $acceptanceArgs
            }
            if (-not $ForeverWorker -or $ForeverWorker -eq "aggregate") { Write-ForeverStageSummary -FunctionalOnly }
            if ($foreverPrerelease) {
                foreach ($name in $foreverCoverageStages) {
                    $script:releaseStages[$name].State = "deferred"
                    $script:releaseStages[$name].Detail = "Tracked separately from the Forever prerelease"
                }
            } else {
                Write-Host "Forever coverage stage started code"
                Invoke-ReleaseStage "Forever executable statements and branches" {
                    param($stage)
                    Invoke-ForeverRegressionCheck -Stage $stage -Python $python -LuaRuntime $luaRuntime -Check code
                }
                Write-Host "Forever coverage stage started transitions"
                Invoke-ReleaseStage "Forever UI transition coverage" {
                    param($stage)
                    Invoke-ForeverRegressionCheck -Stage $stage -Python $python -LuaRuntime $luaRuntime -Check transitions
                }
            }
        } else {
            Write-Warning "Full-data audits were skipped. A release requires -FullData."
        }
        if ($ForeverWorker -and $ForeverWorker -ne "aggregate") {
            $rows = @($script:workerNames | ForEach-Object { $script:releaseStages[$_] })
            ConvertTo-Json -InputObject $rows -Depth 6 | Set-Content -Encoding utf8 build/worker-stages.json
            foreach ($stage in $rows) { Write-Host "$($stage.State) $($stage.Name) $($stage.Detail)" }
            return
        }
        $requiredParameters = @{ Stages = $script:releaseStages.Values; Prerelease = $foreverPrerelease; Hosted = $HostedForeverPrerelease }
        $requiredStages = @(Get-ForeverRequiredStages @requiredParameters)
        if ($requiredStages.State -contains "failed") { throw "Forever release verification failed." }
        if ($requiredStages.State -contains "blocked" -or ($foreverPrerelease -and $requiredStages.State -contains "skipped") -or
            $requiredStages.State -contains "deferred") {
            throw "Forever qualification is blocked."
        }
        if ($LocalForeverPrerelease) {
            Write-Host "`nLocal Forever prerelease FullData passed for $Version. See the recorded timing diagnostics."
            return
        }
        if ($HostedForeverPrerelease) {
            Write-Host "Hosted Forever prerelease FullData passed for $Version. See the separate hosted timing result."
            return
        }
        Write-Host "`nRelease gate passed for $Version$(if ($FullData) { ' with full-data audits' } else { '' })."
        return
    }
    Invoke-CheckedCommand -Label "Unit tests" -Executable $python -Arguments @("-m", "unittest", "discover", "-s", "tests")
    Invoke-LuaCompile -LuaCompiler $luaCompiler -LuaRuntime $luaRuntime -RepositoryRoot $repoRoot -TocName "BigBiSList.toc"
    Invoke-CanonicalValidation -PythonExecutable $python -RepositoryRoot $repoRoot -DataFlavor $Flavor
    Invoke-CheckedCommand -Label "$Flavor generated Lua consistency" -Executable $python -Arguments @("tools/generate_lua.py", "--flavor", $Flavor, "--check")
    Invoke-CheckedCommand -Label "$Flavor canonical scrape audit" -Executable $python -Arguments @("tools/scrape_wowhead.py", "audit", "--flavor", $Flavor)
    $coverageArgs = @("tools/scrape_wowhead.py", "coverage", "--flavor", $Flavor, "--summary", "--strict")
    Invoke-CheckedCommand -Label "$Flavor strict manifest coverage" -Executable $python -Arguments $coverageArgs

    if ($FullData) {
        Invoke-CheckedCommand -Label "Progression and refresh evidence audit" -Executable $python -Arguments @("tools/progression_audit.py", "--check")
        Invoke-CheckedCommand -Label "Item corpus audit" -Executable $python -Arguments @("tools/scrape_wowhead.py", "item-corpus-audit", "--flavor", "anniversary")
        Invoke-CheckedCommand -Label "Random suffix audit" -Executable $python -Arguments @("tools/scrape_wowhead.py", "suffix-audit", "--flavor", "anniversary")
        Invoke-CheckedCommand -Label "Leveling recommendation audit" -Executable $python -Arguments @("tools/scrape_wowhead.py", "recommendation-audit", "--flavor", "anniversary")

        $dataFamilies = @(
            @{ Name = "bis_lists"; InputDirectory = "data/raw/wowhead/full_bis" },
            @{ Name = "gems"; InputDirectory = "data/raw/wowhead/full_gems" },
            @{ Name = "enchants"; InputDirectory = "data/raw/wowhead/full_enchants" },
            @{ Name = "consumables"; InputDirectory = "data/raw/wowhead/full_consumables" },
            @{ Name = "leveling"; InputDirectory = "data/raw/wowhead/full_leveling" }
        )
        foreach ($family in $dataFamilies) {
            Invoke-CheckedCommand `
                -Label "$($family.Name) snapshot audit" `
                -Executable $python `
                -Arguments @("tools/scrape_wowhead.py", "snapshot-audit", "--flavor", "anniversary", "--input-dir", $family.InputDirectory, "--family", $family.Name)
            Invoke-CheckedCommand `
                -Label "$($family.Name) requirements audit" `
                -Executable $python `
                -Arguments @("tools/scrape_wowhead.py", "requirements-audit", "--flavor", "anniversary", "--input-dir", $family.InputDirectory, "--family", $family.Name)
        }
    } else {
        Write-Warning "Full-data audits were skipped. This run is not sufficient for a release; record the reason for any intentional skip."
    }

    Write-Host "`nRelease gate passed for $Version$(if ($FullData) { ' with full-data audits' } else { '' })."
} catch {
    if ($Flavor -eq "forever" -and $script:releaseStages["Preflight and release metadata"].State -eq "skipped") {
        $script:releaseStages["Preflight and release metadata"].State = "failed"
        $script:releaseStages["Preflight and release metadata"].Detail = $_.Exception.Message
    }
    throw
} finally {
    if ($Flavor -eq "forever" -and (-not $ForeverWorker -or $ForeverWorker -eq "aggregate")) { Write-ForeverStageSummary }
    $env:PATH = $originalPath
    Pop-Location
}
