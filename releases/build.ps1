#requires -Version 5.1
<#
.SYNOPSIS
    Checks the fork and packages the committed source as PoE2PriceOverlay-<version>-win.zip plus a .sha256 file.
.DESCRIPTION
    The archive is built with `git archive` from HEAD, so only committed files are shipped and Exile-UI's own
    export-ignore rules apply (no .md, .github, img/readme). LICENSE.md (MIT), both README files, the release
    notes and release.json provenance are added on top. Existing output is never overwritten.
#>
[CmdletBinding()]
param(
    [string] $Tag,
    [string] $OutputRoot,
    [string] $AutoHotkey
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
# Windows PowerShell 5.1 leaves $PSScriptRoot empty in parameter defaults, so the default is applied here.
if (!$OutputRoot) { $OutputRoot = $PSScriptRoot }
$releaseRoot = Split-Path -Parent $PSScriptRoot
$releaseVersion = ([IO.File]::ReadAllText((Join-Path $releaseRoot 'VERSION'))).Trim()
if ($releaseVersion -notmatch '^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$') { throw 'VERSION must be a stable major.minor.patch version.' }
if ($Tag -and $Tag -cne "v$releaseVersion") { throw "Tag must match VERSION: v$releaseVersion" }

$releaseOutput = [IO.Path]::GetFullPath($OutputRoot)
$releaseName = "PoE2PriceOverlay-$releaseVersion-win"
$releaseZip = Join-Path $releaseOutput "$releaseName.zip"
$releaseChecksum = Join-Path $releaseOutput "$releaseName.zip.sha256"
foreach ($releaseTarget in @($releaseZip, $releaseChecksum)) {
    if (Test-Path -LiteralPath $releaseTarget) { throw "Output already exists; use a new -OutputRoot: $releaseTarget" }
}

function Invoke-ReleaseGit([string[]] $Arguments) {
    $result = & git -c core.quotepath=false -C $releaseRoot @Arguments
    if ($LASTEXITCODE -ne 0) { throw "git $($Arguments[0]) failed with exit code $LASTEXITCODE" }
    $result
}

function Save-ReleaseBlob([string] $Path, [string] $Destination) {
    # Raw bytes of a committed file; PowerShell 5.1 pipelines would re-encode text.
    $info = New-Object Diagnostics.ProcessStartInfo 'git'
    $info.Arguments = "-C `"$releaseRoot`" cat-file blob `"HEAD:$Path`""
    $info.UseShellExecute = $false
    $info.RedirectStandardOutput = $true
    $process = [Diagnostics.Process]::Start($info)
    $file = [IO.File]::Create($Destination)
    try { $process.StandardOutput.BaseStream.CopyTo($file) } finally { $file.Dispose() }
    $process.WaitForExit()
    if ($process.ExitCode -ne 0) { throw "Not committed: $Path" }
}

# Checks first: the whole script must load in AutoHotkey v1.1 and the unit tests must pass.
if ($AutoHotkey) { & (Join-Path $releaseRoot 'tools/test.ps1') -AutoHotkey $AutoHotkey } else { & (Join-Path $releaseRoot 'tools/test.ps1') }

$releaseCommit = Invoke-ReleaseGit @('rev-parse', 'HEAD')
$releaseDirty = @(Invoke-ReleaseGit @('status', '--porcelain', '--untracked-files=normal')).Count -gt 0
if ($releaseDirty) { Write-Warning 'The working tree has uncommitted changes; the archive contains HEAD only.' }

New-Item -ItemType Directory -Path $releaseOutput -Force | Out-Null
$releaseStaging = Join-Path $releaseOutput ('.staging-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $releaseStaging | Out-Null

# Added next to "Exile UI.ahk"; git archive stores an added file under the prefix by its file name.
$releaseExtras = @()
foreach ($releaseCopy in @(@('exile-ui/LICENSE.md', 'LICENSE.md'), @('README.md', 'README.md'), @('README.ru.md', 'README.ru.md'),
        @("releases/notes/v$releaseVersion.md", 'RELEASE-NOTES.md'))) {
    $releaseTarget = Join-Path $releaseStaging $releaseCopy[1]
    if ($releaseCopy[1] -eq 'RELEASE-NOTES.md') {
        & git -C $releaseRoot cat-file -e "HEAD:$($releaseCopy[0])" 2>$null
        if ($LASTEXITCODE -ne 0) { continue }
    }
    Save-ReleaseBlob -Path $releaseCopy[0] -Destination $releaseTarget
    $releaseExtras += $releaseTarget
}
$releaseJson = Join-Path $releaseStaging 'release.json'
# the Exile-UI release exile-ui/ is based on, as recorded in UPSTREAM (kept current by the upstream sync)
$releaseUpstream = @{}
foreach ($line in (& git -C $releaseRoot show 'HEAD:UPSTREAM')) { if ($line -match '^([a-z]+)=(.+)$') { $releaseUpstream[$Matches[1]] = $Matches[2] } }
if (!$releaseUpstream.repository -or $releaseUpstream.commit -notmatch '^[0-9a-f]{40}$') { throw 'UPSTREAM must name repository and commit' }
$releaseInfo = [ordered]@{ version = $releaseVersion; tag = $Tag; commit = $releaseCommit; dirty = $releaseDirty
    upstream = "$($releaseUpstream.repository)@$($releaseUpstream.commit.Substring(0, 8))"; upstreamTag = $releaseUpstream.tag
    builtAtUtc = [DateTimeOffset]::UtcNow.ToString('O') }
[IO.File]::WriteAllText($releaseJson, ($releaseInfo | ConvertTo-Json) + "`n", (New-Object Text.UTF8Encoding $false))
$releaseExtras += $releaseJson

$releaseStagedZip = Join-Path $releaseStaging "$releaseName.zip"
$releaseArchiveArgs = @('archive', '--format=zip', "--prefix=$releaseName/", '-o', $releaseStagedZip)
foreach ($releaseExtra in $releaseExtras) { $releaseArchiveArgs += "--add-file=$releaseExtra" }
Invoke-ReleaseGit ($releaseArchiveArgs + @('HEAD:exile-ui')) | Out-Null

Add-Type -AssemblyName System.IO.Compression.FileSystem
$releaseArchive = [IO.Compression.ZipFile]::OpenRead($releaseStagedZip)
try {
    $releaseEntries = @($releaseArchive.Entries | ForEach-Object FullName)
    foreach ($releaseRequired in @('Exile UI.ahk', 'modules/stash-ninja.ahk', 'data/global/[stash-ninja] tabs 2.json',
            'img/GUI/currency/divine 2.png', 'img/GUI/currency/exalted 2.png', 'LICENSE.md', 'README.md', 'README.ru.md', 'release.json')) {
        if ($releaseEntries -cnotcontains "$releaseName/$releaseRequired") { throw "Missing archive content: $releaseRequired" }
    }
    foreach ($releaseEntry in $releaseEntries) {
        if (!$releaseEntry.StartsWith("$releaseName/", [StringComparison]::Ordinal) -or $releaseEntry.Contains('\')) {
            throw "Unexpected archive path: $releaseEntry"
        }
    }
} finally { $releaseArchive.Dispose() }

$releaseHash = (Get-FileHash -LiteralPath $releaseStagedZip -Algorithm SHA256).Hash.ToLowerInvariant()
$releaseStagedChecksum = Join-Path $releaseStaging "$releaseName.zip.sha256"
[IO.File]::WriteAllText($releaseStagedChecksum, "$releaseHash  $releaseName.zip`n", [Text.Encoding]::ASCII)
Move-Item -LiteralPath $releaseStagedZip -Destination $releaseZip
Move-Item -LiteralPath $releaseStagedChecksum -Destination $releaseChecksum
# Only the files this script created inside its own staging directory are removed; never a caller-provided path.
foreach ($releaseExtra in $releaseExtras) { Remove-Item -LiteralPath $releaseExtra }
Remove-Item -LiteralPath $releaseStaging
Write-Host "Archive: $releaseZip"
Write-Host "SHA-256: $releaseHash"
