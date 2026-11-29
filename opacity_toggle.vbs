' Toggle the Wuwa Tappo pet between 0% (invisible) and 100% (fully visible).
' Runs hidden: no console window flash.
Dim shell, fso, base, ps1, cmd
Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
base = fso.GetParentFolderName(WScript.ScriptFullName)
ps1 = base & "\set-opacity.ps1"
cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & ps1 & """ -Toggle"
shell.Run cmd, 0, False
