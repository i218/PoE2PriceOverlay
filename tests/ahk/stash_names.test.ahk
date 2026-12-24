; Test harness for Stash_NameEn (modules/stash-ninja.ahk): Russian client names -> layout names.
; tools/test.ps1 appends the current source of Stash_NameEn, Blank and LLK_FileRead, runs this in
; exile-ui (so the real data\global\[stash-ninja] names ru 2.json is read) and compares the
; output with stash_names.expected.
#NoEnv
#NoTrayIcon
#Include {{APP}}\data\JSON.ahk
global vars := {"poe_version": " 2"}, settings := {"general": {"lang_client": "ru"}}
out := ""
For index, name in ["Сфера хаоса", "Божественная сфера", "Предзнаменование удачи", "Большая руна лидерства", "Ядро душ автоматизации Джиквани", "Нет такого предмета", "Chaos Orb", ""]
	out .= "ru: [" name "] -> [" Stash_NameEn(name) "]`n"
settings.general.lang_client := "english"
out .= "english client: " Stash_NameEn("Сфера хаоса") "`n"
out .= "no table for de: " Stash_NameEn("Chaossphäre", "de") "`n"
vars.poe_version := ""
out .= "poe1: " Stash_NameEn("Сфера хаоса", "ru") "`n"

; every value must be a name from the stash-tab layouts, or the lookup can never hit
vars.poe_version := " 2"
names := {}, missing := 0, count := 0
For tab, slots in JSON.Load(LLK_FileRead("data\global\[stash-ninja] tabs 2.json"))
	For index, slot in slots
		names[slot.3] := 1
For ru, en in JSON.Load(LLK_FileRead("data\global\[stash-ninja] names ru 2.json", 1))
	count += 1, missing += !names.HasKey(en)
out .= "table entries: " (count > 400 ? "more than 400" : count) ", not in layouts: " missing "`n"

; Ctrl+C text copied from a real Russian client (fixtures\ru_clipboard.txt, items split by "===="):
; parse it the way Iteminfo and Omni_ItemInfo do, with the strings from data\ru\client.txt, and
; check that the name leads to a stash tab
lang := {}
Loop, Parse, % LLK_FileRead("data\ru\client.txt", 1), `n, `r
	If RegExMatch(A_LoopField, "^\s*(items_class|items_rarity|items_stack)\s*=\s*""([^""]*)""", m)
		lang[m1] := m2
tabs := {}
For tab, slots in JSON.Load(LLK_FileRead("data\global\[stash-ninja] tabs 2.json"))
	For index, slot in slots
		tabs[slot.3] := tab
For index, clip in StrSplit(LLK_FileRead("..\tests\ahk\fixtures\ru_clipboard.txt", 1), "====")
{
	cls := rarity := name := stack := ""
	Loop, Parse, % Trim(clip, " `r`n`t"), `n, `r
	{
		If InStr(A_LoopField, "---")
			Break
		If InStr(A_LoopField, lang.items_class, 1)
			cls := StrReplace(A_LoopField, lang.items_class " ")
		If InStr(A_LoopField, lang.items_rarity, 1)
			rarity := StrReplace(A_LoopField, lang.items_rarity " ")
		If (A_Index = 3)
			name := A_LoopField
	}
	Loop, Parse, clip, `n, `r
		If InStr(A_LoopField, lang.items_stack)
			stack := SubStr(A_LoopField, InStr(A_LoopField, ":") + 2), stack := SubStr(stack, 1, InStr(stack, "/") - 1)
	en := Stash_NameEn(name, "ru")
	out .= "clipboard: class [" cls "], rarity [" rarity "], stack [" stack "], " name " -> " en " -> tab [" (tabs.HasKey(en) ? tabs[en] : "none") "]`n"
}
FileAppend, %out%, *, UTF-8
ExitApp
