#requires -Version 5.1
<#
.SYNOPSIS
    Checks the fork with AutoHotkey v1.1: the whole script must load without errors, and the
    AutoHotkey unit tests in tests/ahk must print exactly their .expected output.
.PARAMETER AutoHotkey
    Path to AutoHotkeyU64.exe (v1.1). Defaults to the pinned build from tools/get-ahk.ps1.
#>
[CmdletBinding()]
param([string] $AutoHotkey)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$testRoot = Split-Path -Parent $PSScriptRoot
$testApp = Join-Path $testRoot 'exile-ui'
if (!$AutoHotkey) { $AutoHotkey = & (Join-Path $PSScriptRoot 'get-ahk.ps1') }
$testTemp = Join-Path ([IO.Path]::GetTempPath()) ('poe2po-test-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $testTemp | Out-Null

function Invoke-TestAhk([string[]] $Arguments, [string] $WorkingDirectory) {
    # AutoHotkey is a GUI program: run it through Start-Process to wait for it and capture its streams.
    $stdout = Join-Path $testTemp ([Guid]::NewGuid().ToString('N') + '.out')
    $stderr = Join-Path $testTemp ([Guid]::NewGuid().ToString('N') + '.err')
    $process = Start-Process -FilePath $AutoHotkey -ArgumentList $Arguments -WorkingDirectory $WorkingDirectory `
        -NoNewWindow -Wait -PassThru -RedirectStandardOutput $stdout -RedirectStandardError $stderr
    [pscustomobject]@{
        ExitCode = $process.ExitCode
        Output = [IO.File]::ReadAllText($stdout)
        Errors = [IO.File]::ReadAllText($stderr)
    }
}

$testFailures = 0
try {
    # 1. Load check: /iLib parses the script and its includes, resolves every function call,
    #    writes the auto-include list and exits without running the script.
    $load = Invoke-TestAhk -Arguments @('/ErrorStdOut', ('/iLib "' + (Join-Path $testTemp 'ilib.ahk') + '"'), '"Exile UI.ahk"') -WorkingDirectory $testApp
    if ($load.ExitCode -ne 0 -or ($load.Output + $load.Errors).Trim()) {
        Write-Host "FAIL load check (exit $($load.ExitCode)):`n$($load.Output)$($load.Errors)"
        $testFailures++
    } else { Write-Host 'ok   load check: Exile UI.ahk' }

    # 2. Unit tests: each tests/ahk/<name>.test.ahk gets the current source of the functions it calls appended.
    $testModules = @{ 'stash_format' = @{ File = 'modules/stash-ninja.ahk'; Functions = @('Stash_FormatPrice') } }
    foreach ($testName in $testModules.Keys) {
        $testModule = $testModules[$testName]
        $source = [IO.File]::ReadAllText((Join-Path $testApp $testModule.File))
        $script = [IO.File]::ReadAllText((Join-Path $testRoot "tests/ahk/$testName.test.ahk"))
        foreach ($function in $testModule.Functions) {
            $match = [regex]::Match($source, "(?ms)^$([regex]::Escape($function))\(.*?^\}")
            if (!$match.Success) { throw "Function not found in $($testModule.File): $function" }
            $script += "`r`n" + $match.Value + "`r`n"
        }
        $scriptPath = Join-Path $testTemp "$testName.ahk"
        [IO.File]::WriteAllText($scriptPath, $script, (New-Object Text.UTF8Encoding $true))
        $run = Invoke-TestAhk -Arguments @('/ErrorStdOut', ('"' + $scriptPath + '"')) -WorkingDirectory $testTemp
        $expected = [IO.File]::ReadAllText((Join-Path $testRoot "tests/ahk/$testName.expected")).Replace("`r`n", "`n").TrimEnd()
        $actual = $run.Output.Replace("`r`n", "`n").TrimEnd()
        if ($run.ExitCode -ne 0 -or $run.Errors.Trim() -or $actual -cne $expected) {
            Write-Host "FAIL $testName (exit $($run.ExitCode))`n--- expected`n$expected`n--- actual`n$actual`n$($run.Errors)"
            $testFailures++
        } else { Write-Host "ok   $testName" }
    }
} finally {
    Remove-Item -LiteralPath $testTemp -Recurse -Force
}
if ($testFailures) { throw "$testFailures check(s) failed" }
Write-Host 'All checks passed.'
