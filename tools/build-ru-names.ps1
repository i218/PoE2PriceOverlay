# Builds the Russian -> English item-name table for Stash-Ninja on a Russian PoE2 client.
#
# Source: the official PoE2 trade "static" data in English and Russian. Both lists use the same
# entry ids, so every Russian name is matched to its English name by id, never by translation.
# Only names that appear in the stash-tab layouts are kept; the value is the name exactly as the
# layout file spells it, because that is the key Stash-Ninja looks up.
#
# Usage (Windows PowerShell 5.1 or pwsh, from anywhere):
#   ./tools/build-ru-names.ps1            # write the table, report unmatched and ambiguous names
#   ./tools/build-ru-names.ps1 -Check     # only report; exit 1 if the committed table is out of date
param([switch]$Check)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$layoutPath = Join-Path $root 'exile-ui\data\global\[stash-ninja] tabs 2.json'
$outPath = Join-Path $root 'exile-ui\data\global\[stash-ninja] names ru 2.json'
$utf8 = New-Object System.Text.UTF8Encoding($false)
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Get-Static([string]$hostName) {
    $url = "https://$hostName.pathofexile.com/api/trade2/data/static"
    $client = New-Object System.Net.WebClient
    $client.Headers['User-Agent'] = 'poe2-price-overlay-build/1.0'
    $client.Encoding = $utf8
    $json = $client.DownloadString($url) | ConvertFrom-Json
    if (-not $json.result -or $json.result.Count -lt 1) { throw "No static data from $url" }
    return $json.result
}

# Lower case, letters and digits only: "Jiquani's Soul Core" and "jiquanis soul core" match.
function Get-Norm([string]$text) { return ($text.ToLowerInvariant() -replace '[^\p{L}\p{Nd}]', '') }

$en = Get-Static 'www'
$ru = Get-Static 'ru'

$ruById = @{}
foreach ($group in $ru) { foreach ($entry in $group.entries) { $ruById["$($group.id)/$($entry.id)"] = $entry.text } }

$ruByEnNorm = @{}
foreach ($group in $en) {
    foreach ($entry in $group.entries) {
        $key = "$($group.id)/$($entry.id)"
        if ($ruById.ContainsKey($key) -and $ruById[$key]) { $ruByEnNorm[(Get-Norm $entry.text)] = $ruById[$key] }
    }
}

$layout = [IO.File]::ReadAllText($layoutPath, $utf8) | ConvertFrom-Json
$table = New-Object 'System.Collections.Generic.SortedDictionary[string,string]' ([StringComparer]::Ordinal)
$owners = @{}
$unmatched = New-Object System.Collections.Generic.List[string]
foreach ($tab in $layout.PSObject.Properties) {
    foreach ($slot in $tab.Value) {
        $name = [string]$slot[2]
        if ($name -like 'tab_*') { continue }            # tab-switch buttons, not items
        $norm = Get-Norm $name
        if (-not $ruByEnNorm.ContainsKey($norm)) { $unmatched.Add("$($tab.Name): $name"); continue }
        $ruName = $ruByEnNorm[$norm]
        if (-not $owners.ContainsKey($ruName)) { $owners[$ruName] = @{} }
        $owners[$ruName][$name.ToLowerInvariant()] = $name
    }
}

$ambiguous = New-Object System.Collections.Generic.List[string]
foreach ($ruName in $owners.Keys) {
    $names = @($owners[$ruName].Values)
    if ($names.Count -eq 1) { $table[$ruName] = $names[0] }
    else { $ambiguous.Add("$ruName -> $($names -join ' | ')") }   # one Russian name, several items: left out
}

# Stable, readable JSON: one "russian": "english" pair per line, sorted.
$lines = foreach ($pair in $table.GetEnumerator()) {
    '  ' + (ConvertTo-Json $pair.Key -Compress) + ': ' + (ConvertTo-Json $pair.Value -Compress)
}
$text = "{`n" + ($lines -join ",`n") + "`n}`n"

Write-Host "names mapped: $($table.Count)"
Write-Host "not found in trade data ($($unmatched.Count)):"; $unmatched | ForEach-Object { Write-Host "  $_" }
Write-Host "ambiguous, left out ($($ambiguous.Count)):"; $ambiguous | ForEach-Object { Write-Host "  $_" }

if ($Check) {
    $current = if (Test-Path -LiteralPath $outPath) { [IO.File]::ReadAllText($outPath, $utf8) } else { '' }
    if ($current -ne $text) { Write-Host 'OUT OF DATE: run ./tools/build-ru-names.ps1'; exit 1 }
    Write-Host 'up to date'
    exit 0
}
[IO.File]::WriteAllText($outPath, $text, $utf8)
Write-Host "written: $outPath"
