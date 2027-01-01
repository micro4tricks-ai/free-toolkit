#requires -Version 7
<#
  Free Toolkit tests (no installs happen on this PC).
    1. every script parses
    2. catalog: 229+ programs, 14 pages, page counts, unique ids, every program reachable, readme numbers
    3. engine (under Windows PowerShell 5.1): version compare, name matching, installed detection, search
    4. disc folder: SHA256SUMS matches, every on-disc package has an install recipe with a silent switch
    5. UI under Windows PowerShell 5.1: renders, dry-run install queue, integrity check
  Usage: ./tests/run-tests.ps1 [-Disc C:\FreeToolkit-build\disc-basic-personal]
#>
param([string]$Disc = 'C:\FreeToolkit-build\disc-basic-personal', [switch]$SkipUi)
$ErrorActionPreference = 'Stop'
$Repo = Split-Path $PSScriptRoot -Parent
$fail = 0
function Check([string]$name, [scriptblock]$test) {
    try { $r = & $test; if ($r -eq $false) { throw 'returned false' }; Write-Host "  PASS  $name" -ForegroundColor Green }
    catch { $script:fail++; Write-Host "  FAIL  $name — $($_.Exception.Message)" -ForegroundColor Red }
}

Write-Host '1. Scripts parse'
foreach ($f in Get-ChildItem $Repo -Recurse -Include *.ps1 | Where-Object FullName -notmatch '\\\.git\\') {
    Check $f.Name {
        $errs = $null; [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$null, [ref]$errs)
        if ($errs) { throw ($errs | Select-Object -First 1).Message }
    }
}

