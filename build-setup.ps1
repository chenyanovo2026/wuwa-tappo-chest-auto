# 把 dist 里的 zip 打成一个双击即用的安装程序：dist\WuwaTappoChestAuto-Setup.exe
# 依赖 Windows 自带的 .NET Framework 4.x 编译器（csc.exe），不需要装任何 SDK。
param(
    [string]$Payload = "",
    [string]$Out = "",
    [string]$Csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
if (-not $Payload) { $Payload = Join-Path $root 'dist\wuwa-tappo-chest-auto.zip' }
if (-not $Out) { $Out = Join-Path $root 'dist\WuwaTappoChestAuto-Setup.exe' }

if (-not (Test-Path $Csc)) { throw "csc.exe not found: $Csc" }
if (-not (Test-Path $Payload)) { throw "payload not found: $Payload (先运行 release.ps1 或手动打 zip)" }

$src = Join-Path $root 'installer\Setup.cs'
$dist = Split-Path -Parent $Out
New-Item -ItemType Directory -Force -Path $dist | Out-Null

$cscArgs = @(
    '/nologo',
    '/target:winexe',
    '/platform:anycpu',
    '/optimize+',
    '/r:System.dll',
    '/r:System.Drawing.dll',
    '/r:System.Windows.Forms.dll',
    '/r:System.IO.Compression.dll',
    '/r:System.IO.Compression.FileSystem.dll',
    "/resource:$Payload,payload.zip",
    "/out:$Out",
    $src
)

& $Csc @cscArgs
if ($LASTEXITCODE -ne 0) { throw "csc failed with exit code $LASTEXITCODE" }

$exe = Get-Item $Out
Write-Host ("built {0} ({1:N0} bytes)" -f $exe.FullName, $exe.Length)
