# Invoke the existing release gate from the private Mac launcher.
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Version,
    [Parameter(Mandatory)][string]$PythonPath,
    [switch]$LocalForeverPrerelease
)

$ErrorActionPreference = "Stop"
Import-Module Microsoft.PowerShell.Management
Import-Module Microsoft.PowerShell.Utility

# A native subcheck can report a pending public hold that the gate has already
# evaluated. LASTEXITCODE tracks that child, not the result of the PS script.
& "$PSScriptRoot/check-release.ps1" -Version $Version -Flavor forever -PythonPath $PythonPath -FullData -LocalForeverPrerelease:$LocalForeverPrerelease
if (-not $?) { throw "The Forever release gate failed." }
exit 0
