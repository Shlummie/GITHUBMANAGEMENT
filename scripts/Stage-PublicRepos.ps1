[CmdletBinding()]
param(
    [string]$Manifest,
    [string]$RepoRoot
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$workspaceRoot = [IO.Path]::GetFullPath((Split-Path -Parent $PSScriptRoot))
if (-not $Manifest) { $Manifest = Join-Path $workspaceRoot 'publish.json' }
if (-not $RepoRoot) { $RepoRoot = Join-Path $workspaceRoot 'repos' }
$repoRoot = $PSCmdlet.GetUnresolvedProviderPathFromPSPath($RepoRoot)

function Get-OptionalProperty {
    param([Parameter(Mandatory)]$Object, [Parameter(Mandatory)][string]$Name)
    $property = $Object.PSObject.Properties[$Name]
    if ($property) { return $property.Value }
    return $null
}

function Assert-UnderRepoRoot {
    param([Parameter(Mandatory)][string]$Path)

    $resolved = [IO.Path]::GetFullPath($Path)
    $prefix = $repoRoot.TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
    if (-not $resolved.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
        throw "Refusing to write outside the staging repository root: $resolved"
    }
}

function Copy-CuratedProject {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Source,
        [Parameter(Mandatory)][string[]]$Items
    )

    $destination = Join-Path $repoRoot $Name
    Assert-UnderRepoRoot -Path $destination
    if (Test-Path -LiteralPath $destination) {
        throw "Staging destination already exists: $destination"
    }
    if (-not (Test-Path -LiteralPath $Source -PathType Container)) {
        throw "Source project does not exist: $Source"
    }

    New-Item -ItemType Directory -Path $destination | Out-Null
    foreach ($relativePath in $Items) {
        $sourceItem = Join-Path $Source $relativePath
        $destinationItem = Join-Path $destination $relativePath
        Assert-UnderRepoRoot -Path $destinationItem
        if (-not (Test-Path -LiteralPath $sourceItem)) {
            throw "Curated source item is missing: $sourceItem"
        }
        $destinationParent = Split-Path -Parent $destinationItem
        if (-not (Test-Path -LiteralPath $destinationParent)) {
            New-Item -ItemType Directory -Path $destinationParent -Force | Out-Null
        }
        Copy-Item -LiteralPath $sourceItem -Destination $destinationItem -Recurse
    }
    Write-Host "Staged $Name"
}

function Copy-HistoryProject {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Source
    )

    $destination = Join-Path $repoRoot $Name
    Assert-UnderRepoRoot -Path $destination
    if (Test-Path -LiteralPath $destination) {
        throw "Staging destination already exists: $destination"
    }
    if (-not (Test-Path -LiteralPath (Join-Path $Source '.git') -PathType Container)) {
        throw "History source is not a Git repository: $Source"
    }

    & git clone --no-hardlinks --no-local --quiet -- $Source $destination
    if ($LASTEXITCODE -ne 0) {
        throw "git clone failed for $Name with exit code $LASTEXITCODE"
    }
    Write-Host "Cloned history for $Name"
}

if (-not (Test-Path -LiteralPath $Manifest -PathType Leaf)) {
    throw "Manifest not found: $Manifest (copy publish.example.json to publish.json and edit it)"
}
$config = Get-Content -LiteralPath $Manifest -Raw | ConvertFrom-Json

$manifestDir = Split-Path -Parent (Resolve-Path -LiteralPath $Manifest).ProviderPath
$sourceRoot = Get-OptionalProperty -Object $config -Name 'sourceRoot'
if ($sourceRoot) {
    $sourceRoot = [Environment]::ExpandEnvironmentVariables([string]$sourceRoot)
    if (-not [IO.Path]::IsPathRooted($sourceRoot)) { $sourceRoot = Join-Path $manifestDir $sourceRoot }
} else {
    $sourceRoot = $manifestDir
}

$entries = @($config.repositories)
if ($entries.Count -eq 0) {
    throw "The manifest lists no repositories."
}

if (Test-Path -LiteralPath $repoRoot) {
    throw "The staging root already exists. This script never overwrites it: $repoRoot"
}
New-Item -ItemType Directory -Path $repoRoot | Out-Null

foreach ($entry in $entries) {
    $name = [string]$entry.name
    if ($name -notmatch '^[A-Za-z0-9._-]+$') {
        throw "Invalid repository name in manifest: '$name'"
    }
    $source = [Environment]::ExpandEnvironmentVariables([string]$entry.source)
    if (-not [IO.Path]::IsPathRooted($source)) { $source = Join-Path $sourceRoot $source }

    if (Get-OptionalProperty -Object $entry -Name 'history') {
        Copy-HistoryProject -Name $name -Source $source
    } else {
        $items = @(Get-OptionalProperty -Object $entry -Name 'items')
        if ($items.Count -eq 0) { throw "Repository '$name' needs either `"history`": true or a non-empty `"items`" list." }
        Copy-CuratedProject -Name $name -Source $source -Items ([string[]]$items)
    }

    $renames = Get-OptionalProperty -Object $entry -Name 'renames'
    if ($renames) {
        $destination = Join-Path $repoRoot $name
        foreach ($rename in $renames.PSObject.Properties) {
            $from = Join-Path $destination $rename.Name
            $to = Join-Path $destination ([string]$rename.Value)
            Assert-UnderRepoRoot -Path $from
            Assert-UnderRepoRoot -Path $to
            Move-Item -LiteralPath $from -Destination $to
        }
    }
}

Write-Host "Staged $($entries.Count) repositories under $repoRoot"
