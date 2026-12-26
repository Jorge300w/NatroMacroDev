/***********************************************************
* @description: Profiles - save, load and share what the macro does (fields, planters, quests, etc.)
*	A profile never contains timers, stats, or anything private such as Discord or server settings.
*	Profiles can come from other people and settings end up inside generated scripts, so every value
*	that is loaded must belong to a known setting and may only contain harmless characters.
***********************************************************/

class Profile
{
	static Folder => A_WorkingDir "\settings\profiles"
	static Header := "Natro Macro Profile v1"
	; 'Settings' and 'Status' are left out on purpose, except for the task order
	static Sections := ["Gather", "Collect", "Shrine", "Blender", "Boost", "Quests", "Planters"]
	; timers, progress and window positions
	static State := "i)^(Last\w+|VBLastKilled|HopActive|\w+QuestProgress|Planter(HarvestNow|HarvestTime|HarvestFull|Name|Field|Nectar|EstPercent|Glitter|GlitterC|SS|ManualCycle)\d"
		. "|MPlanter(Hold|Smoking)\d|Blender(Time|Count)\d|BlenderRot|ShrineRot|TimerInterval|AFB(dice|glitter)Used|FieldLast\w+|FieldNext\w+|Timers?(Gui\w+|X|Y|Open)|CurrentFieldNum|AutoFieldBoostActive)$"

	static PathOf(name) => this.Folder "\" name ".ini"
	static IsValidName(name) => RegExMatch(name, "^[\w \-()+.]{1,40}$") && !RegExMatch(name, "^[. ]|[. ]$")

	static List()
	{
		names := []
		Loop Files this.Folder "\*.ini"
			names.Push(SubStr(A_LoopFileName, 1, -4))
		return names
	}

	; Returns: Map of section -> Map of key -> current value
	static Collect()
	{
		global priorityListNumeric ; only exists dynamically, so it needs a declaration
		data := Map()
		for section in this.Sections
		{
			values := data[section] := Map()
			for key in ConfigDefaults[section]
				if !RegExMatch(key, this.State)
					values[key] := %key%
		}
		data["Settings"] := Map("priorityListNumeric", priorityListNumeric)
		for field, values in FieldDefault
			data["Field:" field] := values.Clone()
		for section, values in ManualPlanterDefaults
		{
			current := data["Manual:" section] := Map()
			for key in values
				current[key] := %key%
		}
		return data
	}

	static Save(name)
	{
		text := "; " this.Header "`n"
		for section, values in this.Collect()
		{
			text .= "`n[" section "]`n"
			for key, value in values
				text .= key "=" value "`n"
		}
		if !DirExist(this.Folder)
			DirCreate this.Folder
		file := FileOpen(this.PathOf(name), "w", "UTF-8"), file.Write(text), file.Close()
	}

	; Returns: {data, rejected} with only the values that are safe to use; 0 if this is not a profile
	static Read(path)
	{
		text := FileRead(path, "UTF-8")
		if !InStr(SubStr(text, 1, 100), this.Header)
			return 0

		data := Map(), rejected := [], section := "", known := this.Collect()
		Loop Parse text, "`n", "`r"
		{
			line := Trim(A_LoopField)
			if ((line = "") || (SubStr(line, 1, 1) = ";"))
				continue
			if RegExMatch(line, "^\[(.+)\]$", &match)
			{
				section := match[1]
				continue
			}
			if !(p := InStr(line, "="))
				continue
			key := SubStr(line, 1, p - 1), value := SubStr(line, p + 1)
			if !(known.Has(section) && known[section].Has(key) && this.IsValidValue(section, key, value))
			{
				rejected.Push(section "/" key)
				continue
			}
			if !data.Has(section)
				data[section] := Map()
			data[section][key] := value
		}
		return {data: data, rejected: rejected}
	}

