<#
  set-opacity.ps1 - set the Wuwa Tappo pet opacity (0-100 %) through UI Automation.

  Why this script exists:
    the pet's tray menu only offers 25 / 50 / 75 / 100 %, so a fully invisible
    pet (0 %) can only be reached from the in-app settings panel. This script
    drives that panel's slider over UI Automation: no mouse movement, no focus
    stealing, no admin rights needed.

  Usage:
    powershell -NoProfile -ExecutionPolicy Bypass -File set-opacity.ps1 -Percent 0
    powershell -NoProfile -ExecutionPolicy Bypass -File set-opacity.ps1 -Percent 100
    powershell -NoProfile -ExecutionPolicy Bypass -File set-opacity.ps1 -Toggle

  Exit codes: 0 ok, 2 pet not running, 3 panel not found, 4 slider not found.
#>
param(
  [ValidateRange(0, 100)][int]$Percent = -1,
  [switch]$Toggle
)

Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

Add-Type @"
using System;
using System.Text;
using System.Runtime.InteropServices;
public class OpacityNative {
  [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc cb, IntPtr l);
  public delegate bool EnumWindowsProc(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
}
"@

$walker = [System.Windows.Automation.TreeWalker]::RawViewWalker

function Get-TauriWindows([uint32]$procId) {
  $script:tauriWins = New-Object System.Collections.ArrayList
  $cb = [OpacityNative+EnumWindowsProc]{
    param($h, $l)
    $p = [uint32]0
    [void][OpacityNative]::GetWindowThreadProcessId($h, [ref]$p)
    if ($p -eq $procId) {
      $c = New-Object System.Text.StringBuilder 128
      [void][OpacityNative]::GetClassName($h, $c, 128)
      if ($c.ToString() -eq 'Tauri Window') {
        $t = New-Object System.Text.StringBuilder 256
        [void][OpacityNative]::GetWindowText($h, $t, 256)
        [void]$script:tauriWins.Add([pscustomobject]@{
            Handle  = $h
            Title   = $t.ToString()
            Visible = [OpacityNative]::IsWindowVisible($h)
          })
      }
    }
    return $true
  }
  [void][OpacityNative]::EnumWindows($cb, [IntPtr]::Zero)
  return $script:tauriWins
}

function Find-ByClass($root, [string]$classRegex) {
  $stack = New-Object System.Collections.Stack
  $stack.Push($root)
  $hits = New-Object System.Collections.ArrayList
  $steps = 0
  while ($stack.Count -gt 0 -and $steps -lt 6000) {
    $node = $stack.Pop()
    $steps++
    try { if ([string]$node.Current.ClassName -match $classRegex) { [void]$hits.Add($node) } } catch { }
    try {
      $kid = $walker.GetFirstChild($node)
      while ($null -ne $kid) { $stack.Push($kid); $kid = $walker.GetNextSibling($kid) }
    } catch { }
  }
  return , $hits
}

function Get-OpacitySlider($panelElement) {
  $sliders = Find-ByClass $panelElement 'setting-range'
  foreach ($s in $sliders) {
    try {
      $rv = $s.GetCurrentPattern([System.Windows.Automation.RangeValuePattern]::Pattern)
      if ($rv.Current.Minimum -eq 0 -and $rv.Current.Maximum -eq 100) { return $s }
    } catch { }
  }
  return $null
}

$proc = Get-Process -Name WuwaTappo -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $proc) { Write-Output 'WuwaTappo is not running.'; exit 2 }
$procId = [uint32]$proc.Id

# 1. Is the settings panel already open?
$slider = $null
$panelWin = $null
foreach ($w in (Get-TauriWindows $procId)) {
  if (-not $w.Visible) { continue }
  $el = [System.Windows.Automation.AutomationElement]::FromHandle($w.Handle)
  $s = Get-OpacitySlider $el
  if ($null -ne $s) { $slider = $s; $panelWin = $w; break }
}

# 2. If not, open it by invoking the pet's settings button.
if ($null -eq $slider) {
  $petWin = $null
  foreach ($w in (Get-TauriWindows $procId)) {
    if (-not $w.Visible) { continue }
    $el = [System.Windows.Automation.AutomationElement]::FromHandle($w.Handle)
    $btn = Find-ByClass $el 'settings-btn'
    if ($btn.Count -gt 0) { $btn[0].GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); $petWin = $w; break }
  }
  if ($null -eq $petWin) { Write-Output 'settings button not found (is the pet hidden?)'; exit 3 }
  Start-Sleep -Milliseconds 2500
  foreach ($w in (Get-TauriWindows $procId)) {
    if (-not $w.Visible) { continue }
    $el = [System.Windows.Automation.AutomationElement]::FromHandle($w.Handle)
    $s = Get-OpacitySlider $el
    if ($null -ne $s) { $slider = $s; $panelWin = $w; break }
  }
}

if ($null -eq $slider) { Write-Output 'opacity slider not found'; exit 3 }

$rv = $slider.GetCurrentPattern([System.Windows.Automation.RangeValuePattern]::Pattern)
$before = [int][math]::Round($rv.Current.Value)

if ($Toggle) {
  if ($before -gt 0) { $target = 0 } else { $target = 100 }
} elseif ($Percent -ge 0) {
  $target = $Percent
} else {
  Write-Output ("current opacity = " + $before)
  $target = $before
}

if ($target -ne $before) {
  $rv.SetValue([double]$target)
  Start-Sleep -Milliseconds 600
  $rv2 = $slider.GetCurrentPattern([System.Windows.Automation.RangeValuePattern]::Pattern)
  $after = [int][math]::Round($rv2.Current.Value)
} else {
  $after = $before
}

Write-Output ("opacity " + $before + " -> " + $after)

# 3. Close the panel again (only if we opened it or it is open).
$panelEl = [System.Windows.Automation.AutomationElement]::FromHandle($panelWin.Handle)
$close = Find-ByClass $panelEl 'panel-close'
if ($close.Count -gt 0) {
  try { $close[0].GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() } catch { }
}
exit 0
