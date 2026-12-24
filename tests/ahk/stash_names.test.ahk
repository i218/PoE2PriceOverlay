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
FileAppend, %out%, *, UTF-8
ExitApp