	static IsValidValue(section, key, value)
	{
		if (StrLen(value) > 60)
			return false
		if (key = "priorityListNumeric")
		{
			Loop 8
				if !InStr(value, A_Index)
					return false
			return (StrLen(value) = 8)
		}
		; pattern names come from file names, and are only used inside double quotes
		if (RegExMatch(key, "i)^FieldPattern\d$") || (InStr(section, "Field:") && (key = "pattern")))
			return !RegExMatch(value, "[```"\x00-\x1f]")
		default := ConfigDefaults.Has(section) ? ConfigDefaults[section][key] : ""
		return RegExMatch(value, IsNumber(default) ? "^[\w.\-]*$" : "^[\w .+\-]*$") ? true : false
	}

	static Write(data)
	{
		for section, values in data
			for key, value in values
			{
				if InStr(section, "Field:")
					IniWrite value, "settings\field_config.ini", SubStr(section, 7), key
				else if InStr(section, "Manual:")
					IniWrite value, "settings\manual_planters.ini", SubStr(section, 8), key
				else if (String(%key%) != value)
					IniWrite value, "settings\nm_config.ini", section, key
			}
	}

	; Returns: text describing what a profile will do, so that nothing in it is a surprise
	static Describe(profile)
	{
		Get(section, key, default := "") => (profile.data.Has(section) ? profile.data[section].Get(key, default) : default)
		text := "Fields:"
		Loop 3
			if ((field := Get("Gather", "FieldName" A_Index, "None")) != "None")
				text .= " " field " (" Get("Gather", "FieldPattern" A_Index) ")"
		mode := Get("Planters", "PlanterMode", 0)
		text .= "`nPlanters: " ((mode = 1) ? "Manual" : (mode = 2) ? "Planters+" : "Off")

		uses := ""
		if (Get("Boost", "StickerStackCheck") = 1)
			uses .= "`n- Sticker Stack: " Get("Boost", "StickerStackItem")
				. ((Get("Boost", "StickerStackHive") = 1) ? ", Hive Skins" : "") ((Get("Boost", "StickerStackCub") = 1) ? ", Cub Skins" : "")
				. ((Get("Boost", "StickerStackVoucher") = 1) ? ", Vouchers" : "")
		Loop 2
			if ((Get("Shrine", "ShrineCheck") = 1) && !RegExMatch(item := Get("Shrine", "ShrineItem" A_Index), "^(None)?$"))
				uses .= "`n- Wind Shrine: " Get("Shrine", "ShrineAmount" A_Index) "x " item
		Loop 3
			if ((Get("Blender", "BlenderCheck") = 1) && !RegExMatch(item := Get("Blender", "BlenderItem" A_Index), "^(None)?$"))
				uses .= "`n- Blender: " Get("Blender", "BlenderAmount" A_Index) "x " item
		if (Get("Collect", "AntPassBuyCheck") = 1)
			uses .= "`n- Tickets for Ant Passes"
		if (Get("Collect", "ViciousHopCheck") = 1)
			uses .= "`n- Vicious Hop: joins public servers"
		if (uses != "")
			text .= "`n`nTHIS PROFILE USES ITEMS OR LEAVES YOUR SERVER:" uses
		if (profile.rejected.Length > 0)
			text .= "`n`n" profile.rejected.Length " unknown or invalid setting(s) will be ignored."
		return text
	}
}

