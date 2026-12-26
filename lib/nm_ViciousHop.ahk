/***********************************************************
* @description: Vicious Hop - looks for Vicious Bee in public servers where it is night,
*	then returns to the usual server
*	Hunting itself is done by nm_ViciousBee(), so its field settings and limits apply
***********************************************************/

; Globals, set in natro_macro.ahk:
; HopActive: 1 while the macro is in a public server because of Vicious Hop. Also saved, so that
;	the macro goes back to the usual server if it was stopped or restarted during a hop
; HopHiveSlot: hive slot to go back to, as a different one may be claimed in public servers

nm_ViciousHopReady() => ((ViciousHopCheck = 1) && (StingerCheck = 1)
	&& ((nowUnix() - LastViciousHop) >= ViciousHopInterval * 60)
	&& !((StingerDailyBonusCheck = 1) && ((nowUnix() - VBLastKilled) < 79200))
	&& (AutoFieldBoostActive != 1)
	&& !nm_NightInterrupt() && !nm_MondoInterrupt() && !nm_GatherBoostInterrupt())

nm_ViciousHop()
{
	global HopHiveSlot, HiveSlot, LastViciousHop, CheckNight

	if !nm_ViciousHopReady()
		return 0

	hopStart := nowUnix(), killsBefore := SessionViciousKills
	joined := nights := fails := 0
	visited := Map()

	; written first, so that a crash or restart can't cause endless hopping
	IniWrite (LastViciousHop := nowUnix()), "settings\nm_config.ini", "Collect", "LastViciousHop"
	nm_updateAction("Vicious Hop")
	HopHiveSlot := HiveSlot, nm_SetHopActive(1)
	PostSubmacroMessage("Status", 0x5552, 221, 1) ; PublicJoined: don't announce nights in public servers

	Loop ViciousHopServers
	{
		if (fails >= 3)
		{
			nm_setStatus("Error", "Vicious Hop - Unable to join public servers")
			break
		}
		if ((A_Index > 1) && nm_MondoInterrupt())
			break

		nm_setStatus("Attempting", "Vicious Hop - Server " A_Index "/" ViciousHopServers)
		if !nm_JoinPublicServer(nm_NextPublicServer(visited))
		{
			fails++
			continue
		}
		fails := 0, joined++

		if (nm_QuickDayCheck() = 1)
		{
			nm_setStatus("Detected", "Vicious Hop - Daytime, skipping server")
			continue
		}

		HiveSlot := HopHiveSlot ; start searching at the usual slot
		if ((nm_claimHiveSlot() != 1) || !HopActive)
		{
			if !HopActive
				break
			continue
		}
		if !nm_confirmNight()
		{
			if !HopActive
				break
			continue
		}

		nights++
		CheckNight := 1 ; same state as when night is detected in the usual server
		nm_ViciousBee()
		CheckNight := 0

		; a disconnect while hunting ends in the usual server, so there is nothing to leave
		if (!HopActive || ((StingerDailyBonusCheck = 1) && (SessionViciousKills > killsBefore)))
			break
	}

	nm_setStatus("Completed", "Vicious Hop`nServers: " joined " - Nights: " nights " - Kills: " (SessionViciousKills - killsBefore)
		"`nTime: " DurationFromSeconds(nowUnix() - hopStart, "hh:mm:ss"))
	nm_EndViciousHop()
	return 1
}

; go back to the usual server. Safe to call at any time, does nothing if there is no hop in progress
nm_EndViciousHop()
{
	global HiveConfirmed, CheckNight, ReconnectDelay
	if !HopActive
		return
	CheckNight := 0, HiveConfirmed := 0
	Loop 3
	{
		ReconnectDelay := 1 ; makes DisconnectCheck treat this as a requested reconnect instead of a disconnect
		CloseRoblox()
		DisconnectCheck() ; calls nm_HopReturned
		if !HopActive
			break
	}
}

; called by DisconnectCheck when it has joined the usual server
nm_HopReturned()
{
	global HiveSlot
	if !HopActive
		return
	nm_SetHopActive(0)
	if HopHiveSlot ; 0 if the hop began before a restart, HiveSlot is then still the saved one
		HiveSlot := HopHiveSlot
}

nm_SetHopActive(value)
{
	global HopActive := value
	IniWrite value, "settings\nm_config.ini", "Collect", "HopActive"
}

; Returns: job id of a public server that hasn't been visited; "" if unknown, Roblox then picks one
nm_NextPublicServer(visited)
{
	static servers := [], fetched := 0

	if ((servers.Length = 0) || (nowUnix() - fetched > 180))
	{
		servers := [], fetched := nowUnix()
		try
		{
			wr := ComObject("WinHttp.WinHttpRequest.5.1")
			wr.SetTimeouts(5000, 5000, 5000, 10000)
			wr.Open("GET", "https://games.roblox.com/v1/games/1537690962/servers/Public?sortOrder=Asc&excludeFullGames=true&limit=100", 1)
			wr.SetRequestHeader("accept", "application/json")
			wr.Send()
			wr.WaitForResponse(15)
			if (wr.Status = 200)
				servers := nm_ParseServers(wr.ResponseText)
		}
	}

	while (servers.Length > 0)
	{
		; random, because other people who hop get the same list
		id := servers.RemoveAt(Random(1, servers.Length))
		if !visited.Has(id)
			return (visited[id] := 1, id)
	}
	return ""
}