Write-Host '2. Catalog'
$c = Get-Content -Raw "$Repo\catalog\catalog.json" | ConvertFrom-Json -AsHashtable
Check 'at least 229 programs' { $c.programs.Count -ge 229 }
Check '14 pages' { $c.pages.Count -eq 14 }
Check 'unique ids' { @($c.programs.id | Group-Object | Where-Object Count -gt 1).Count -eq 0 }
Check 'every program has a page, Arabic description and license' {
    $bad = @($c.programs | Where-Object { -not $_.pages -or -not $_.description.ar -or -not $_.licenseType })
    if ($bad) { throw ($bad.id -join ', ') }
}
Check 'alternatives point to catalog programs' {
    $ids = @($c.programs.id)
    $bad = foreach ($a in (Get-Content -Raw "$Repo\catalog\alternatives.json" | ConvertFrom-Json)) { $a.alts | Where-Object { $ids -notcontains $_ } }
    if ($bad) { throw ($bad -join ', ') }
}
Check 'rows of the alternatives: programs or a note, notes in both languages, no row twice' {
    $rows = Get-Content -Raw "$Repo\catalog\alternatives.json" | ConvertFrom-Json -AsHashtable
    $bad = @($rows | Where-Object { (-not $_.alts -and -not $_.note) -or ($_.note -and (-not $_.note.ar -or -not $_.note.en)) } | ForEach-Object { $_.paid }) + @($rows.paid | Group-Object | Where-Object Count -gt 1 | ForEach-Object { "$($_.Name) twice" })
    if ($bad) { throw ($bad -join ', ') }
}
Check 'add-program helpers (asset pattern, portable kind, repo detection)' {
    . "$Repo\lib\AddProgram.Helpers.ps1"
    $pat = ConvertTo-AssetPattern 'OBS-Studio-32.2.2-Windows-x64.zip'
    ('OBS-Studio-33.0.1-Windows-x64.zip' -match $pat) -and ('OBS-Studio-33.0.1-Windows-arm64.zip' -notmatch $pat) -and
    (Get-PortableKind 'PortableGit-2.56.0-64-bit.7z.exe') -eq 'sfx7z' -and (Get-PortableKind 'x.zip') -eq 'zip' -and (Get-PortableKind 'x.7z') -eq '7z' -and
    (Get-GitHubRepoFromText @('https://www.videolan.org', 'https://github.com/obsproject/obs-studio/releases')) -eq 'obsproject/obs-studio' -and
    @((Get-Content -Raw "$Repo\catalog\catalog.json" | ConvertFrom-Json).programs | Where-Object { $_.portable -and -not $_.portable.resolver }).Count -eq 0
}
Check 'profiles reference real pages' { -not ($c.profiles.pages | Where-Object { @($c.pages.id) -notcontains $_ }) }
Check 'no broken characters (UTF-8 read with an old code page)' {
    $broken = "$([char]0x0393)$([char]0x00C7)", "$([char]0x252C)", "$([char]0x00C3)", "$([char]0x00E2)$([char]0x20AC)", "$([char]0xFFFD)"
    $bad = foreach ($n in 'catalog', 'tips', 'alternatives', 'extensions') {
        $text = [IO.File]::ReadAllText("$Repo\catalog\$n.json")
        foreach ($b in $broken) { if ($text.Contains($b)) { "$n.json: $($text.Substring([Math]::Max(0, $text.IndexOf($b) - 25), 40) -replace '\s+', ' ')" } }
    }
    if ($bad) { throw ($bad -join ' | ') }
}
Check 'the numbers in the readme match the catalog' {
    # A program counts when one of its pages is in the profile and there is a file to download; "may share" is what -Edition public keeps.
    $readme = [IO.File]::ReadAllText("$Repo\README.md")
    $bad = foreach ($size in $c.buildProfiles.Keys) {
        $in = @($c.programs | Where-Object { $_.source.resolver -ne 'manual' -and ($_.pages | Where-Object { $c.buildProfiles[$size] -contains $_ }) })
        $share = @($in | Where-Object { if ($_.ContainsKey('redistributable_override')) { $_.redistributable_override } else { $_.redistributable } })
        $rows = [regex]::Matches($readme, '(?m)^\| `' + $size + '`[^|]*\|[^|]*\| (\d+) \| (\d+) \|')
        if ($rows.Count -ne 2) { "$size`: expected one row in each language, found $($rows.Count)" }
        foreach ($m in $rows) { if ($m.Groups[1].Value -ne $in.Count -or $m.Groups[2].Value -ne $share.Count) { "$size`: the readme says $($m.Groups[1].Value) and $($m.Groups[2].Value), the catalog has $($in.Count) and $($share.Count)" } }
    }
    $oss = @($c.programs | Where-Object { $_.licenseType -eq 'oss' }).Count
    $more = [regex]::Matches($readme, '\*\*(?:More than|أكثر من) (\d+) (?:programs are open source|برنامج(?:ًا)? مفتوح المصدر)')
    if ($more.Count -ne 2) { $bad = @($bad) + "expected the number of open source programs once in each language, found it $($more.Count) times" }
    foreach ($m in $more) { if ([int]$m.Groups[1].Value -ge $oss) { $bad = @($bad) + "the readme says more than $($m.Groups[1].Value) open source programs, the catalog has $oss" } }
    $rows = (Get-Content -Raw "$Repo\catalog\alternatives.json" | ConvertFrom-Json).Count
    $paid = [regex]::Matches($readme, '(\d+) (?:paid programs are covered|برنامج(?:ًا)? مدفوع)')
    if ($paid.Count -ne 2 -or @($paid | Where-Object { [int]$_.Groups[1].Value -ne $rows })) { $bad = @($bad) + "the list has $rows paid programs, the readme says $(@($paid | ForEach-Object { $_.Groups[1].Value }) -join ' and ')" }
    if ($bad) { throw (@($bad | Where-Object { $_ }) -join ' | ') }
}