nm_ProfilesGUI(*)
{
	global ProfilesGui
	static autoSave := "Before last load"
	GuiClose(*)
	{
		global ProfilesGui
		if (IsSet(ProfilesGui) && IsObject(ProfilesGui))
			ProfilesGui.Destroy(), ProfilesGui := ""
	}
	Refresh(select := "")
	{
		ProfilesGui["List"].Delete(), ProfilesGui["List"].Add(Profile.List())
		if (select != "")
			try ProfilesGui["List"].Choose(select)
	}
	Notify(text, options := 0x40040) => MsgBox(text, "Profiles", options " Owner" ProfilesGui.Hwnd)
	SaveProfile(*)
	{
		input := InputBox("Profile name:", "Save Profile", "w220 h100 Owner" ProfilesGui.Hwnd, ProfilesGui["List"].Text)
		name := Trim(input.Value)
		if (input.Result != "OK")
			return
		if !Profile.IsValidName(name)
			return Notify("Use 1 to 40 letters, numbers, spaces, or any of - _ ( ) + .", 0x40030)
		if (FileExist(Profile.PathOf(name)) && (Notify("Replace '" name "'?", 0x40034) != "Yes"))
			return
		try
			Profile.Save(name)
		catch as e
			return Notify("Could not save the profile!`n" e.Message, 0x40010)
		Refresh(name)
	}
	LoadProfile(*)
	{
		if ((name := ProfilesGui["List"].Text) = "")
			return Notify("Choose a profile first.", 0x40030)
		Apply(Profile.PathOf(name), name)
	}
	ImportProfile(*)
	{
		ProfilesGui.Opt("+OwnDialogs")
		if ((path := FileSelect(1, , "Import Profile", "Profiles (*.ini)")) = "")
			return
		SplitPath path, , , , &name
		if !Profile.IsValidName(name)
			name := "Imported"
		try
			imported := Profile.Read(path)
		catch
			imported := 0
		if !imported
			return Notify("This file is not a Natro Macro profile!", 0x40010)
		if (FileExist(Profile.PathOf(name)) && (Notify("Replace '" name "'?", 0x40034) != "Yes"))
			return
		if !DirExist(Profile.Folder)
			DirCreate Profile.Folder
		if (path != Profile.PathOf(name))
			FileCopy path, Profile.PathOf(name), 1
		Refresh(name)
		Notify("Imported '" name "'. Press 'Load' to use it.`n`n" Profile.Describe(imported))
	}
	Apply(path, name)
	{
		try
			loaded := Profile.Read(path)
		catch
			loaded := 0
		if !loaded
			return Notify("This file is not a Natro Macro profile!", 0x40010)
		if (Notify("Load '" name "'?`n`n" Profile.Describe(loaded) "`n`nYour current setup will be saved as '" autoSave "'.`nThe macro will then restart.", 0x40034) != "Yes")
			return
		try
		{
			if (name != autoSave)
				Profile.Save(autoSave)
			Profile.Write(loaded.data)
		}
		catch as e
			return Notify("Could not load the profile!`n" e.Message, 0x40010)
		Reload
		Sleep 10000
	}
	DeleteProfile(*)
	{
		if (((name := ProfilesGui["List"].Text) != "") && (Notify("Delete '" name "'?", 0x40034) = "Yes"))
			FileRecycle(Profile.PathOf(name)), Refresh()
	}
	OpenFolder(*)
	{
		if !DirExist(Profile.Folder)
			DirCreate Profile.Folder
		Run 'explorer.exe "' Profile.Folder '"'
	}

	GuiClose()
	ProfilesGui := Gui("+AlwaysOnTop -MinimizeBox +Owner" MainGui.Hwnd, "Profiles")
	ProfilesGui.OnEvent("Close", GuiClose)
	ProfilesGui.SetFont("s8 cDefault Norm", "Tahoma")
	ProfilesGui.Add("ListBox", "x10 y10 w170 h134 vList", Profile.List()).OnEvent("DoubleClick", LoadProfile)
	ProfilesGui.Add("Button", "x188 y9 w84 h20", "Load").OnEvent("Click", LoadProfile)
	ProfilesGui.Add("Button", "xp yp+23 wp hp", "Save As...").OnEvent("Click", SaveProfile)
	ProfilesGui.Add("Button", "xp yp+23 wp hp", "Import...").OnEvent("Click", ImportProfile)
	ProfilesGui.Add("Button", "xp yp+23 wp hp", "Open Folder").OnEvent("Click", OpenFolder)
	ProfilesGui.Add("Button", "xp yp+23 wp hp", "Delete").OnEvent("Click", DeleteProfile)
	ProfilesGui.Add("Text", "x10 y150 w262", "Profiles contain what the macro does, not your timers, hive, hotkeys, server links or Discord settings, so they are safe to share.")
	ProfilesGui.Show("w282 h200")
}

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
; SETUP CHECK
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
; Returns: array of texts, one for each setting that won't do what the user expects
nm_CheckSetup()
{
	global discordCheck, discordMode, webhook, bottoken, PublicFallback ; these only exist dynamically, so they need a declaration
	static vbBees := Map("Pepper", 35, "MountainTop", 25, "Rose", 15, "Cactus", 15, "Spider", 5, "Clover", 0)
	problems := []

	fields := 0
	Loop 3
	{
		if (FieldName%A_Index% = "None")
			continue
		fields++
		if !patterns.Has(FieldPattern%A_Index%)
			problems.Push("Gather: the pattern '" FieldPattern%A_Index% "' of field " A_Index " is not installed")
		else if ((FieldPattern%A_Index% = "TokenSeeker") && !FileExist("settings\tokens\*.png"))
			problems.Push("Gather: TokenSeeker has no samples, so it only walks in squares (Misc > Token Samples)")
	}
	if (fields = 0)
		problems.Push("Gather: no field is selected")

	if (PlanterMode = 1)
	{
		cycles := 0
		Loop 3
			cycles += (MSlot%A_Index%Cycle1Planter && MSlot%A_Index%Cycle1Field) ? 1 : 0
		if (cycles = 0)
			problems.Push("Planters: manual mode is on, but no slot has a planter and field in cycle 1")
	}
	else if (PlanterMode = 2)
	{
		if (MaxAllowedPlanters = 0)
			problems.Push("Planters: Planters+ is on, but 'Max Planters' is 0")
		planters := fields := 0
		for name in ["Plastic", "Candy", "BlueClay", "RedClay", "Tacky", "Pesticide", "HeatTreated", "Hydroponic", "Petal", "Paper", "Ticket"]
			planters += %name%PlanterCheck
		for name in ["Bamboo", "BlueFlower", "Cactus", "Clover", "Coconut", "Dandelion", "MountainTop", "Mushroom", "Pepper", "PineTree", "Pineapple", "Pumpkin", "Rose", "Spider", "Strawberry", "Stump", "Sunflower"]
			fields += %name%FieldCheck
		if (planters + PlanterOfPlentyCheck = 0)
			problems.Push("Planters: Planters+ is on, but no planter is allowed")
		if (fields = 0)
			problems.Push("Planters: Planters+ is on, but no field is allowed")
	}

	if (StingerCheck = 1)
	{
		usable := 0
		for field, bees in vbBees
			usable += (Stinger%field%Check && (HiveBees >= bees)) ? 1 : 0
		if (usable = 0)
			problems.Push("Stingers: no field is selected that a hive with " HiveBees " bees can enter")
	}
	else if (ViciousHopCheck = 1)
		problems.Push("Stingers: Vicious Hop needs 'Kill Vicious Bee' to be on")

	for name in ["PrivServer", "FallbackServer1", "FallbackServer2", "FallbackServer3"]
		if ((%name% != "") && !RegExMatch(%name%, "i)(privateServerLinkCode=.{32}|share\?code=.{32}&type=Server)"))
			problems.Push("Reconnect: the link in " ((name = "PrivServer") ? "'Private Server Link'" : "'Fallback Server " SubStr(name, -1) "'") " is not valid")
	if ((PrivServer = "") && (PublicFallback = 0))
		problems.Push("Reconnect: there is no private server link, and falling back to a public server is off")

	if (discordCheck = 1)
	{
		if ((discordMode = 0) && !RegExMatch(webhook, "i)^https:\/\/(canary\.|ptb\.)?(discord|discordapp)\.com\/api\/webhooks\/([\d]+)\/([a-z0-9_-]+)$"))
			problems.Push("Discord: the webhook URL is not valid")
		else if ((discordMode = 1) && (bottoken = ""))
			problems.Push("Discord: bot mode is on, but there is no bot token")
	}

	if (A_ScreenDPI != 96)
		problems.Push("Windows: display scale must be 100%")
	return problems
}

nm_CheckSetupButton(*)
{
	text := ""
	for problem in (problems := nm_CheckSetup())
		text .= "- " problem "`n"
	MsgBox (problems.Length = 0) ? "No problems were found in your settings." : text, "Check Setup"
		, ((problems.Length = 0) ? 0x40040 : 0x40030) " Owner" MainGui.Hwnd
}
