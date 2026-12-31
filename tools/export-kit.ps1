<#
  Copies the program manager and everything it has downloaded to a USB stick (or any drive), so it can be
  set up on another PC with "Setup on this PC.cmd" — no re-downloading the ~50 GB.

    pwsh ./tools/export-kit.ps1 -To D:\FreeToolkit-Kit                       # the manager + downloads cache
    pwsh ./tools/export-kit.ps1 -To D:\FreeToolkit-Kit -IsoTo D:\            # ... and the disc ISO itself

  Kit layout:  <To>\free-programs-disc\   this folder (with its git history)
               <To>\FreeToolkit-build\    cache, drivers-sdio, state, tools (not the disc folders: they are
                                          hardlinks to the cache and get rebuilt)
               <To>\Setup on this PC.cmd, <To>\Free Toolkit Manager.cmd, <To>\اقرأني.txt
  Resumable: running it again copies only what is missing or changed. vt.key (the VirusTotal key) stays here.
#>
param(
    [Parameter(Mandatory)][string]$To,
    [string]$IsoTo,
    [string]$IsoPath = (Join-Path ([Environment]::GetFolderPath('MyVideos')) "FreeToolkit_$(Get-Date -Format 'yyyy-MM').iso"),
    [string]$BuildRoot = $(if ($env:FREETOOLKIT_BUILD) { $env:FREETOOLKIT_BUILD } else { 'C:\FreeToolkit-build' })
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
function Copy-Folder([string]$From, [string]$Dest, [string[]]$Extra = @()) {
    Write-Host "== $From -> $Dest" -ForegroundColor Cyan
    & robocopy $From $Dest /E /R:1 /W:1 /NDL /NFL /NP /NJH @Extra
    if ($LASTEXITCODE -ge 8) { throw "Copying $From failed (robocopy $LASTEXITCODE)" }
}

$parts = @('cache', 'drivers-sdio', 'state', 'tools') | Where-Object { Test-Path (Join-Path $BuildRoot $_) }
$needBytes = (Get-ChildItem $repo -Recurse -File -Force | Measure-Object Length -Sum).Sum
foreach ($p in $parts) { $needBytes += (Get-ChildItem (Join-Path $BuildRoot $p) -Recurse -File -Force | Measure-Object Length -Sum).Sum }
if ($IsoTo) { if (-not (Test-Path $IsoPath)) { throw "ISO not found: $IsoPath" }; $needBytes += (Get-Item $IsoPath).Length }
$drive = Get-PSDrive ([IO.Path]::GetPathRoot((New-Item -ItemType Directory -Force $To).FullName).Substring(0, 1))
$present = (Get-ChildItem $To -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
if ($IsoTo) { $isoDest = Join-Path $IsoTo (Split-Path $IsoPath -Leaf); if (Test-Path $isoDest) { $present += (Get-Item $isoDest).Length } }
$missingGB = [math]::Round(($needBytes - $present) / 1GB, 1)
Write-Host ("Kit: {0} GB in all, {1} GB still to copy, {2} GB free on {3}:" -f [math]::Round($needBytes / 1GB, 1), $missingGB, [math]::Round($drive.Free / 1GB, 1), $drive.Name)
if ($needBytes - $present -gt $drive.Free) { throw "Not enough space on $($drive.Name): (need $missingGB GB more)" }

Copy-Folder $repo (Join-Path $To 'free-programs-disc') @('/XF', 'catalog.json.bak')
foreach ($p in $parts) { Copy-Folder (Join-Path $BuildRoot $p) (Join-Path $To "FreeToolkit-build\$p") }
if ($IsoTo) {
    Write-Host "== $IsoPath -> $IsoTo" -ForegroundColor Cyan
    & robocopy (Split-Path $IsoPath) $IsoTo (Split-Path $IsoPath -Leaf) /R:1 /W:1 /NJH /NDL
    if ($LASTEXITCODE -ge 8) { throw "Copying the ISO failed (robocopy $LASTEXITCODE)" }
}

$crlf = "`r`n"
foreach ($n in 'Setup on this PC.cmd', 'Free Toolkit Manager.cmd') {
    [IO.File]::WriteAllText((Join-Path $To $n), "@echo off$crlf" + "call `"%~dp0free-programs-disc\$n`"$crlf", [Text.Encoding]::ASCII)
}
$readme = @"
أداة إدارة برامج «حقيبة البرامج الحرّة»
=======================================

على حاسوب جديد:
  1. شغّل «Setup on this PC.cmd».
     ينسخ الأداة والبرامج المنزَّلة سابقًا إلى الجهاز (C:\FreeToolkit-build)،
     وينشئ اختصار «إدارة برامج الحقيبة» على سطح المكتب.
  2. افتح الاختصار. إذا لم يكن PowerShell 7 مثبَّتًا، ستعرض الأداة تثبيته.

يمكنك أيضًا فتح الأداة من ذاكرة USB مباشرة عبر «Free Toolkit Manager.cmd»،
لإضافة البرامج وفحصها، لكن بناء الأسطوانة يتطلب وجود الأداة على الجهاز (قرص NTFS).

ملف الأسطوانة (ISO):
  لا يلزم وضعه في مكان معيّن. انقر عليه نقرًا مزدوجًا من ذاكرة USB أو من أي مجلد،
  فيُفتح كأنه أسطوانة، ثم شغّل منه Start.exe.

تاريخ الإنشاء: $(Get-Date -Format 'yyyy-MM-dd')
"@
[IO.File]::WriteAllText((Join-Path $To 'اقرأني.txt'), $readme.Replace("`n", $crlf).Replace("`r`r", "`r"), [Text.UTF8Encoding]::new($true))
Write-Host "Done: $To" -ForegroundColor Green
