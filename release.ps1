#Requires -Version 5.1
<#
    release.ps1 - maintainer helper: build the download zip(s) and publish a GitHub release.

    Nothing in here needs to be edited per release: the version comes from version.txt,
    and the README only ever links the *versionless* asset through
    /releases/latest/download/<asset>, so old links never rot.

    Usage
      .\release.ps1                       # publish/refresh version.txt's version
      .\release.ps1 -Version 1.0.1        # bump: writes version.txt, then publishes
      .\release.ps1 -Tag v1.0.0 -NoTag    # reuse an existing tag: re-upload assets only
      .\release.ps1 -NotesFile notes.md   # custom release body
      .\release.ps1 -WhatIf               # build zips, print plan, upload nothing

    Requires: the GitHub CLI (`gh`), authenticated once with `gh auth login`.
    Uploading goes through api/uploads.github.com; no `git push` is performed, so a
    blocked github.com:443 does not matter.
#>
[CmdletBinding()]
param(
    [string]$Version,
    [string]$Tag,
    [string]$NotesFile,
    [switch]$NoTag,
    [switch]$WhatIf
)

$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$owner = 'chenyanovo2026'
$repo = 'wuwa-tappo-chest-auto'
$asset = 'wuwa-tappo-chest-auto.zip'          # versionless: the permanent link
$setupAsset = 'WuwaTappoChestAuto-Setup.exe'  # double-click installer, built from the zip above

# Files that ship to users. Maintainer-only files (release.ps1, .git and friends) stay out.
$files = @(
    'chest_auto.ps1', 'install.ps1', 'install.bat', 'uninstall.bat',
    'launch_hidden.vbs', 'README.md', 'README.en.md', 'LICENSE',
    '.gitignore', 'version.txt'
)

if (-not $Version) {
    $Version = (Get-Content -Raw (Join-Path $root 'version.txt')).Trim()
}
if ($Version.StartsWith('v')) { $Version = $Version.Substring(1) }
if (-not $Tag) { $Tag = "v$Version" }

if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    throw 'gh (GitHub CLI) not found on PATH.'
}

# A version bump should be recorded in the repo, not just in the release.
$versionFile = Join-Path $root 'version.txt'
if ((Get-Content -Raw $versionFile).Trim() -ne $Version) {
    if ($WhatIf) {
        Write-Host "[whatif] would set version.txt to $Version"
    } else {
        Set-Content -Path $versionFile -Value "$Version`n" -NoNewline -Encoding ASCII
        Write-Host "version.txt -> $Version"
    }
}

$dist = Join-Path $root 'dist'
New-Item -ItemType Directory -Force -Path $dist | Out-Null

function New-Zip([string]$Path) {
    if (Test-Path $Path) { Remove-Item $Path -Force }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [System.IO.Compression.ZipFile]::Open($Path, 'Create')
    try {
        foreach ($f in $files) {
            $src = Join-Path $root $f
            if (-not (Test-Path $src)) { throw "missing file: $f" }
            [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
                $zip, $src, "wuwa-tappo-chest-auto/$f", 'Optimal')
        }
    } finally {
        $zip.Dispose()
    }
    Write-Host ("built {0} ({1} B)" -f (Split-Path $Path -Leaf), (Get-Item $Path).Length)
}

$plainZip = Join-Path $dist $asset
$versionedZip = Join-Path $dist ("wuwa-tappo-chest-auto-{0}.zip" -f $Tag)
New-Zip $plainZip
New-Zip $versionedZip

# The zip is the payload; the Setup.exe is what most people should download.
# Built with the .NET Framework compiler that ships with Windows - no SDK needed.
$setupExe = Join-Path $dist $setupAsset
& (Join-Path $root 'build-setup.ps1') -Payload $plainZip -Out $setupExe
if (-not (Test-Path $setupExe)) { throw "setup exe was not built: $setupExe" }

$repoArg = "$owner/$repo"
$existing = $null
try {
    $existing = (& gh release view $Tag -R $repoArg --json id,tagName 2>$null | ConvertFrom-Json)
} catch {
    $existing = $null
}

if (-not $existing) {
    if ($NoTag) { throw "tag $Tag does not exist; drop -NoTag to create it." }
    if ($WhatIf) {
        Write-Host "[whatif] would create release $Tag and upload both assets"
        return
    }
    # Tag is created by gh itself; the tag is only a marker, the assets are what users get.
    # Notes are read as UTF-8 explicitly and handed to gh through a UTF-8 file:
    # Windows PowerShell 5.1 defaults Get-Content to the ANSI codepage, which
    # turns Chinese notes into garbage (it looks fine in the source file, broken
    # on the release page), and a long multi-line --notes argument is fragile.
    $notesPath = Join-Path ([System.IO.Path]::GetTempPath()) ("wuwa-notes-" + $Tag + ".md")
    if ($NotesFile) {
        $notes = Get-Content -Raw -Encoding UTF8 $NotesFile
    } else {
        $notes = "Release $Tag"
    }
    [System.IO.File]::WriteAllText($notesPath, $notes, (New-Object System.Text.UTF8Encoding($false)))
    & gh release create $Tag -R $repoArg --title "$Tag" --notes-file $notesPath
    if ($LASTEXITCODE -ne 0) { throw "gh release create failed" }
} elseif ($WhatIf) {
    Write-Host "[whatif] would upload to existing release $Tag"
    return
}

# Both zip names are uploaded: the versionless one backs the permanent README link,
# the versioned one keeps old direct links working after the next release.
# The Setup.exe rides along so the "double-click and go" link never rots either.
& gh release upload $Tag $plainZip $versionedZip $setupExe -R $repoArg --clobber
if ($LASTEXITCODE -ne 0) { throw "gh release upload failed" }

Write-Host ''
Write-Host "release $Tag is live:"
Write-Host "  https://github.com/$repoArg/releases/tag/$Tag"
Write-Host "  installer: https://github.com/$repoArg/releases/latest/download/$setupAsset"
Write-Host "  portable:  https://github.com/$repoArg/releases/latest/download/$asset"
Write-Host ''
Write-Host 'Remember to push version.txt if it changed:'
Write-Host "  git -C `"$root`" add version.txt && git commit -m `"chore: release $Tag`" && git push"
