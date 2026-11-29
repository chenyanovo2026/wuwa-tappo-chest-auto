#Requires -Version 5.1
<#
.SYNOPSIS
    Wuwa Tappo chest auto-claimer (UIA based, no admin, no mouse).

.DESCRIPTION
    The Wuwa Tappo desktop pet (a Tauri 2 + WebView2 app) shows a chest on the
    right side of the pet every 30 minutes. When the 30-minute cooldown is over
    the pet exposes a claimable button in its DOM. This script reads that DOM
    through Windows UI Automation and presses the button with InvokePattern.

    Why UIA instead of sending mouse clicks:
      * The pet runs elevated (scheduled task, RunLevel=Highest). A normal
        (medium integrity) process cannot move the cursor or inject mouse
        input while an elevated window owns the foreground: SetCursorPos()
        fails with ERROR_ACCESS_DENIED (203) and SendInput is silently
        dropped (UIPI).
      * UI Automation, on the other hand, is allowed to read and invoke
        elements of a higher-integrity window. No elevation, no mouse
        movement, no focus stealing.

.PARAMETER IntervalSec
    Seconds between scans. Default 8.

.PARAMETER LogPath
    Log file. Default <script folder>\chest_auto.log

.PARAMETER ProcessName
    Pet process name without .exe. Default WuwaTappo.

.PARAMETER WindowClass
    Top level window class of the pet. Default 'Tauri Window'.

.PARAMETER WindowTitle
    Top level window title of the pet. Default 'Wuwa Tappo'.

.PARAMETER LogMaxKB
    Rotate the log when it grows past this size. Default 512.

.PARAMETER Once
    Single scan, then exit (useful for testing).

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File .\chest_auto.ps1

.EXAMPLE
    powershell -NoProfile -ExecutionPolicy Bypass -File .\chest_auto.ps1 -Once
#>
param(
    [int]$IntervalSec = 8,
    [string]$LogPath,
    [string]$ProcessName = 'WuwaTappo',
    [string]$WindowClass = 'Tauri Window',
    [string]$WindowTitle = 'Wuwa Tappo',
    [int]$LogMaxKB = 512,
    [switch]$Once
)

$ErrorActionPreference = 'Continue'

Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

Add-Type @"
using System;
using System.Runtime.InteropServices;
public class ChestAutoNative {
  [DllImport("user32.dll", SetLastError=true)] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, int dx, int dy, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
  public struct POINT { public int X, Y; }
}
"@

if (-not $LogPath) { $LogPath = Join-Path $PSScriptRoot 'chest_auto.log' }
$logDir = Split-Path -Parent $LogPath
if ($logDir -and -not (Test-Path $logDir)) { New-Item -ItemType Directory -Force -Path $logDir | Out-Null }

# A chest is claimable when a Button whose class mentions reward/chest shows up
# inside the pet DOM. Matching a substring (instead of the exact "reward-btn")
# keeps working if a future app update renames the class.
$BtnClassRe = '(?i)(reward|chest|treasure)'
$CountdownRe = '^\d{1,2}:\d{2}$'

$AE = [System.Windows.Automation.AutomationElement]
$Walker = [System.Windows.Automation.TreeWalker]::RawViewWalker
$script:lastIdle = (Get-Date).AddSeconds(-600)
$script:lastMissing = (Get-Date).AddSeconds(-600)
$script:warnAt = @{}
$script:stuck = @{}
$script:hiddenWarned = $false

function Write-Log([string]$msg) {
    try {
        if (Test-Path $LogPath) {
            if ((Get-Item $LogPath).Length -gt ($LogMaxKB * 1024)) {
                $tail = Get-Content $LogPath -Tail 150
                Set-Content -Path $LogPath -Value $tail -Encoding UTF8
            }
        }
        Add-Content -Path $LogPath -Value ("[{0}] {1}" -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $msg) -Encoding UTF8
    } catch { }
}

function Get-PetPid {
    $p = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue
    if ($null -eq $p) { return 0 }
    return [int](($p | Select-Object -First 1).Id)
}

