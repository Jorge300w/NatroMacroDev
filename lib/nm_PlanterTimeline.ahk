/***********************************************************
* @description: Planter Timeline - shows what is planted, when it will be harvested and,
*	for manual planters, what comes next
***********************************************************/

; Returns: array of {start, finish, name, field, nectar, current} for a planter slot, oldest first
; Times are unix times. Items after the current planter are projections: they assume that every
; harvest happens on time and that no slot has to be skipped because of another one
nm_PlanterSchedule(slot, now, horizon)
{
	static intervals := Map("30 mins", 0.5, "1 hour", 1, "2 hours", 2, "3 hours", 3, "4 hours", 4, "5 hours", 5, "6 hours", 6)
	items := [], next := now, cycle := PlanterManualCycle%slot%

	if (PlanterName%slot% != "None")
	{
		items.Push({start: now, finish: PlanterHarvestTime%slot%, name: PlanterName%slot%
			, field: PlanterField%slot%, nectar: PlanterNectar%slot%, current: 1})
		next := Max(now, PlanterHarvestTime%slot%), cycle++
	}

	; Planters+ chooses each planter when the last one is harvested, so only manual cycles can be projected
	if ((PlanterMode != 1) || !MSlot%slot%Cycle1Field)
		return items

	while ((next < now + horizon) && (A_Index <= 50))
	{
		cycle := (cycle > MSlot%slot%MaxCycle) ? 1 : cycle
		field := MSlot%slot%Cycle%cycle%Field, planter := MSlot%slot%Cycle%cycle%Planter
		if (!field || !planter)
			break
		name := StrReplace(planter, " ") ((planter = "Planter Of Plenty") ? "" : "Planter")
		hours := (MSlot%slot%Cycle%cycle%AutoFull = "Full") ? nm_PlanterGrowHours(field, name) : intervals.Get(MHarvestInterval, 2)
		items.Push({start: next, finish: next + Round(hours * 3600), name: name, field: field, nectar: nm_FieldNectar(field), current: 0})
		next += Round(hours * 3600), cycle++
	}
	return items
}

nm_PlanterGrowHours(field, name)
{
	field := StrReplace(field, " ")
	try
		for v in %field%Planters
			if (v[1] = name)
				return v[4]
	return 2
}

nm_FieldNectar(field)
{
	static nectars := Map("Dandelion", "Comforting", "Bamboo", "Comforting", "Pine Tree", "Comforting"
		, "Coconut", "Refreshing", "Strawberry", "Refreshing", "Blue Flower", "Refreshing"
		, "Pineapple", "Satisfying", "Sunflower", "Satisfying", "Pumpkin", "Satisfying"
		, "Stump", "Motivating", "Spider", "Motivating", "Mushroom", "Motivating", "Rose", "Motivating"
		, "Pepper", "Invigorating", "Mountain Top", "Invigorating", "Clover", "Invigorating", "Cactus", "Invigorating")
	return nectars.Get(StrTitle(field), "None")
}

nm_PlanterTimelineGUI(*)
{
	global PlanterTimelineGui
	GuiClose(*)
	{
		global PlanterTimelineGui
		SetTimer nm_DrawPlanterTimeline, 0
		if (IsSet(PlanterTimelineGui) && IsObject(PlanterTimelineGui))
			PlanterTimelineGui.Destroy(), PlanterTimelineGui := ""
	}
	GuiClose()
	PlanterTimelineGui := Gui("-MinimizeBox +Owner" MainGui.Hwnd, "Planter Timeline")
	PlanterTimelineGui.OnEvent("Close", GuiClose)
	PlanterTimelineGui.SetFont("s8 cDefault Norm", "Tahoma")
	PlanterTimelineGui.Add("Text", "x10 y11", "Show next:")
	PlanterTimelineGui.Add("DropDownList", "x72 y7 w80 vHours Choose2", ["6 hours", "12 hours", "24 hours", "48 hours"]).OnEvent("Change", (*) => nm_DrawPlanterTimeline())
	PlanterTimelineGui.Add("Text", "x165 y11 w465 vInfo")
	PlanterTimelineGui.Add("Picture", "x10 y34 w620 h176 vTimeline")
	nm_DrawPlanterTimeline()
	PlanterTimelineGui.Show("w640 h220")
	SetTimer nm_DrawPlanterTimeline, 10000
}