; Returns: array of job ids of servers with at least 2 free places
nm_ParseServers(text)
{
	ids := []
	for server in JSON.parse(text)["data"]
	{
		id := server.Get("id", "")
		; the id is used in a command line, so only accept a GUID
		if (RegExMatch(id, "i)^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$")
			&& (server.Get("playing", 0) <= server.Get("maxPlayers", 0) - 2))
			ids.Push(id)
	}
	return ids
}

; Returns: 1 = in game; 0 = failed
nm_JoinPublicServer(id := "")
{
	global HiveConfirmed := 0
	Click "Up"
	nm_endWalk()
	joinStart := nowUnix()
	CloseRoblox()
	try Run '"roblox://experiences/start?placeId=1537690962' (id ? ("&gameInstanceId=" id) : "") '"'
	loaded := nm_WaitForGame()
	nm_AddOfflineTime(nowUnix() - joinStart)
	if loaded
		Sleep 1500 ; GUI and character are still appearing
	else
		nm_setStatus("Failed", "Vicious Hop - Server did not load")
	return loaded
}

; Returns: 1 = loaded; 0 = timeout or disconnected
nm_WaitForGame(windowTimeout := 90, loadTimeout := 120)
{
	Loop
	{
		if GetRobloxHWND()
			break
		if (A_Index >= windowTimeout)
			return 0
		Sleep 1000
	}

	seenLoading := 0
	Loop loadTimeout
	{
		ActivateRoblox()
		if !GetRobloxClientPos()
			return 0
		pBMScreen := Gdip_BitmapFromScreen(windowX "|" windowY+30 "|" windowWidth "|" windowHeight-30)
		loading := (Gdip_ImageSearch(pBMScreen, bitmaps["loading"], , , , , 150, 4) = 1)
		loaded := (Gdip_ImageSearch(pBMScreen, bitmaps["science"], , , , , 150, 2) = 1)
		disconnected := (Gdip_ImageSearch(pBMScreen, bitmaps["disconnected"], , , , , , 2) = 1)
		Gdip_DisposeImage(pBMScreen)

		if (loaded || (seenLoading && !loading && !disconnected))
			return 1
		if disconnected
			return 0
		seenLoading := seenLoading || loading
		Sleep 1000
	}
	return 0
}

; saves the time needed to claim a hive when it is clearly day
; Returns: 1 = day; 0 = night or unknown, nm_confirmNight then decides
nm_QuickDayCheck()
{
	Loop 3
	{
		ActivateRoblox()
		if !GetRobloxClientPos()
			return 0
		pBMScreen := Gdip_BitmapFromScreen(windowX "|" windowY+windowHeight//2 "|" windowWidth "|" windowHeight//2)
		day := night := 0
		for time in ["day", "night"]
			for , bitmap in bitmaps[time]
				if (Gdip_ImageSearch(pBMScreen, bitmap, , , , , , (time = "day") ? 6 : 4) = 1)
				{
					%time% := 1
					break
				}
		Gdip_DisposeImage(pBMScreen)
		if (day != night)
			return day
		Sleep 500
	}
	return 0
}

nm_ViciousHopGUI(*)
{
	global ViciousHopGui
	GuiClose(*)
	{
		global ViciousHopGui
		if (IsSet(ViciousHopGui) && IsObject(ViciousHopGui))
			ViciousHopGui.Destroy(), ViciousHopGui := ""
	}
	Save(GuiCtrl, *)
	{
		global
		IniWrite (%GuiCtrl.Name% := GuiCtrl.Value), "settings\nm_config.ini", "Collect", GuiCtrl.Name
	}
	ResetTimer(*)
	{
		global LastViciousHop
		IniWrite (LastViciousHop := 1), "settings\nm_config.ini", "Collect", "LastViciousHop"
		MsgBox "Timer reset! The next hop will begin when the macro is started.", "Vicious Hop", 0x40040 " T10"
	}
	GuiClose()
	ViciousHopGui := Gui("+AlwaysOnTop -MinimizeBox +Owner" MainGui.Hwnd, "Vicious Hop")
	ViciousHopGui.OnEvent("Close", GuiClose)
	ViciousHopGui.SetFont("s8 cDefault Norm", "Tahoma")
	ViciousHopGui.Add("CheckBox", "x10 y10 vViciousHopCheck Checked" ViciousHopCheck, "Enable Vicious Hop (Experimental)").OnEvent("Click", Save)
	ViciousHopGui.Add("Text", "x10 y36", "Servers per hop:")
	ViciousHopGui.Add("Text", "x130 y34 w48 h18 0x201")
	ViciousHopGui.Add("UpDown", "Range1-50 vViciousHopServers", ViciousHopServers).OnEvent("Change", Save)
	ViciousHopGui.Add("Text", "x10 y58", "Minutes between hops:")
	ViciousHopGui.Add("Text", "x130 y56 w48 h18 0x201")
	ViciousHopGui.Add("UpDown", "0x80 Range10-1440 vViciousHopInterval", ViciousHopInterval).OnEvent("Change", Save)
	ViciousHopGui.Add("Button", "x186 y56 w50 h18", "Reset").OnEvent("Click", ResetTimer)
	ViciousHopGui.Add("Text", "x10 y82 w230", "
	(
	Leaves your server to join public servers, skips those where it is day, and hunts in the others. Goes back to your server when done.

	- 'Kill Vicious Bee' must be on. Its fields and 'Only Daily Bonus' also apply here.
	- You don't gather during a hop.
	- Other players can see your character.
	)")
	ViciousHopGui.Show("w250")
}