Write-Host '3. Engine (Windows PowerShell 5.1)'
$engineTest = @'
. '__ENGINE__'
$r = @()
$r += (Compare-FtVersion '26.04' '26.10') -eq -1
$r += (Compare-FtVersion '1.4.1.1032' '1.4.1.1032') -eq 0
$r += (Compare-FtVersion '157.0.1' '156.9') -eq 1
$r += (Get-FtNormalizedName 'Mozilla Firefox (x64 en-US)') -eq 'mozilla firefox'
$r += (Get-FtNormalizedName '7-Zip 26.04 (x64 edition)') -eq '7-zip'
$apps = @([pscustomobject]@{ Name = 'Mozilla Firefox (x64 en-US)'; Version = '157.0.1'; Key = 'Mozilla Firefox' },
          [pscustomobject]@{ Name = '7-Zip 26.04 (x64)'; Version = '26.04'; Key = '{23170F69-40C1-2702-2604-000001000000}' })
$ff = @{ safeId = 'Mozilla.Firefox'; name = 'Firefox'; detect = @{ displayNames = @('Mozilla Firefox (en-US)'); productCodes = @() } }
$z = @{ safeId = '7zip.7zip'; name = '7-Zip'; detect = @{ displayNames = @('Nope'); productCodes = @('{23170F69-40C1-2702-2604-000001000000}') } }
$n = @{ safeId = 'x'; name = 'Krita'; detect = @{ displayNames = @('Krita'); productCodes = @() } }
$r += [bool](Find-FtInstalled $ff $apps)
$r += [bool](Find-FtInstalled $z $apps)
$r += -not (Find-FtInstalled $n $apps)
$apps += [pscustomobject]@{ Name = 'Appx:Microsoft.WindowsTerminal'; Version = '1.25'; Key = 'Appx:Microsoft.WindowsTerminal' }
$wt = @{ safeId = 'Microsoft.WindowsTerminal'; name = 'Windows Terminal'; detect = @{ displayNames = @('Windows Terminal'); productCodes = @(); packageNames = @('Microsoft.WindowsTerminal') } }
$r += [bool](Find-FtInstalled $wt $apps)
# Requirements: TortoiseGit pulls in Git (ordered first) and VC++ (runtime, first of all); an installed JDK is skipped.
$vc = @{ id = 'Microsoft.VCRedist.2015+.x64'; name = 'VC'; order = 1; detect = @{ displayNames = @('nope-vc') } }
$git = @{ id = 'Git.Git'; name = 'Git'; order = 50; detect = @{ displayNames = @('nope-git') } }
$tg = @{ id = 'TortoiseGit.TortoiseGit'; name = 'TortoiseGit'; order = 10; requires = @('Git.Git', 'Microsoft.VCRedist.2015+.x64'); detect = @{ displayNames = @('nope-tg') } }
$jdk = @{ id = 'Temurin'; name = 'Temurin'; order = 5; detect = @{ displayNames = @('Krita') } }
$nb = @{ id = 'NetBeans'; name = 'NetBeans'; order = 60; requires = @('Temurin'); detect = @{ displayNames = @('nope-nb') } }
$q = @(Resolve-FtQueue @($tg, $nb) @($vc, $git, $tg, $jdk, $nb) @([pscustomobject]@{ Name = 'Krita'; Version = '1'; Key = 'k' }))
$r += (($q | ForEach-Object { $_['id'] }) -join ',') -eq 'Microsoft.VCRedist.2015+.x64,Git.Git,TortoiseGit.TortoiseGit,NetBeans'
$r += ($git['requiredBy'] -join ',') -eq 'TortoiseGit'
$r += (Get-FtSha256 '__ENGINE__').Length -eq 64
$r -join ','
'@ -replace '__ENGINE__', "$Repo\app\Engine.ps1"
$tmp = Join-Path $env:TEMP 'ft-engine-test.ps1'; Set-Content $tmp $engineTest -Encoding utf8BOM
$out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $tmp
Check "engine unit checks ($out)" { $out -and $out -notmatch 'False' }

