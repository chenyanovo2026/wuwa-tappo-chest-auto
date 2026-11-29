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

function Stop-AutoClaimer {
    # Stop the supervisor (wscript) first: it restarts the claimer whenever it
    # exits, so killing only powershell would leave a 10-second respawn race.
    $sup = Get-CimInstance Win32_Process -Filter "Name='wscript.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -and $_.CommandLine -like ('*' + $entryName + '*') }
    foreach ($p in $sup) {
        try {
            Stop-Process -Id $p.ProcessId -Force -ErrorAction Stop
            Write-Host ("stopped supervisor pid {0}" -f $p.ProcessId)
        } catch {
            Write-Host ("could not stop supervisor {0}: {1}" -f $p.ProcessId, $_.Exception.Message)
        }
    }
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
    return
}

# The Startup entry contains absolute paths so it keeps working no matter
# where it is launched from. It is written as UTF-16 on purpose: user folders
# are often Chinese, and an ASCII write would turn those characters into "??",
# leaving an autostart entry that silently starts nothing.
$vbs = @"
Option Explicit
Dim sh, cmd
Set sh = CreateObject("WScript.Shell")
sh.CurrentDirectory = "$PSScriptRoot"
cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""$scriptPath"""
Do
    sh.Run cmd, 0, True
    WScript.Sleep 10000
Loop
"@
Set-Content -Path $target -Value $vbs -Encoding Unicode
Write-Host ("installed autostart entry: {0}" -f $target)

Stop-AutoClaimer
Start-Process -FilePath 'wscript.exe' -ArgumentList ('"' + $target + '"') -WindowStyle Hidden
Write-Host 'auto-claimer started'

Write-Host ''
Write-Host 'Log:      ' (Join-Path $PSScriptRoot 'chest_auto.log')
Write-Host 'Stop now: powershell -NoProfile -ExecutionPolicy Bypass -File .\install.ps1 -Uninstall'
