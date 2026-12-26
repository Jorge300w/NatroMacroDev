/***********************************************************
* @description: Logs every runtime error to settings\error_log.txt and,
*	unless the user has turned off 'Hide Errors', hides the error dialog
*
* Errors come in two kinds (see OnError in the AHK documentation):
*	- 'Return': continuable, the failed line is skipped and the thread goes on
*	- 'Exit' / 'ExitApp': thrown, the thread always ends
* An error dialog for the second kind blocks the thread until someone clicks it,
* while heartbeats are still answered. Unattended scripts must therefore never show it.
***********************************************************/

HideErrors := IniRead(ErrorLog.Root "\settings\nm_config.ini", "Settings", "HideErrors", 1)
OnError nm_OnError

nm_OnError(e, mode)
{
	global HideErrors
	try ErrorLog.Write(e, mode)
	if !HideErrors
		return 0
	if (mode = "Return")
		return -1
	return ErrorLog.IsUnattended() ? 1 : 0
}

class ErrorLog
{
	; A_LineFile is used because scripts run from stdin have a different A_ScriptDir
	static Root := RegExReplace(A_LineFile, "i)\\lib\\[^\\]+$")
	static Path := this.Root "\settings\error_log.txt"
	static MaxSize := 1048576
	static Seen := Map()

	; true if nobody can be expected to answer a dialog from this script
	static IsUnattended()
	{
		global MacroState
		switch A_ScriptName, 0
		{
			case "natro_macro.ahk": return (IsSet(MacroState) && (MacroState = 2))
			case "Status.ahk", "background.ahk", "Heartbeat.ahk", "StatMonitor.ahk": return true
			default: return false
		}
	}

	static Write(e, mode)
	{
		isErr := (e is Error)
		message := isErr ? e.Message : ("Thrown value: " ((e is Primitive) ? e : Type(e)))
		where := isErr ? (RegExReplace(e.File, "^.*\\") ":" e.Line) : "unknown"

		; a skipped error can repeat every loop, so only write occurrences 1, 10, 100, ...
		key := where "|" message
		count := this.Seen[key] := this.Seen.Get(key, 0) + 1
		if !RegExMatch(count, "^10*$")
			return

		text := "[" FormatTime(, "yyyy-MM-dd HH:mm:ss") "] " A_ScriptName " | " where " | " (isErr ? Type(e) : "Throw") ": " message
			. ((isErr && (e.Extra != "")) ? (" (" e.Extra ")") : "")
			. ((isErr && (e.What != "")) ? (" in " e.What) : "")
			. ((mode = "Return") ? "" : " [thread ended]")
			. ((count > 1) ? (" [x" count "]") : "")
		text := this.Redact(RegExReplace(text, "\s*[\r\n]+\s*", " "))

		if (FileExist(this.Path) && (FileGetSize(this.Path) > this.MaxSize))
			FileMove this.Path, this.Root "\settings\error_log.old.txt", 1
		FileAppend text "`n", this.Path, "UTF-8"
	}

	; users share this file when asking for help, so it must not contain anything secret
	static Redact(text)
	{
		text := RegExReplace(text, "i)(api/webhooks/)[^\s)`"']+", "$1<hidden>")
		text := RegExReplace(text, "i)((?:linkcode|share\?code|share_links\?code)=)[^\s&)`"']+", "$1<hidden>")
		text := RegExReplace(text, "[\w-]{23,28}\.[\w-]{6,7}\.[\w-]{27,}", "<hidden>") ; bot token
		return StrReplace(text, EnvGet("USERPROFILE"), "%USERPROFILE%")
	}

	; returns the last lines of the log, newest last
	static Tail(lines := 5)
	{
		if !FileExist(this.Path)
			return ""
		text := RTrim(FileRead(this.Path, "UTF-8"), "`r`n")
		return SubStr(text, (pos := InStr(text, "`n", , -1, -lines)) ? (pos + 1) : 1)
	}
}
