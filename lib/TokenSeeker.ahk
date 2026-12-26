/***********************************************************
* @description: Token seeking for gather patterns (experimental), used by patterns\TokenSeeker.ahk
*	Looks for the colours saved in settings\tokens around the character and walks to the closest one.
*	Without a match it walks in a square. It ends where it began, like any other pattern.
*
* Position is in tiles relative to the start: x grows to the right, y grows forward (camera view)
***********************************************************/

nm_SeekTokens(size, reps)
{
	static samples := nm_LoadTokenSamples(), stepLength := 0.7
	radius := 5 * size
	corners := [[0, 0.7], [-0.7, 0.7], [-0.7, -0.7], [0.7, -0.7], [0.7, 0.7]]
	pos := {x: 0, y: 0}, corner := 1, chase := 0

	Loop reps * 24
	{
		dir := 0
		; after a long chase the colour is probably part of the scenery, so move on for a while
		if (chase >= 0)
			dir := nm_KeepInRadius(nm_FindToken(samples), pos, radius)
		if dir
			chase := (chase >= 12) ? -6 : (chase + 1)
		else
		{
			chase := (chase < 0) ? (chase + 1) : 0
			target := corners[corner]
			dir := nm_DirectionTo(target[1] * radius - pos.x, target[2] * radius - pos.y, stepLength)
			if !dir
			{
				corner := Mod(corner, corners.Length) + 1
				continue
			}
		}
		nm_TokenStep(dir, pos, stepLength)
	}

	Loop 40 ; return to the start
	{
		if !(dir := nm_DirectionTo(-pos.x, -pos.y, stepLength))
			break
		nm_TokenStep(dir, pos, stepLength)
	}
	; what is left is shorter than a step, but would add up over many cycles
	if (Abs(pos.x) > 0.05)
		nm_TokenStep({x: (pos.x > 0) ? -1 : 1, y: 0}, pos, Abs(pos.x))
	if (Abs(pos.y) > 0.05)
		nm_TokenStep({x: 0, y: (pos.y > 0) ? -1 : 1}, pos, Abs(pos.y))
	nm_HoldKeys(0, 0)
}

; Returns: {x, y}, each -1, 0 or 1; 0 if the distance is less than 'reached' in both directions
nm_DirectionTo(dx, dy, reached)
{
	x := (Abs(dx) < reached) ? 0 : (dx > 0) ? 1 : -1
	y := (Abs(dy) < reached) ? 0 : (dy > 0) ? 1 : -1
	; go straight if one direction is much longer than the other
	if (x && y)
		(Abs(dx) > 2.5 * Abs(dy)) ? (y := 0) : (Abs(dy) > 2.5 * Abs(dx)) ? (x := 0) : 0
	return (x || y) ? {x: x, y: y} : 0
}

nm_KeepInRadius(dir, pos, radius)
{
	if !dir
		return 0
	x := ((dir.x * pos.x > 0) && (Abs(pos.x) >= radius)) ? 0 : dir.x
	y := ((dir.y * pos.y > 0) && (Abs(pos.y) >= radius)) ? 0 : dir.y
	return (x || y) ? {x: x, y: y} : 0
}

nm_TokenStep(dir, pos, length)
{
	nm_HoldKeys(dir.x, dir.y)
	Walk(length)
	part := (dir.x && dir.y) ? 0.7071 : 1 ; diagonal movement is not faster
	pos.x += dir.x * length * part, pos.y += dir.y * length * part
}

; keys stay down between steps in the same direction, so that movement is smooth
nm_HoldKeys(x, y)
{
	static held := Map()
	want := Map()
	(x != 0) && want[(x > 0) ? RightKey : LeftKey] := 1
	(y != 0) && want[(y > 0) ? FwdKey : BackKey] := 1
	for key in held.Clone()
		if !want.Has(key)
			Send("{" key " up}"), held.Delete(key)
	for key in want
		if !held.Has(key)
			Send("{" key " down}"), held[key] := 1
}

nm_LoadTokenSamples()
{
	samples := []
	Loop Files A_WorkingDir "\settings\tokens\*.png"
		if ((pBM := Gdip_CreateBitmapFromFile(A_LoopFileFullPath)) > 0)
			samples.Push(pBM)
	return samples
}

; Returns: direction of the closest token on screen; 0 if there is none
nm_FindToken(samples)
{
	; distance from the character as a part of window height. The first is skipped: tokens that close get collected anyway
	static rings := [0.05, 0.12, 0.2, 0.3]
	if ((samples.Length = 0) || !GetRobloxClientPos() || (windowHeight < 300))
		return 0

	half := Round(rings[rings.Length] * windowHeight)
	pBMScreen := Gdip_BitmapFromScreen((windowX + windowWidth // 2 - half) "|" (windowY + windowHeight // 2 - half) "|" 2 * half "|" 2 * half)
	dir := 0
	Loop rings.Length - 1
	{
		inner := Round(rings[A_Index] * windowHeight), outer := Round(rings[A_Index + 1] * windowHeight)
		a := half - outer, b := half - inner, c := half + inner, d := half + outer
		for area in [[a, a, d, b], [a, c, d, d], [a, b, b, c], [c, b, d, c]] ; above, below, left, right
			for sample in samples
				if (Gdip_ImageSearch(pBMScreen, sample, &found, area[1], area[2], area[3], area[4], 12) = 1)
				{
					xy := StrSplit(found, ",")
					dir := nm_DirectionTo(xy[1] - half, half - xy[2], inner * 0.4)
					break 3
				}
	}
	Gdip_DisposeImage(pBMScreen)
	return dir
}
