#requires -Version 5.1
<#
.SYNOPSIS
    Downloads the pinned AutoHotkey v1.1 build used for checks and returns the path of AutoHotkeyU64.exe.
.DESCRIPTION
    Exile-UI runs on AutoHotkey v1.1 (v2 cannot load it). The archive is pinned by version and SHA-256,
    cached in tools/.ahk (ignored by Git) and reused on later runs.
#>
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$ahkVersion = '1.1.37.02'
$ahkSha256 = '6f3663f7cdd25063c8c8728f5d9b07813ced8780522fd1f124ba539e2854215f'
# Official release asset of the AutoHotkey/AutoHotkey repository (identical to autohotkey.com's download,
# which answers CI runners with a browser challenge instead of the file).
$ahkUrl = "https://github.com/AutoHotkey/AutoHotkey/releases/download/v$ahkVersion/AutoHotkey_$ahkVersion.zip"
$ahkRoot = Join-Path $PSScriptRoot ".ahk/$ahkVersion"
$ahkExe = Join-Path $ahkRoot 'AutoHotkeyU64.exe'

if (Test-Path -LiteralPath $ahkExe) { return $ahkExe }

$ahkTemp = Join-Path $PSScriptRoot ('.ahk/.download-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $ahkTemp -Force | Out-Null
$ahkZip = Join-Path $ahkTemp 'ahk.zip'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
Invoke-WebRequest -Uri $ahkUrl -OutFile $ahkZip -UseBasicParsing
$ahkHash = (Get-FileHash -LiteralPath $ahkZip -Algorithm SHA256).Hash.ToLowerInvariant()
if ($ahkHash -ne $ahkSha256) { throw "AutoHotkey archive checksum mismatch: $ahkHash" }

Add-Type -AssemblyName System.IO.Compression.FileSystem
[IO.Compression.ZipFile]::ExtractToDirectory($ahkZip, (Join-Path $ahkTemp 'x'))
if (!(Test-Path -LiteralPath (Join-Path $ahkTemp 'x/AutoHotkeyU64.exe'))) { throw 'AutoHotkeyU64.exe is missing from the archive' }
New-Item -ItemType Directory -Path (Split-Path -Parent $ahkRoot) -Force | Out-Null
Move-Item -LiteralPath (Join-Path $ahkTemp 'x') -Destination $ahkRoot
Remove-Item -LiteralPath $ahkZip
Remove-Item -LiteralPath $ahkTemp
return $ahkExe
