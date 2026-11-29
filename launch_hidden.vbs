' Starts chest_auto.ps1 with no visible window and keeps it alive.
' Place next to chest_auto.ps1, or copy it into the Startup folder for autostart.
'
' The Do/Loop is a supervisor: sh.Run with the third argument True waits until
' the claimer exits, then we wait a moment and start it again. A crash, a
' killed process or a lost UI Automation session therefore heals itself within
' ~10 seconds instead of waiting for the next logon.
Option Explicit
Dim fso, sh, dir, script, cmd
Set fso = CreateObject("Scripting.FileSystemObject")
Set sh = CreateObject("WScript.Shell")
dir = fso.GetParentFolderName(WScript.ScriptFullName)
script = fso.BuildPath(dir, "chest_auto.ps1")
If Not fso.FileExists(script) Then
    WScript.Quit 1
End If
sh.CurrentDirectory = dir
cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & script & """"
Do
    sh.Run cmd, 0, True
    WScript.Sleep 10000
Loop
