; Test harness for Stash_FormatPrice (modules/stash-ninja.ahk).
; tools/test.ps1 appends the function's current source below this harness, runs the result with
; AutoHotkey v1.1 and compares the output with stash_format.expected.
#NoEnv
#NoTrayIcon
global settings := {"stash": {"decimal_comma": 1}}
out := ""
cases := [[0.2588, "exalted"], [4, "exalted"], [4.33, "exalted"], [66.4, "exalted"], [232.6, "exalted"]
	, [2.27, "divine"], [2.271, "divine"], [9.15, "divine"], [14.36, "divine"], [150.2, "divine"]
	, [0.004, "exalted"], [1.999, "divine"], ["2.39", "divine"], [12.6, "chaos"]]
For index, case in cases
	out .= case.1 " " case.2 " -> " Stash_FormatPrice(case.1, case.2) "`n"
settings.stash.decimal_comma := 0
out .= "dot: " Stash_FormatPrice(2.27, "divine") "`n"
FileAppend, %out%, *
ExitApp

