[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$CopyrightHolder,
    [int]$Year = (Get-Date).Year,
    [string]$RepoRoot
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$workspaceRoot = [IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
if (-not $RepoRoot) { $RepoRoot = Join-Path $workspaceRoot 'repos' }
$repoRoot = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($RepoRoot)
$licenseTemplate = Join-Path $workspaceRoot 'templates\LICENSE-MIT.txt'
$securityTemplate = Join-Path $workspaceRoot 'templates\SECURITY.md'

$license = (Get-Content -LiteralPath $licenseTemplate -Raw).Replace('{{YEAR}}', [string]$Year).Replace('{{COPYRIGHT_HOLDER}}', $CopyrightHolder)
$utf8 = New-Object System.Text.UTF8Encoding($false)

$repositories = @(Get-ChildItem -LiteralPath $repoRoot -Directory | Sort-Object Name)
if ($repositories.Count -eq 0) {
    throw "No staged repositories found under $repoRoot."
}

foreach ($repository in $repositories) {
    $resolved = [IO.Path]::GetFullPath($repository.FullName)
    $prefix = $repoRoot.TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if (-not $resolved.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Unsafe repository path: $resolved"
    }

    [IO.File]::WriteAllText((Join-Path $resolved 'LICENSE'), $license, $utf8)
    Copy-Item -LiteralPath $securityTemplate -Destination (Join-Path $resolved 'SECURITY.md') -Force
}

Write-Host "Applied MIT license and security policy files to $($repositories.Count) repositories."
