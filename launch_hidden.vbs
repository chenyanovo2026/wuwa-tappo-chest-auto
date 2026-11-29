' Starts chest_auto.ps1 with no visible window.
' Place next to chest_auto.ps1, or copy it into the Startup folder for autostart.
Option Explicit
Dim fso, sh, dir, script
Set fso = CreateObject("Scripting.FileSystemObject")
Set sh = CreateObject("WScript.Shell")
dir = fso.GetParentFolderName(WScript.ScriptFullName)
script = fso.BuildPath(dir, "chest_auto.ps1")
If Not fso.FileExists(script) Then
    WScript.Quit 1
End If
sh.CurrentDirectory = dir
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & script & """", 0, False