# Downloads at install: what the engine asks WinGet for, with WinGet itself replaced by a list of answers.
# WinGet 1.30.320 refuses portable packages in an administrator window unless they are installed for the whole PC.
$onlineTest = @'
. '__ENGINE__'
$script:calls = @(); $script:links = @(); $script:codes = @(); $script:pkgRoot = Join-Path $env:TEMP 'ft-online-test'
function Get-FtWinget { 'C:\fake\winget.exe' }
function Invoke-FtProcess([string]$File, [string]$Arguments, [string]$LogPath) {
    $script:calls += $Arguments
    if ($Arguments -match '--download-directory "([^"]+)"') { Set-Content (Join-Path $Matches[1] 'setup.exe') 'x' }
    $c = $script:codes[0]; $script:codes = @($script:codes | Select-Object -Skip 1); return $c
}
function New-FtShortcut([string]$Name, [string]$Target) { $script:links += "$Name=$(Split-Path $Target -Leaf)" }
function Get-FtWingetPackageRoot { $script:pkgRoot }
function New-Package([string]$Id, [string[]]$Files) {
    foreach ($f in $Files) { $p = Join-Path $script:pkgRoot "${Id}_Microsoft.Winget.Source_8wekyb3d8bbwe\$f"; New-Item -ItemType Directory -Force (Split-Path $p) | Out-Null; Set-Content $p 'x' }
}
function Try-Online($Program, [int64[]]$Codes) {
    $script:calls = @(); $script:links = @(); $script:codes = $Codes
    return (Install-FtProgram $Program 'X:\none' $null -AllowOnline)
}
if (Test-Path $script:pkgRoot) { Remove-Item $script:pkgRoot -Recurse -Force }
New-Package 'Rufus.Rufus' 'rufus-4.16.exe'
New-Package 'GodotEngine.GodotEngine' 'Godot_v4.6_win64.exe', 'Godot_v4.6_win64_console.exe'
New-Package 'CGSecurity.TestDisk' 'testdisk-7.3\testdisk_win.exe', 'testdisk-7.3\photorec_win.exe', 'testdisk-7.3\qphotorec_win.exe'
New-Package 'Ventoy.Ventoy' 'ventoy-1.1\VentoyGUI.exe', 'ventoy-1.1\Ventoy2Disk.exe'
$refused = -1978335107
$rufus = @{ id = 'Rufus.Rufus'; safeId = 'Rufus.Rufus'; name = 'Rufus'; source = @{ type = 'winget'; id = 'Rufus.Rufus' } }
$bad = @()
$r = Try-Online $rufus @(0)
if ($r.status -ne 'online' -or $script:calls.Count -ne 1 -or $script:calls[0] -match '--scope') { $bad += 'an accepted install must be asked once, without a scope' }
if ($script:links) { $bad += 'a normal install makes its own shortcuts' }
$r = Try-Online $rufus @($refused, 0)
if ($r.status -ne 'online' -or $script:calls.Count -ne 2 -or $script:calls[1] -notmatch '--scope machine') { $bad += "a refused portable must be asked again for the whole PC (status $($r.status), $($script:calls.Count) calls)" }
if (($script:links -join ',') -ne 'Rufus=rufus-4.16.exe') { $bad += "Rufus shortcut: $($script:links -join ',')" }
$r = Try-Online $rufus @($refused, 5)
if ($r.status -ne 'failed' -or $r.message -notmatch '5') { $bad += 'a second refusal is a failure' }
$r = Try-Online $rufus @(-1978335212)
if ($r.status -ne 'failed' -or $script:calls.Count -ne 1) { $bad += 'another error must not be tried again' }
$r = Try-Online @{ id = 'GodotEngine.GodotEngine'; safeId = 'x'; name = 'Godot'; source = @{ type = 'winget'; id = 'GodotEngine.GodotEngine' } } @($refused, 0)
if (($script:links -join ',') -ne 'Godot=Godot_v4.6_win64.exe') { $bad += "Godot shortcut: $($script:links -join ',')" }
$r = Try-Online @{ id = 'CGSecurity.TestDisk'; safeId = 'x'; name = 'PhotoRec suite'; source = @{ type = 'winget'; id = 'CGSecurity.TestDisk' } } @($refused, 0)
if (($script:links -join ',') -ne 'PhotoRec suite=testdisk-7.3') { $bad += "a set of tools gets a shortcut to its folder: $($script:links -join ',')" }
$r = Try-Online @{ id = 'Ventoy.Ventoy'; safeId = 'x'; name = 'Ventoy'; install = @{ runFile = 'ventoy-*/Ventoy2Disk.exe' }; source = @{ type = 'winget'; id = 'Ventoy.Ventoy' } } @($refused, 0)
if (($script:links -join ',') -ne 'Ventoy=Ventoy2Disk.exe') { $bad += "Ventoy shortcut: $($script:links -join ',')" }
$r = Try-Online @{ id = 'Rufus.Rufus'; safeId = 'x'; name = 'Rufus'; install = @{ noShortcut = $true }; source = @{ type = 'winget'; id = 'Rufus.Rufus' } } @($refused, 0)
if ($script:links) { $bad += 'command-line tools get no shortcut' }
# Programs taken from GitHub for the disc are installed through WinGet when they are not on it.
$r = Try-Online @{ id = 'Qalculate.Qalculate'; safeId = 'x'; name = 'Qalculate'; source = @{ type = 'url'; url = 'https://example.invalid'; wingetId = 'Qalculate.Qalculate' } } @(0)
if ($r.status -ne 'online' -or "$($script:calls)" -notmatch 'install --id "Qalculate.Qalculate"') { $bad += 'a program with a WinGet id must be installed, not only its page opened' }
# A setup that WinGet lists as portable: download it and run it, do not file it away.
$r = Try-Online @{ id = 'Microsoft.WindowsAppRuntime.2'; safeId = 'x'; name = 'Windows App Runtime'; install = @{ type = 'exe'; args = '--quiet'; wingetDownload = $true }; source = @{ type = 'winget'; id = 'Microsoft.WindowsAppRuntime.2' } } @(0, 0)
if ($r.status -ne 'online' -or $script:calls.Count -ne 2 -or $script:calls[0] -notmatch '^download ' -or $script:calls[1] -ne '--quiet') { $bad += "Windows App Runtime: $($r.status) $($r.message) $($script:calls -join ' | ')" }
Remove-Item $script:pkgRoot -Recurse -Force
if ($bad) { $bad -join '; ' } else { 'OK' }
'@ -replace '__ENGINE__', "$Repo\app\Engine.ps1"
$tmp = Join-Path $env:TEMP 'ft-online-test.ps1'; Set-Content $tmp $onlineTest -Encoding utf8BOM
$online = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $tmp
Check 'downloads at install: WinGet portables, shortcuts, programs with a WinGet id' { if ("$online" -ne 'OK') { throw "$online" } }

