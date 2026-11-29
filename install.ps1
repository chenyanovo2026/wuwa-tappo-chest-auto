#Requires -Version 5.1
<#
.SYNOPSIS
    Installs (or removes) the Wuwa Tappo chest auto-claimer autostart entry.

.DESCRIPTION
    Installs a small VBScript into the current user's Startup folder so the
    auto-claimer starts silently at logon. No administrator rights required.

    -Uninstall removes the Startup entry and stops a running auto-claimer.

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -Uninstall
#>
param(
    [switch]$Uninstall
)

$ErrorActionPreference = 'Stop'

$startup = [Environment]::GetFolderPath('Startup')
$entryName = 'WuwaTappoChestAuto.vbs'
$target = Join-Path $startup $entryName
$scriptPath = Join-Path $PSScriptRoot 'chest_auto.ps1'
$toggleVbs = Join-Path $PSScriptRoot 'opacity_toggle.vbs'

# Desktop shortcut for the 0 % / 100 % opacity toggle. The name is built from
# character codes so this file stays pure ASCII (saved as UTF-8 without BOM).
$desktop = [Environment]::GetFolderPath('Desktop')
$shortcutName = -join ([char]0x684C, [char]0x5BA0, [char]0x9690, [char]0x8EAB, [char]0x5F00, [char]0x5173)
$shortcutPath = Join-Path $desktop ($shortcutName + '.lnk')
$petIcon = 'D:\WuwaTappo\WuwaTappo.exe'

function Stop-AutoClaimer {
    $procs = Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -and $_.CommandLine -like '*chest_auto.ps1*' }
    foreach ($p in $procs) {
        try {
            Stop-Process -Id $p.ProcessId -Force -ErrorAction Stop
            Write-Host ("stopped auto-claimer pid {0}" -f $p.ProcessId)
        } catch {
            Write-Host ("could not stop pid {0}: {1}" -f $p.ProcessId, $_.Exception.Message)
        }
    }
}

if (-not (Test-Path $scriptPath)) {
    throw "chest_auto.ps1 not found next to this script: $scriptPath"
}

if ($Uninstall) {
    if (Test-Path $target) {
        Remove-Item $target -Force
        Write-Host ("removed autostart entry: {0}" -f $target)
    } else {
        Write-Host 'autostart entry was not installed'
    }
    Stop-AutoClaimer
    if (Test-Path $shortcutPath) {
        Remove-Item $shortcutPath -Force
        Write-Host ("removed desktop shortcut: {0}" -f $shortcutPath)
    }
    return
}

# The Startup entry contains absolute paths so it keeps working no matter
# where it is launched from. It is written as UTF-16 on purpose: user folders
# are often Chinese, and an ASCII write would turn those characters into "??",
# leaving an autostart entry that silently starts nothing.
$vbs = @"
Option Explicit
Dim sh
Set sh = CreateObject("WScript.Shell")
sh.CurrentDirectory = "$PSScriptRoot"
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""$scriptPath""", 0, False
"@
Set-Content -Path $target -Value $vbs -Encoding Unicode
Write-Host ("installed autostart entry: {0}" -f $target)

Stop-AutoClaimer
Start-Process -FilePath 'wscript.exe' -ArgumentList ('"' + $target + '"') -WindowStyle Hidden
Write-Host 'auto-claimer started'

# Optional: a desktop shortcut that flips the pet between 0 % (invisible) and
# 100 %, because the pet's own tray menu only offers 25 / 50 / 75 / 100 %.
if (Test-Path $toggleVbs) {
    try {
        $sh = New-Object -ComObject WScript.Shell
        $sc = $sh.CreateShortcut($shortcutPath)
        $sc.TargetPath = Join-Path $env:WINDIR 'System32\wscript.exe'
        $sc.Arguments = '"' + $toggleVbs + '"'
        $sc.WorkingDirectory = $PSScriptRoot
        if (Test-Path $petIcon) { $sc.IconLocation = $petIcon + ',0' }
        $sc.Description = 'Toggle the pet opacity between 0% and 100%'
        $sc.WindowStyle = 7
        $sc.Save()
        Write-Host ("created desktop shortcut: {0}" -f $shortcutPath)
    } catch {
        Write-Host ("could not create desktop shortcut: {0}" -f $_.Exception.Message)
    }
}

Write-Host ''
Write-Host 'Log:      ' (Join-Path $PSScriptRoot 'chest_auto.log')
Write-Host 'Stop now: powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -Uninstall'
