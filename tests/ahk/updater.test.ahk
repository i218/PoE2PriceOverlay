; Test harness for the fork's updater (Update_* in modules/_functions.ahk): versions, the GitHub
; release list, release notes, SHA-256 and installing a release zip over a tool folder.
; tools/test.ps1 appends the current source of those functions and runs this in exile-ui.
#NoEnv
#NoTrayIcon
#Include {{APP}}\data\JSON.ahk
out := ""

; versions
For index, pair in [["0.2.0", "0.1.1"], ["0.10.0", "0.9.0"], ["1.0.0", "0.99.99"], ["0.2.0", "0.2.0"], ["0.1.9", "0.2.0"], ["0.3.0", "dev"], ["v0.3.0", "0.2.0"], ["0.3", "0.2.0"], ["", "0.2.0"]]
	out .= "newer [" pair.1 "] than [" pair.2 "]: " Update_IsNewer(pair.1, pair.2) "`n"

; release list
releases := Update_Releases(LLK_FileRead("..\tests\ahk\fixtures\github_releases.json", 1))
For index, release in releases
{
	out .= "release " release.version " " release.date " " release.url " zip=" release.zip " sha=" release.sha256 "`n"
	For i, line in release.notes
		out .= "  note: " line "`n"
}
ru := Update_Releases(LLK_FileRead("..\tests\ahk\fixtures\github_releases.json", 1), "ru")
For i, line in ru.1.notes
	out .= "ru note: " line "`n"
out .= "ru without translation: " ru.2.notes.1 "`n"
out .= "broken json: " Update_Releases("<html>not found</html>").Count() ", empty: " Update_Releases("").Count() "`n"

; installed version
out .= "local version in exile-ui (git checkout): " Update_LocalVersion() "`n"

; SHA-256 (Windows CNG)
temp := A_Temp "\poe2po-updater-" A_TickCount
FileCreateDir, % temp
FileAppend, abc, % temp "\abc.txt"
FileAppend, , % temp "\empty.txt"
out .= "sha256(abc): " Update_FileSHA256(temp "\abc.txt") "`n"
out .= "sha256(empty): " Update_FileSHA256(temp "\empty.txt") "`n"
out .= "sha256(missing): [" Update_FileSHA256(temp "\missing.txt") "]`n"

; install: a package zip shaped like releases/build.ps1 output, over an existing tool folder
package := temp "\src\PoE2PriceOverlay-9.9.9-win"
FileCreateDir, % package "\modules"
FileAppend, new script, % package "\Exile UI.ahk"
FileAppend, new module, % package "\modules\a.ahk"
FileAppend, % "{""version"": ""9.9.9""}", % package "\release.json"
target := temp "\tool"
FileCreateDir, % target "\modules"
FileCreateDir, % target "\ini"
FileAppend, old script, % target "\Exile UI.ahk"
FileAppend, old module, % target "\modules\a.ahk"
FileAppend, old only, % target "\modules\stale.ahk"
FileAppend, my settings, % target "\ini\config.ini"
FileAppend, % "{""version"": ""9.9.8""}", % target "\release.json"
zip := temp "\package.zip"
RunWait, % "powershell -NoProfile -Command ""Add-Type -AssemblyName System.IO.Compression.FileSystem; [IO.Compression.ZipFile]::CreateFromDirectory('" temp "\src', '" zip "', 'Optimal', $false)""",, Hide
FileCreateDir, % temp "\work"
sha := Update_FileSHA256(zip)
; cross-check with .NET (no PowerShell module needed, so it also runs on the CI image)
RunWait, % "powershell -NoProfile -ExecutionPolicy Bypass -Command ""[IO.File]::WriteAllText('" temp "\zip.sha', (-join ([Security.Cryptography.SHA256]::Create().ComputeHash([IO.File]::ReadAllBytes('" zip "')) | ForEach-Object { $_.ToString('x2') })))""",, Hide
FileRead, expected, % temp "\zip.sha"
out .= "sha256 matches .NET: " (sha != "" && sha = expected) "`n"

out .= "wrong checksum: " Update_Install(zip, "0000", "9.9.9", target, temp "\work") ", script: " ReadFile(target "\Exile UI.ahk") "`n"
out .= "no checksum: " Update_Install(zip, "", "9.9.9", target, temp "\work") "`n"
out .= "other version: " Update_Install(zip, sha, "9.9.7", target, temp "\work") ", script: " ReadFile(target "\Exile UI.ahk") "`n"
out .= "install: " Update_Install(zip, sha, "9.9.9", target, temp "\work") "`n"
For index, file in ["Exile UI.ahk", "modules\a.ahk", "modules\stale.ahk", "ini\config.ini"]
	out .= "  " file ": " ReadFile(target "\" file) "`n"
out .= "  installed version: " Update_LocalVersion(target) ", work folder left: " (FileExist(temp "\work\PoE2PriceOverlay-9.9.9-win") ? "yes" : "no") "`n"

FileRemoveDir, % temp, 1
FileAppend, %out%, *, UTF-8
ExitApp

ReadFile(file)
{
	FileRead, text, % file
	Return ErrorLevel ? "(missing)" : text
}