# The window's own search, without opening the window: exact names, and one letter missing in a free or a paid name.
$searchTest = @'
. '__REPO__\app\Engine.ps1'
$src = [IO.File]::ReadAllText('__REPO__\app\FreeToolkit.ps1', [Text.Encoding]::UTF8)
$ast = [Management.Automation.Language.Parser]::ParseInput($src, [ref]$null, [ref]$null)
Add-Type -TypeDefinition ('namespace FreeToolkit { ' + [regex]::Match($src, '(?s)public static class TextUtil \{.*?\n    \}').Value + ' }')
foreach ($f in 'Get-Norm', 'Get-AltMatch', 'Find-Items') { . ([scriptblock]::Create($ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $f }, $true).Extent.Text)) }
Add-Type -AssemblyName System.Web.Extensions
$js = New-Object Web.Script.Serialization.JavaScriptSerializer; $js.MaxJsonLength = 50MB
$programs = $js.DeserializeObject([IO.File]::ReadAllText('__REPO__\catalog\catalog.json', [Text.Encoding]::UTF8))['programs']
$Catalog = @{ alternatives = $js.DeserializeObject([IO.File]::ReadAllText('__REPO__\catalog\alternatives.json', [Text.Encoding]::UTF8)) }
$Items = foreach ($p in $programs) {
    [pscustomobject]@{ Id = $p['id']; Data = @{ safeId = $p['id'] }; Order = [int]$p['order']; IsOss = ($p['licenseType'] -eq 'oss')
        NameNorm = Get-Norm $p['name']; SearchNorm = Get-Norm (@($p['name'], $p['id'], $p['description']['ar'], $p['description']['en']) -join ' ') }
}
$bad = foreach ($t in @(@('firefox', 'Mozilla.Firefox'), @('fierfox', 'Mozilla.Firefox'), @('photoshop', 'KDE.Krita'), @('photshop', 'KDE.Krita'), @('camtasia', 'OBSProject.OBSStudio'), @('camtesia', 'OBSProject.OBSStudio'))) {
    if (@(Find-Items $t[0] | ForEach-Object { $_.Id }) -notcontains $t[1]) { "$($t[0]) does not find $($t[1])" }
}
# Every name and search word of every row finds all the row's programs, and its note when it has one.
foreach ($a in $Catalog.alternatives) {
    $words = @(@($a['paid'] -replace '\(.*?\)', '' -split '/') + @($a['ar'] -split '،') + @([string]$a['search'] -split '،') | ForEach-Object { $_.Trim() } | Where-Object { $_.Length -ge 3 })
    foreach ($w in $words) { if ((Get-AltMatch $a (Get-Norm $w)) -notin 'start', 'word') { $bad = @($bad) + "$w does not find the row $($a['paid'])" } }
}
foreach ($t in @(@('فيزيو', 'JGraph.Draw'), @('visio', 'JGraph.Draw'), @('سكتش اب', 'eTeks.SweetHome3D'), @('spss', 'RProject.R'), @('كابكات', 'OpenShot.OpenShot'), @('ضغط صور', 'SaeraSoft.CaesiumImageCompressor'))) {
    if (@(Find-Items $t[0] | ForEach-Object { $_.Id }) -notcontains $t[1]) { $bad = @($bad) + "$($t[0]) does not find $($t[1])" }
}
# A known paid program never brings near misses (Visio used to find FFmpeg), and one without a replacement brings none.
if (@(Find-Items 'فيزيو' | ForEach-Object { $_.Id }) -contains 'Gyan.FFmpeg') { $bad = @($bad) + 'Visio finds FFmpeg' }
if (@(Find-Items 'كاسبر سكاي').Count) { $bad = @($bad) + 'Kaspersky must show only its note' }
$bad = @($bad | Where-Object { $_ })
if (@(Find-Items 'رسم' | ForEach-Object { $_.Id }) -contains 'RProject.R') { $bad = @($bad) + 'a general word finds whole phrases' }
if (@(Find-Items 'fonts' | ForEach-Object { $_.Id }) -notcontains 'FontForge.FontForge') { $bad = @($bad) + 'fonts does not find FontForge' }
if ($bad) { $bad -join '; ' } else { 'OK' }
'@ -replace '__REPO__', $Repo
$tmp = Join-Path $env:TEMP 'ft-search-test.ps1'; Set-Content $tmp $searchTest -Encoding utf8BOM
$found = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $tmp
Check 'search finds free and paid names, also with a typo' { if ("$found" -ne 'OK') { throw "$found" } }

