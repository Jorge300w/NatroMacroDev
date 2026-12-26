/***********************************************************
* @description: Token Samples - saves the colours that the TokenSeeker pattern looks for
***********************************************************/

nm_TokenSamplesGUI(*)
{
	global TokenSamplesGui
	static folder := A_WorkingDir "\settings\tokens"
	GuiClose(*)
	{
		global TokenSamplesGui
		if (IsSet(TokenSamplesGui) && IsObject(TokenSamplesGui))
			TokenSamplesGui.Destroy(), TokenSamplesGui := ""
	}
	Notify(text, options := 0x40040) => MsgBox(text, "Token Samples", options " Owner" TokenSamplesGui.Hwnd)
	Refresh()
	{
		names := []
		Loop Files folder "\*.png"
			names.Push(SubStr(A_LoopFileName, 1, -4))
		TokenSamplesGui["List"].Delete(), TokenSamplesGui["List"].Add(names)
	}
	Capture(*)
	{
		input := InputBox("Name of the token (e.g. Honey):", "Add Sample", "w240 h100 Owner" TokenSamplesGui.Hwnd)
		if (input.Result != "OK")
			return
		if !RegExMatch(name := Trim(input.Value), "^[\w \-]{1,30}$")
			return Notify("Use 1 to 30 letters, numbers, spaces, - or _", 0x40030)
		Loop 5
		{
			ToolTip "Point at a flat part of the token's colour, without a symbol or edge.`nCapturing in " (6 - A_Index)
			Sleep 1000
		}
		ToolTip
		MouseGetPos &x, &y
		sample := nm_TokenSampleFromScreen(x, y)
		if !sample.uniform
			return Notify("The colour under the cursor was not flat enough. Try again, away from edges and symbols.", 0x40030)
		if (sample.matches >= 400)
		{
			if (Notify("This colour appears all over the screen, so the pattern would follow the scenery.`nSave it anyway?", 0x40134) != "Yes")
				return Gdip_DisposeImage(sample.bitmap)
		}
		if !DirExist(folder)
			DirCreate folder
		Gdip_SaveBitmapToFile(sample.bitmap, folder "\" name ".png"), Gdip_DisposeImage(sample.bitmap)
		Refresh()
	}
	DeleteSample(*)
	{
		if ((name := TokenSamplesGui["List"].Text) != "")
			FileRecycle(folder "\" name ".png"), Refresh()
	}

	GuiClose()
	TokenSamplesGui := Gui("+AlwaysOnTop -MinimizeBox +Owner" MainGui.Hwnd, "Token Samples")
	TokenSamplesGui.OnEvent("Close", GuiClose)
	TokenSamplesGui.SetFont("s8 cDefault Norm", "Tahoma")
	TokenSamplesGui.Add("ListBox", "x10 y10 w150 h90 vList")
	TokenSamplesGui.Add("Button", "x168 y9 w84 h22", "Add...").OnEvent("Click", Capture)
	TokenSamplesGui.Add("Button", "xp yp+26 wp hp", "Delete").OnEvent("Click", DeleteSample)
	TokenSamplesGui.Add("Text", "x10 y106 w242", "
	(
	Used by the 'TokenSeeker' gather pattern (experimental), which walks to the closest token with one of these colours.

	Add samples while standing in the field, with the camera as it is when gathering. Avoid colours that flowers or the field also have.
	)")
	Refresh()
	TokenSamplesGui.Show("w262 h216")
}

; Returns: {bitmap, uniform, matches}, bitmap is a solid 4x4 square with the average colour at a point on the screen
nm_TokenSampleFromScreen(x, y)
{
	pBMArea := Gdip_BitmapFromScreen((x - 2) "|" (y - 2) "|5|5")
	pixels := [], sum := [0, 0, 0]
	Loop 25
	{
		color := Gdip_GetPixel(pBMArea, Mod(A_Index - 1, 5), (A_Index - 1) // 5)
		pixels.Push(rgb := [(color >> 16) & 0xFF, (color >> 8) & 0xFF, color & 0xFF])
		Loop 3
			sum[A_Index] += rgb[A_Index]
	}
	Gdip_DisposeImage(pBMArea)

	uniform := true
	for channel, total in sum.Clone()
	{
		sum[channel] := Round(total / 25)
		for rgb in pixels
			if (Abs(rgb[channel] - sum[channel]) > 20)
				uniform := false
	}
	if !uniform
		return {bitmap: 0, uniform: false, matches: 0}

	bitmap := Gdip_CreateBitmap(4, 4), G := Gdip_GraphicsFromImage(bitmap)
	Gdip_GraphicsClear(G, 0xFF000000 | (sum[1] << 16) | (sum[2] << 8) | sum[3]), Gdip_DeleteGraphics(G)

	matches := 0
	if GetRobloxClientPos()
	{
		pBMScreen := Gdip_BitmapFromScreen(windowX "|" windowY + windowHeight // 5 "|" windowWidth "|" windowHeight * 3 // 5)
		matches := Gdip_ImageSearch(pBMScreen, bitmap, , , , , , 12, , , 400)
		Gdip_DisposeImage(pBMScreen)
	}
	return {bitmap: bitmap, uniform: true, matches: matches}
}