# Only the direct children of the desktop root are visited here: walking deeper
# with RawViewWalker is slow and the pet window is always a top level window.
function Get-PetRoots([int]$procId) {
    $roots = New-Object System.Collections.ArrayList
    if ($procId -le 0) { return $roots }
    try {
        $children = $AE::RootElement.FindAll(
            [System.Windows.Automation.TreeScope]::Children,
            [System.Windows.Automation.Condition]::TrueCondition)
    } catch { return $roots }

    foreach ($w in $children) {
        try {
            $c = $w.Current
            if ($c.ProcessId -ne $procId) { continue }
            if ($c.ClassName -ne $WindowClass) { continue }
            if ($WindowTitle -and $c.Name -ne $WindowTitle) { continue }
            [void]$roots.Add($w)
        } catch { }
    }
    return $roots
}

# ControlView (FindAll) hides these elements, so the raw tree is walked by hand.
function Get-ChestNodes($root) {
    $buttons = New-Object System.Collections.ArrayList
    $countdowns = New-Object System.Collections.ArrayList
    $ui = 0
    $stack = New-Object System.Collections.Stack
    $stack.Push($root)
    $n = 0
    while ($stack.Count -gt 0 -and $n -lt 3000) {
        $node = $stack.Pop()
        $n++
        try {
            $c = $node.Current
            $cls = [string]$c.ClassName
            # Marks that the pet UI itself is rendered. When the pet is hidden the
            # webview keeps the window but drops the whole subtree, so this stays 0.
            if ($cls -match 'pet-dock|pet-info|cat-mainbox|pet-toolbar') { $ui++ }
            if ($cls -match $BtnClassRe) {
                if ([string]$c.ControlType.ProgrammaticName -like '*Button*') { [void]$buttons.Add($node) }
                elseif ($c.Name -match $CountdownRe) { [void]$countdowns.Add($node) }
            }
        } catch { }
        $kids = New-Object System.Collections.ArrayList
        try {
            $kid = $Walker.GetFirstChild($node)
            while ($null -ne $kid) { [void]$kids.Add($kid); $kid = $Walker.GetNextSibling($kid) }
        } catch { }
        for ($i = $kids.Count - 1; $i -ge 0; $i--) { $stack.Push($kids[$i]) }
    }
    return @{ buttons = $buttons; countdowns = $countdowns; ui = $ui }
}

function Invoke-Reward($node) {
    try {
        $node.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
        return 'invoke'
    } catch {
        return ('invoke_failed:' + $_.Exception.Message)
    }
}

# Last resort only. Restores the cursor afterwards so the user is not disturbed.
function Click-At([int]$cx, [int]$cy) {
    try {
        $pt = New-Object ChestAutoNative+POINT
        [void][ChestAutoNative]::GetCursorPos([ref]$pt)
        [void][ChestAutoNative]::SetCursorPos($cx, $cy)
        Start-Sleep -Milliseconds 120
        [ChestAutoNative]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero)
        Start-Sleep -Milliseconds 70
        [ChestAutoNative]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)
        Start-Sleep -Milliseconds 300
        [void][ChestAutoNative]::SetCursorPos($pt.X, $pt.Y)
        return 'click'
    } catch {
        return ('click_failed:' + $_.Exception.Message)
    }
}

Write-Log ("START interval={0}s once={1} pid={2} match={3}" -f $IntervalSec, $Once.IsPresent, $PID, $BtnClassRe)
$attempts = @{}