if (Test-Path $Disc) {
    Write-Host "4. Disc folder $Disc"
    $dc = Get-Content -Raw "$Disc\catalog.json" | ConvertFrom-Json -AsHashtable
    Check 'SHA256SUMS match' {
        $bad = foreach ($l in Get-Content "$Disc\SHA256SUMS.txt") {
            $p = Join-Path $Disc ($l.Substring(66) -replace '/', '\')
            if (-not (Test-Path -LiteralPath $p) -or (Get-FileHash -LiteralPath $p).Hash.ToLowerInvariant() -ne $l.Substring(0, 64)) { $l.Substring(66) }
        }
        if ($bad) { throw "$(@($bad).Count) mismatches: $($bad | Select-Object -First 3)" }
    }
    Check 'on-disc packages have a silent recipe' {
        $bad = @($dc.programs | Where-Object { $_.onDisc -and -not $_.install.args -and -not $_.install.interactive -and $_.install.type -notin 'portable', 'zip', 'msix' })
        if ($bad) { throw ($bad.id -join ', ') }
    }
    Check 'portable programs unpack for "run without installing"' {
        $runTest = @'
. '__ENGINE__'
$cat = Read-FtCatalog '__DISC__'
$out = foreach ($p in $cat['programs']) {
    if (-not (Test-FtCanRun $p)) { continue }
    try { $r = Start-FtPortableRun $p '__DISC__' $null -NoLaunch; if (-not $r.targets) { "$($p['id']): no target" } } catch { "$($p['id']): $($_.Exception.Message)" }
    Clear-FtRunCache   # one at a time: all of them unpacked together need more than 10 GB
}
if ($out) { $out -join '; ' } else { 'OK' }
'@ -replace '__ENGINE__', "$Disc\app\Engine.ps1" -replace '__DISC__', $Disc
        $tmp2 = Join-Path $env:TEMP 'ft-run-test.ps1'; Set-Content $tmp2 $runTest -Encoding utf8BOM
        $res = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $tmp2
        if ($res -ne 'OK') { throw $res }
        $true
    }
    Check 'Start.exe, autorun.inf, docs and license present' { (Test-Path "$Disc\Start.exe") -and (Test-Path "$Disc\app\LICENSE.txt") -and (Test-Path "$Disc\autorun.inf") -and (Test-Path "$Disc\docs\اقرأني.html") }

    if (-not $SkipUi) {
        Write-Host '5. UI (Windows PowerShell 5.1, dry run)'
        $shots = Join-Path $env:TEMP 'ft-ui-test'; New-Item -ItemType Directory -Force $shots | Out-Null
        foreach ($case in @(@{ n = 'main'; a = @() }, @{ n = 'english-dark'; a = @('-Lang', 'en', '-Theme', 'dark') },
                @{ n = 'search'; a = @('-Search', 'photoshop') }, @{ n = 'portable'; a = @('-Page', 'portable') }, @{ n = 'install'; a = @('-SelectProfile', 'newpc', '-DryRun', '-ShowOverlay', 'install') },
                @{ n = 'details'; a = @('-ShowOverlay', 'details') }, @{ n = 'wizard'; a = @('-ShowOverlay', 'wizard2') }, @{ n = 'wizard-apply'; a = @('-ShowOverlay', 'wizardapply') },
                @{ n = 'favorites'; a = @('-ShowOverlay', 'favorites') }, @{ n = 'fuzzy-search'; a = @('-Search', 'fierfox') }, @{ n = 'one-result'; a = @('-Search', 'LibreOffice') },
                @{ n = 'note-only'; a = @('-Search', 'kaspersky') }, @{ n = 'alternatives'; a = @('-Page', 'alternatives') })) {
            Check "UI $($case.n)" {
                $png = Join-Path $shots "$($case.n).png"; Remove-Item $png -ErrorAction SilentlyContinue
                $args2 = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-File', "$Disc\app\FreeToolkit.ps1", '-Screenshot', $png) + $case.a
                $p = Start-Process powershell.exe -ArgumentList $args2 -PassThru -NoNewWindow -RedirectStandardError "$shots\err.txt"
                if (-not $p.WaitForExit(120000)) { $p.Kill(); throw 'timeout' }
                $err = Get-Content "$shots\err.txt" -Raw; if ($err) { throw $err }
                Test-Path $png
            }
        }
        Write-Host "  screenshots: $shots"
    }
}
Write-Host ''
if ($fail) { Write-Host "$fail test(s) failed" -ForegroundColor Red; exit 1 } else { Write-Host 'All tests passed' -ForegroundColor Green }
