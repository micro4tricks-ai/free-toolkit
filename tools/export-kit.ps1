<#
  Copies the program manager and everything it has downloaded to a USB stick (or any drive), so it can be
  set up on another PC with "Setup on this PC.cmd" — no re-downloading the ~50 GB.

    pwsh ./tools/export-kit.ps1 -To D:\FreeToolkit-Kit                       # the manager + downloads cache
    pwsh ./tools/export-kit.ps1 -To D:\FreeToolkit-Kit -IsoTo D:\            # ... and the disc ISO itself

  Kit layout:  <To>\free-programs-disc\   this folder (with its git history)
               <To>\FreeToolkit-build\    cache, drivers-sdio, state, tools (not the disc folders: they are
                                          hardlinks to the cache and get rebuilt)
               <To>\Setup on this PC.cmd, <To>\Free Toolkit Manager.cmd, <To>\اقرأني.txt
  Running it again copies only what is missing or changed. What is only on the kit is kept, with two exceptions:
    - files of an older version of a program go when the program is here too (they are downloads);
    - the kit's free-programs-disc folder, when it differs from this one, is renamed and a new copy is put beside it.
      Nothing in it is read as settings or deleted: look at it, then delete it yourself.
  vt.key (the VirusTotal key) stays here.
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
# Path inside the folder -> size, for every file in it.
function Get-FileSizes([string]$Folder) {
    $h = @{}
    if (Test-Path -LiteralPath $Folder) {
        $root = (Get-Item -LiteralPath $Folder -Force).FullName.TrimEnd('\')
        foreach ($f in Get-ChildItem -LiteralPath $root -Recurse -File -Force) { $h[$f.FullName.Substring($root.Length + 1)] = $f.Length }
    }
    $h
}
# The folder of one program (or tool) inside the cache that a file belongs to: "A", "_portable\B", "_tools\7zr".
function Get-CacheUnit([string]$Path) {
    $s = $Path -split '\\'
    if ($s.Count -gt 2 -and $s[0] -in '_portable', '_tools') { "$($s[0])\$($s[1])" } elseif ($s.Count -gt 1 -and $s[0] -notlike '_*') { $s[0] }
}
# True when both folders hold the same files with the same content (git's own files too: another branch is a difference).
function Test-SameFolder([string]$A, [string]$B) {
    $x = Get-FileSizes $A; $y = Get-FileSizes $B
    $x.Remove('catalog\catalog.json.bak'); $y.Remove('catalog\catalog.json.bak')
    if ($x.Count -ne $y.Count) { return $false }
    foreach ($k in $x.Keys) { if ($y[$k] -ne $x[$k]) { return $false } }
    foreach ($k in $x.Keys) { if ((Get-FileHash -LiteralPath (Join-Path $A $k)).Hash -ne (Get-FileHash -LiteralPath (Join-Path $B $k)).Hash) { return $false } }
    $true
}

$parts = @('cache', 'drivers-sdio', 'state', 'tools') | Where-Object { Test-Path (Join-Path $BuildRoot $_) }
if ($IsoTo -and -not (Test-Path $IsoPath)) { throw "ISO not found: $IsoPath" }
$kitRepo = Join-Path $To 'free-programs-disc'
$moveRepo = (Test-Path -LiteralPath $kitRepo) -and -not (Test-SameFolder $repo $kitRepo)
$drive = Get-PSDrive ([IO.Path]::GetPathRoot((New-Item -ItemType Directory -Force $To).FullName).Substring(0, 1))
$all = 0; $copy = 0; $old = @(); $oldBytes = 0; $kept = @{}
$from = Get-FileSizes $repo
foreach ($k in $from.Keys) { $all += $from[$k]; if ($moveRepo -or -not (Test-Path -LiteralPath $kitRepo)) { $copy += $from[$k] } }
foreach ($p in $parts) {
    $dest = Join-Path $To "FreeToolkit-build\$p"; $from = Get-FileSizes (Join-Path $BuildRoot $p); $there = Get-FileSizes $dest
    foreach ($k in $from.Keys) { $all += $from[$k]; if ($there[$k] -ne $from[$k]) { $copy += $from[$k] - [long]$there[$k] } }
    # A program counts as being here when its download is complete (build.ps1 writes entry.json, portable.json or <tool>.json last).
    $units = @{}; if ($p -eq 'cache') { foreach ($k in $from.Keys) { if ($k -like '*.json') { $u = Get-CacheUnit $k; if ($u) { $units[$u] = $true } } } }
    foreach ($k in $there.Keys) {
        if ($from.ContainsKey($k)) { continue }
        $u = if ($p -eq 'cache') { Get-CacheUnit $k }
        if ($u -and $units[$u]) { $old += Join-Path $dest $k; $oldBytes += $there[$k] } else { $kept[$(if ($u) { "$p\$u" } else { $p })] += $there[$k] }
    }
}
if ($IsoTo) { $size = (Get-Item $IsoPath).Length; $isoDest = Join-Path $IsoTo (Split-Path $IsoPath -Leaf); $all += $size; $copy += $size - $(if (Test-Path $isoDest) { (Get-Item $isoDest).Length } else { 0 }) }
$gb = { param($n) [math]::Round($n / 1GB, 1) }
Write-Host ("Kit: {0} GB in all, {1} GB to copy, {2} GB of older files to remove, {3} GB free on {4}:" -f (& $gb $all), (& $gb $copy), (& $gb $oldBytes), (& $gb $drive.Free), $drive.Name)
if ($copy -gt $drive.Free + $oldBytes) { throw "Not enough space on $($drive.Name): ($(& $gb ($copy - $drive.Free - $oldBytes)) GB more needed)" }

if ($kept.Count) { Write-Host "Only on the kit, kept: $((@($kept.Keys | Sort-Object) | ForEach-Object { "$_ ($(& $gb $kept[$_]) GB)" }) -join ', ')" -ForegroundColor Yellow }

# Older files go first, so that their space can be used.
foreach ($f in $old) {
    Remove-Item -LiteralPath $f -Force
    $d = Split-Path $f; while (-not (Get-ChildItem -LiteralPath $d -Force | Select-Object -First 1)) { Remove-Item -LiteralPath $d; $d = Split-Path $d }
}
if ($moveRepo) {
    $aside = "free-programs-disc (before $(Get-Date -Format 'yyyy-MM-dd HHmmss'))"
    Rename-Item -LiteralPath $kitRepo -NewName $aside
    Write-Host "The kit's copy of this folder differs from it, and is now '$aside'. Delete it when nothing in it is needed." -ForegroundColor Yellow
}
Copy-Folder $repo $kitRepo @('/XF', 'catalog.json.bak')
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