while ($true) {
  # Everything below runs inside try/catch: a single unexpected UIA/COM error
  # must not kill the whole process, otherwise the chest is silently missed
  # (nothing restarts it until the next logon).
  try {
    $petPid = Get-PetPid
    if ($petPid -le 0) {
        if (((Get-Date) - $script:lastMissing).TotalSeconds -ge 300) {
            Write-Log 'PET_NOT_RUNNING'
            $script:lastMissing = Get-Date
        }
        if ($Once) { break }
        Start-Sleep -Seconds $IntervalSec
        continue
    }

    $roots = Get-PetRoots $petPid
    if ($roots.Count -eq 0) {
        if (((Get-Date) - $script:lastMissing).TotalSeconds -ge 300) {
            Write-Log ("PET_WINDOW_NOT_FOUND pid={0}" -f $petPid)
            $script:lastMissing = Get-Date
        }
        if ($Once) { break }
        Start-Sleep -Seconds $IntervalSec
        continue
    }

    $claimed = 0
    $pending = 0
    $anyUi = $false

    foreach ($root in $roots) {
        $res = Get-ChestNodes $root
        if ($res.ui -gt 0) { $anyUi = $true }

        foreach ($b in $res.buttons) {
            try {
                $c = $b.Current
                $r = $c.BoundingRectangle
                $cx = [int]($r.X + $r.Width / 2)
                $cy = [int]($r.Y + $r.Height / 2)
                $key = ('{0},{1}' -f $cx, $cy)
                if (-not $attempts.ContainsKey($key)) { $attempts[$key] = 0 }
                $attempts[$key] = $attempts[$key] + 1

                $r1 = Invoke-Reward $b
                if ($r1 -eq 'invoke') {
                    Write-Log ("CLAIM via=uia cls={0} center={1} attempt={2}" -f $c.ClassName, $key, $attempts[$key])
                    $claimed++
                    Start-Sleep -Milliseconds 1500
                } else {
                    Write-Log ("UIA_FAIL cls={0} center={1} {2} -> fallback click" -f $c.ClassName, $key, $r1)
                    $r2 = Click-At $cx $cy
                    Write-Log ("CLAIM via={0} center={1}" -f $r2, $key)
                    $claimed++
                    Start-Sleep -Milliseconds 1200
                }
            } catch {
                Write-Log ('SCAN_ERR ' + $_.Exception.Message)
            }
        }

        # A countdown stuck at 00:0x with no button means the claim button was
        # renamed (app update) or needs a real click. Warn, then try once.
        foreach ($cd in $res.countdowns) {
            try {
                $c = $cd.Current
                $name = [string]$c.Name
                $secs = 999
                if ($name -match '^(\d{1,2}):(\d{2})$') { $secs = ([int]$Matches[1]) * 60 + [int]$Matches[2] }
                if ($secs -gt 1) { continue }

                $r = $c.BoundingRectangle
                $key = ('cd-{0},{1}' -f [int]$r.X, [int]$r.Y)

                # A countdown sitting at 00:00 without a claim button is the only
                # suspicious case: the button normally shows up the same moment the
                # countdown expires. Require it to stay that way for a few scans
                # before touching the mouse, so the normal last seconds of a
                # countdown never trigger a click.
                if (-not $script:stuck.ContainsKey($key)) { $script:stuck[$key] = 0 }
                $script:stuck[$key] = $script:stuck[$key] + 1
                if ($script:stuck[$key] -lt 3) { continue }

                $last = (Get-Date).AddSeconds(-120)
                if ($script:warnAt.ContainsKey($key)) { $last = $script:warnAt[$key] }
                if (((Get-Date) - $last).TotalSeconds -ge 120) {
                    Write-Log ("WARN countdown={0} at {1},{2} but no claim button - trying mouse click" -f $name, [int]$r.X, [int]$r.Y)
                    $cx = [int]($r.X + $r.Width / 2)
                    $cy = [int]($r.Y + $r.Height / 2)
                    $rc = Click-At $cx $cy
                    Write-Log ("FALLBACK_CLICK {0} at {1},{2}" -f $rc, $cx, $cy)
                    $script:warnAt[$key] = Get-Date
                    $pending++
                }
            } catch { }
        }
    }

    if ($claimed -gt 0) { $script:stuck.Clear() }

    # The pet can be hidden (tray / hotkey / "hide pet" setting). While hidden the
    # webview exposes no UI nodes at all, so claiming is impossible - say so once
    # instead of looking dead in the log.
    if ($anyUi -eq $false) {
        if (-not $script:hiddenWarned) {
            Write-Log 'HIDDEN pet is not shown - auto-claim paused until it is visible again'
            $script:hiddenWarned = $true
        }
        $script:lastIdle = Get-Date
    } elseif ($script:hiddenWarned) {
        Write-Log 'VISIBLE pet is shown again - auto-claim resumed'
        $script:hiddenWarned = $false
    }

    if ($claimed -eq 0 -and $pending -eq 0) {
        if (((Get-Date) - $script:lastIdle).TotalSeconds -ge 300) {
            Write-Log 'IDLE no chest button'
            $script:lastIdle = Get-Date
        }
    }

    if (Test-Path (Join-Path $logDir 'stop.flag')) {
        Write-Log 'STOP_FLAG'
        break
    }
    if ($Once) { break }
    Start-Sleep -Seconds $IntervalSec
  } catch {
    Write-Log ('ERROR ' + $_.Exception.GetType().Name + ': ' + $_.Exception.Message)
    Start-Sleep -Seconds 10
  }
}

Write-Log 'EXIT'