nm_DrawPlanterTimeline()
{
	if !(IsSet(PlanterTimelineGui) && IsObject(PlanterTimelineGui))
		return
	horizon := Integer(StrSplit(PlanterTimelineGui["Hours"].Text, " ")[1]) * 3600
	PlanterTimelineGui["Info"].Text := (PlanterMode = 0) ? "Planters are turned off."
		: (PlanterMode = 1) ? "Lighter blocks are planned cycles, assuming every harvest is on time."
		: "Planters+ picks each planter when a slot is free, so only current planters are shown."
	pBM := nm_PlanterTimelineBitmap(620, 176, nowUnix(), horizon), hBM := Gdip_CreateHBITMAPFromBitmap(pBM)
	PlanterTimelineGui["Timeline"].Value := "HBITMAP:*" hBM
	Gdip_DisposeImage(pBM), DllCall("DeleteObject", "Ptr", hBM)
}

nm_PlanterTimelineBitmap(w, h, now, horizon)
{
	static colors := Map("Comforting", 0x7E9EB3, "Motivating", 0x937DB3, "Satisfying", 0xB398A7, "Refreshing", 0x78B375, "Invigorating", 0xB35951)
	left := 50, top := 20, rowH := (h - top) // 3, scale := (w - left) / horizon

	pBM := Gdip_CreateBitmap(w, h), G := Gdip_GraphicsFromImage(pBM)
	Gdip_SetSmoothingMode(G, 4), Gdip_SetTextRenderingHint(G, 5)
	Fill(color, x, y, width, height) => (b := Gdip_BrushCreateSolid(color), Gdip_FillRectangle(G, b, x, y, width, height), Gdip_DeleteBrush(b))
	Label(text, x, y, width, size := 11, color := "ff202020", align := "Left") =>
		Gdip_TextToGraphics(G, text, "s" size " " align " c" color " x" Round(x) " y" Round(y) " NoWrap", "Tahoma", Max(1, Round(width)), size + 5)
	Clock(time) => FormatTime(DateAdd(A_Now, time - now, "Seconds"), "HH:mm")

	Fill(0xffffffff, 0, 0, w, h)

	; time axis, local time on whole hours
	step := (horizon <= 21600) ? 1 : (horizon <= 43200) ? 2 : (horizon <= 86400) ? 4 : 8
	t := now + 3600 - Mod(A_Min * 60 + A_Sec, 3600)
	while (t < now + horizon)
	{
		if (Mod(Integer(SubStr(Clock(t), 1, 2)), step) = 0)
		{
			x := left + (t - now) * scale
			Fill(0xffdddddd, x, top, 1, h - top)
			Label(Clock(t), x - 20, 3, 40, 10, "ff707070", "Center")
		}
		t += 3600
	}

	Loop 3
	{
		y := top + (A_Index - 1) * rowH
		Fill(0xffbbbbbb, 0, y, w, 1)
		Label("Slot " A_Index, 5, y + rowH // 2 - 8, left - 5, 12)

		items := nm_PlanterSchedule(A_Index, now, horizon)
		if (items.Length = 0)
			Label((PlanterMode = 0) ? "Off" : "Empty", left + 8, y + rowH // 2 - 8, 200, 11, "ff909090")

		prevEnd := 0
		for item in items
		{
			color := colors.Get(StrTitle(item.nectar), 0x999999)
			x1 := Max(prevEnd, left + (item.start - now) * scale) ; a planter that is ready has a fixed width
			ready := (item.current && (item.finish <= now))
			x2 := ready ? (left + 130) : Min(w, left + (item.finish - now) * scale)
			prevEnd := x2, width := Max(3, x2 - x1 - 1)
			Fill((item.current ? 0xff000000 : 0x70000000) | color, x1, y + 5, width, rowH - 9)
			if (width < 34)
				continue
			textColor := item.current ? "ffffffff" : "ff202020"
			Label(item.field, x1 + 4, y + 7, width - 5, 11, textColor)
			Label(StrReplace(StrReplace(item.name, "PlanterOf"), "Planter"), x1 + 4, y + 20, width - 5, 10, textColor)
			Label(ready ? ((MPlanterHold%A_Index% = 1) ? "Held" : "Ready to harvest") : (((width < 70) ? "" : "until ") Clock(item.finish)), x1 + 4, y + 32, width - 5, 10, textColor)
		}
	}
	Gdip_DeleteGraphics(G)
	return pBM
}
