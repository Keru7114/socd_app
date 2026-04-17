[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^\d+\.\d+\.\d+$')]
    [string]$Version,

    [Parameter(Mandatory = $true)]
    [ValidateRange(1, 2147483647)]
    [int]$BuildNumber,

    [string]$Title,

    [string]$Notes = "Update available!`n`n- Bug fixes and performance improvements.",

    [string]$NotesFile,

    [switch]$ForceUpdate,

    [ValidatePattern('^\d{4}-\d{2}-\d{2}$')]
    [string]$PublishedAt = (Get-Date -Format 'yyyy-MM-dd'),

    [string]$RepoOwner = 'Keru7114',

    [string]$RepoName = 'socd_app',

    [string]$AssetName = 'app-release.apk',

    [string]$FlutterCommand = 'flutter',

    [switch]$Clean,

    [switch]$SkipPubGet,

    [switch]$SkipBuild,

    [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Write-Step {
    param([string]$Message)

    Write-Host ''
    Write-Host "==> $Message" -ForegroundColor Cyan
}

function Write-Info {
    param([string]$Message)

    Write-Host "    $Message"
}

function Write-FileUtf8NoBom {
    param(
        [string]$Path,
        [string]$Content
    )

    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($Path, $Content, $utf8NoBom)
}

function Format-CommandForDisplay {
    param(
        [string]$Command,
        [string[]]$Arguments
    )

    $parts = @($Command)
    foreach ($argument in $Arguments) {
        if ($argument -match '\s') {
            $parts += '"' + $argument + '"'
        }
        else {
            $parts += $argument
        }
    }

    return ($parts -join ' ')
}

function Invoke-ExternalCommand {
    param(
        [string]$Command,
        [string[]]$Arguments
    )

    $displayCommand = Format-CommandForDisplay -Command $Command -Arguments $Arguments

    if ($DryRun) {
        Write-Info "[dry-run] $displayCommand"
        return
    }

    Write-Info $displayCommand
    & $Command @Arguments

    if ($LASTEXITCODE -ne 0) {
        throw "Command failed with exit code ${LASTEXITCODE}: $displayCommand"
    }
}

function Get-ReleaseNotes {
    if ([string]::IsNullOrWhiteSpace($NotesFile)) {
        return $Notes
    }

    if (-not (Test-Path -LiteralPath $NotesFile)) {
        throw "Notes file not found: $NotesFile"
    }

    return (Get-Content -LiteralPath $NotesFile -Raw).Trim()
}

function Get-GitStatusLines {
    try {
        $lines = & git status --short 2>$null
        if ($LASTEXITCODE -eq 0) {
            return @($lines)
        }
    }
    catch {
    }

    return @()
}

$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$pubspecPath = Join-Path $scriptRoot 'pubspec.yaml'
$versionJsonPath = Join-Path $scriptRoot 'web\update\version.json'
$apkOutputPath = Join-Path $scriptRoot 'build\app\outputs\flutter-apk\app-release.apk'
$androidKeyPropertiesPath = Join-Path $scriptRoot 'android\key.properties'

if (-not (Test-Path -LiteralPath $pubspecPath)) {
    throw "pubspec.yaml not found in $scriptRoot"
}

if (-not (Test-Path -LiteralPath $versionJsonPath)) {
    throw "web/update/version.json not found in $scriptRoot"
}

if ([string]::IsNullOrWhiteSpace($Title)) {
    $Title = "Safe Trike $Version"
}

$Notes = Get-ReleaseNotes

if ([string]::IsNullOrWhiteSpace($Notes)) {
    throw 'Release notes cannot be empty.'
}

$pubspecVersion = "$Version+$BuildNumber"
$releaseTag = "v$Version"
$apkUrl = "https://github.com/$RepoOwner/$RepoName/releases/download/$releaseTag/$AssetName"

$gitStatusLines = Get-GitStatusLines
if ($gitStatusLines.Count -gt 0) {
    Write-Warning 'Git working tree has uncommitted changes. This script will not auto-commit, tag, or push.'
}

if (-not $SkipBuild) {
    if (-not (Test-Path -LiteralPath $androidKeyPropertiesPath)) {
        throw 'android/key.properties is missing. Release signing is required before building.'
    }

    $null = Get-Command $FlutterCommand -ErrorAction Stop
}

Push-Location $scriptRoot
try {
    Write-Step "Preparing release $pubspecVersion"
    Write-Info "Repo: $RepoOwner/$RepoName"
    Write-Info "Release tag: $releaseTag"
    Write-Info "APK asset: $AssetName"
    Write-Info "APK URL: $apkUrl"

    $pubspecContent = Get-Content -LiteralPath $pubspecPath -Raw
    if ($pubspecContent -notmatch '(?m)^version:\s*.+$') {
        throw 'Unable to find the version line in pubspec.yaml.'
    }

    $updatedPubspecContent = [regex]::Replace(
        $pubspecContent,
        '(?m)^version:\s*.+$',
        "version: $pubspecVersion",
        1
    )

    $manifest = [ordered]@{
        version = $Version
        buildNumber = $BuildNumber
        title = $Title
        notes = $Notes
        apkUrl = $apkUrl
        fileName = $AssetName
        force = [bool]$ForceUpdate
        publishedAt = $PublishedAt
    }

    $manifestJson = ($manifest | ConvertTo-Json -Depth 4)

    if ($DryRun) {
        Write-Step 'Dry run preview'
        Write-Info "pubspec.yaml version => $pubspecVersion"
        Write-Info "version.json apkUrl => $apkUrl"
        Write-Info "version.json publishedAt => $PublishedAt"
    }
    else {
        Write-Step 'Writing release files'
        Write-FileUtf8NoBom -Path $pubspecPath -Content $updatedPubspecContent
        Write-FileUtf8NoBom -Path $versionJsonPath -Content $manifestJson
        Write-Info 'Updated pubspec.yaml'
        Write-Info 'Updated web/update/version.json'
    }

    if ($Clean) {
        Write-Step 'Running flutter clean'
        Invoke-ExternalCommand -Command $FlutterCommand -Arguments @('clean')
    }

    if (-not $SkipPubGet) {
        Write-Step 'Running flutter pub get'
        Invoke-ExternalCommand -Command $FlutterCommand -Arguments @('pub', 'get')
    }

    if (-not $SkipBuild) {
        Write-Step 'Building release APK'
        Invoke-ExternalCommand -Command $FlutterCommand -Arguments @(
            'build',
            'apk',
            '--release',
            '--build-name', $Version,
            '--build-number', "$BuildNumber"
        )
    }

    Write-Step 'Release summary'
    Write-Info "pubspec version: $pubspecVersion"
    Write-Info "manifest fileName: $AssetName"
    Write-Info "manifest force: $([bool]$ForceUpdate)"
    Write-Info "manifest publishedAt: $PublishedAt"

    if ((-not $DryRun) -and (-not $SkipBuild)) {
        if (-not (Test-Path -LiteralPath $apkOutputPath)) {
            throw "Build finished without producing $apkOutputPath"
        }

        $apkItem = Get-Item -LiteralPath $apkOutputPath
        $apkSizeMb = [math]::Round($apkItem.Length / 1MB, 2)
        Write-Info "APK output: $($apkItem.FullName)"
        Write-Info "APK size: $apkSizeMb MB"
    }

    Write-Step 'Next manual steps'
    Write-Info "1. Review changes: git diff -- pubspec.yaml web/update/version.json"
    Write-Info '2. Stage release files: git add pubspec.yaml web/update/version.json'
    Write-Info "3. Commit release files: git commit -m `"release: $releaseTag+$BuildNumber`""
    Write-Info "4. Create GitHub release tag after review: git tag $releaseTag"
    Write-Info "5. Upload APK asset to GitHub release: $apkOutputPath"
    Write-Info "6. Push the tag: git push origin $releaseTag"
    Write-Info '7. Push manifest changes after the release asset is live: git push origin main'
}
finally {
    Pop-Location
}
