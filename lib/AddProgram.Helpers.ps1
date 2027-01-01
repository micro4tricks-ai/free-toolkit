# Functions behind tools/add-program.ps1 (PowerShell 7). Kept separate so the window's background jobs can load them.
# Everything here reads official sources only: WinGet's manifests, GitHub releases, or a file the user picked.

$script:Repo = Split-Path $PSScriptRoot -Parent
$script:CatalogPath = Join-Path $script:Repo 'catalog\catalog.json'
$script:BuildRoot = $(if ($env:FREETOOLKIT_BUILD) { $env:FREETOOLKIT_BUILD } else { 'C:\FreeToolkit-build' })   # Free Toolkit Manager.cmd sets FREETOOLKIT_BUILD
. (Join-Path $PSScriptRoot 'Build.Helpers.ps1')

$script:OssPattern = '\b(GPL|LGPL|AGPL|MIT|Apache|BSD|MPL|ISC|Zlib|Unlicense|EPL|CC0|PSF|Artistic|OFL|PostgreSQL|Open source)\b'
# Installer types WinGet (and the disc) install silently without extra switches.
$script:SilentTypes = 'inno', 'nullsoft', 'msi', 'wix', 'burn', 'msix', 'zip', 'portable'

# ---------------------------------------------------------------- catalog (with backup + check after every write)
function Read-Catalog { Get-Content -Raw $script:CatalogPath | ConvertFrom-Json -AsHashtable }

function Save-Catalog($c) {
    # Keeps the previous file as catalog.json.bak and refuses to leave a broken catalog behind.
    $json = $c | ConvertTo-Json -Depth 12
    $null = $json | ConvertFrom-Json -AsHashtable   # throws if the result would not parse
    Copy-Item $script:CatalogPath "$($script:CatalogPath).bak" -Force
    Set-Content -LiteralPath $script:CatalogPath -Value $json -Encoding utf8NoBOM
    $back = Read-Catalog
    if (@($back.programs).Count -ne @($c.programs).Count) {
        Copy-Item "$($script:CatalogPath).bak" $script:CatalogPath -Force
        throw 'The catalog did not save correctly; the previous version was restored'
    }
}

function Get-CatalogProgram([string]$Id) { (Read-Catalog).programs | Where-Object { $_.id -eq $Id } | Select-Object -First 1 }

function Remove-CatalogProgram([string]$Id) {
    $c = Read-Catalog
    $before = @($c.programs).Count
    $c.programs = @($c.programs | Where-Object { $_.id -ne $Id })
    if (@($c.programs).Count -eq $before) { throw "'$Id' is not in the catalog" }
    Save-Catalog $c
    Remove-Item -LiteralPath (Join-Path $script:Repo "catalog\icons\$(Get-SafeName $Id).png") -Force -ErrorAction SilentlyContinue
    $tipsPath = Join-Path $script:Repo 'catalog\tips.json'
    if (Test-Path $tipsPath) {
        $tips = Get-Content -Raw $tipsPath | ConvertFrom-Json -AsHashtable
        if ($tips.Contains($Id)) { $tips.Remove($Id); $tips | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $tipsPath -Encoding utf8NoBOM }
    }
}

function Set-CatalogPortable([string]$Id, $Spec) {
    # $Spec = $null removes the portable version.
    $c = Read-Catalog
    $p = $c.programs | Where-Object { $_.id -eq $Id } | Select-Object -First 1
    if (-not $p) { throw "'$Id' is not in the catalog" }
    if ($Spec) { $p['portable'] = $Spec } elseif ($p.Contains('portable')) { $p.Remove('portable') }
    Save-Catalog $c
}

function Save-Tip([string]$Id, [string]$WAr, [string]$UAr, [string]$WEn, [string]$UEn) {
    # The hover card shown on the program's card: what it is / what it's good for (Arabic + English).
    if (-not $WAr) { return }
    $path = Join-Path $script:Repo 'catalog\tips.json'
    $tips = if (Test-Path $path) { Get-Content -Raw $path | ConvertFrom-Json -AsHashtable } else { [ordered]@{} }
    $tips[$Id] = [ordered]@{ ar = @($WAr, $UAr); en = @($(if ($WEn) { $WEn } else { $WAr }), $(if ($UEn) { $UEn } else { $UAr })) }
    $tips | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $path -Encoding utf8NoBOM
}

# ---------------------------------------------------------------- WinGet
function Search-Winget([string]$Query) {
    $out = & winget search $Query --source winget --accept-source-agreements --disable-interactivity 2>&1 | ForEach-Object { "$_" }
    $hi = 0..($out.Count - 1) | Where-Object { $out[$_] -match '^\s*Name\s+Id\s+Version' } | Select-Object -First 1
    if ($null -eq $hi) { return @() }
    $h = $out[$hi] -replace '^.*?(?=Name\s)', ''
    $iId = $h.IndexOf('Id'); $iVer = $h.IndexOf('Version'); $iMatch = $h.IndexOf('Match'); $iSrc = $h.IndexOf('Source')
    $end = if ($iMatch -gt 0) { $iMatch } elseif ($iSrc -gt 0) { $iSrc } else { 9999 }
    foreach ($l in $out[($hi + 2)..($out.Count - 1)]) {
        if ($l.Length -lt $iVer) { continue }
        [pscustomobject]@{
            Name    = $l.Substring(0, $iId).Trim()
            Id      = $l.Substring($iId, $iVer - $iId).Trim()
            Version = $l.Substring($iVer, [Math]::Max(0, [Math]::Min($end, $l.Length) - $iVer)).Trim()
        }
    }
}

function Get-WingetInfo([string]$Id) {
    $out = & winget show --id $Id --exact --source winget --accept-source-agreements --disable-interactivity 2>&1 | Out-String
    $info = @{ id = $Id }
    if ($out -match "Found (.+?) \[") { $info.name = $Matches[1].Trim() }
    foreach ($k in 'Version', 'License', 'Publisher', 'Homepage', 'Description', 'Publisher Url', 'Release Notes Url') {
        if ($out -match "(?m)^\s*${k}:\s*(.+)$") { $info[($k -replace ' ', '').ToLowerInvariant()] = $Matches[1].Trim() }
    }
    if (-not $info.name) { throw "WinGet does not know '$Id'" }
    $info
}

function Get-WingetManifest([string]$Id, [string]$Version) {
    # The installer manifest straight from microsoft/winget-pkgs: installer type, silent switch, architectures.
    Import-Module powershell-yaml -ErrorAction Stop
    $u = "https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests/$($Id.Substring(0, 1).ToLowerInvariant())/$($Id.Replace('.', '/'))/$Version/$Id.installer.yaml"
    $y = (Invoke-WebRequest $u -UseBasicParsing -Headers @{ 'User-Agent' = 'FreeToolkit-Builder' }).Content | ConvertFrom-Yaml
    $all = @($y.Installers | ForEach-Object {
            [pscustomobject]@{
                arch   = $_.Architecture
                type   = $(if ($_.InstallerType) { $_.InstallerType } else { $y.InstallerType })
                nested = $(if ($_.NestedInstallerType) { $_.NestedInstallerType } else { $y.NestedInstallerType })
                silent = $(if ($_.InstallerSwitches.Silent) { $_.InstallerSwitches.Silent } else { $y.InstallerSwitches.Silent })
                url    = $_.InstallerUrl
                scope  = $(if ($_.Scope) { $_.Scope } else { $y.Scope })
            } })
    # Same preference as WinGet on a 64-bit PC: x64, then neutral, then x86.
    $best = foreach ($a in 'x64', 'neutral', 'x86') { $all | Where-Object arch -eq $a | Select-Object -First 1 }
    $deps = @($y.Dependencies.PackageDependencies.PackageIdentifier) + @($y.Installers.Dependencies.PackageDependencies.PackageIdentifier) | Where-Object { $_ } | Select-Object -Unique
    [pscustomobject]@{ installers = $all; best = @($best)[0]; dependencies = @($deps) }
}

function Get-GitHubRepoFromText([string[]]$Text) {
    foreach ($t in $Text) { if ($t -match 'github\.com/([\w.-]+)/([\w.-]+?)(?:\.git|/|$)') { return "$($Matches[1])/$($Matches[2])" } }
    return $null
}

function Test-WingetCandidate([string]$Id) {
    # Checks before adding a WinGet program. Returns the info plus a list of { level = ok|warn|fail; text }.
    $checks = [Collections.Generic.List[object]]::new()
    function Add-Check($level, $text) { $checks.Add([pscustomobject]@{ level = $level; text = $text }) }
    $i = Get-WingetInfo $Id
    $c = Read-Catalog
    $dup = $c.programs | Where-Object { $_.id -eq $Id -or ($_.source.id -eq $Id) -or ($_.name -eq $i.name) } | Select-Object -First 1
    if ($dup) { Add-Check 'fail' "موجود في الكتالوج مسبقًا: $($dup.name) ($($dup.id))" } else { Add-Check 'ok' 'غير موجود على الأسطوانة مسبقًا' }
    $m = $null
    try { $m = Get-WingetManifest $Id $i.version } catch { Add-Check 'warn' "تعذّرت قراءة ملف المواصفات من WinGet: $($_.Exception.Message)" }
    $portable = 'none'
    if ($m) {
        $b = $m.best
        if (-not $b) { Add-Check 'fail' 'لا توجد نسخة لويندوز 64 بت' }
        else {
            Add-Check $(if ($b.arch -eq 'x86') { 'warn' } else { 'ok' }) "النسخة: $($b.arch) · نوع ملف التثبيت: $($b.type)$(if ($b.nested) { " (بداخله $($b.nested))" })"
            $eff = if ($b.type -eq 'zip') { $b.nested } else { $b.type }
            if ($eff -in $script:SilentTypes -or $b.silent) { Add-Check 'ok' 'يُثبَّت بصمت (دون الضغط على Next)' }
            else { Add-Check 'warn' 'لا يُعرف لملف التثبيت هذا أمر تثبيت صامت: سيُعلَّم بأنه يطرح أسئلة، ويُثبَّت في النهاية' }
            if ($b.scope -eq 'user') { Add-Check 'warn' 'يُثبَّت للمستخدم الحالي فقط (وليس لجميع المستخدمين)' }
            $portable = if ($b.type -eq 'portable' -or $eff -eq 'portable') { 'native' } elseif ($b.type -in 'msi', 'wix') { 'msi' } else { 'none' }
        }
        $inCat = @($c.programs.id)
        foreach ($d in $m.dependencies) {
            if ($inCat -contains $d) { Add-Check 'ok' "يحتاج إلى $d، وهو موجود على الأسطوانة وسيُثبَّت قبله" }
            else { Add-Check 'warn' "يحتاج إلى $d، وهو غير موجود على الأسطوانة" }
        }
    }
    switch ($portable) {
        'native' { Add-Check 'ok' 'محمول أصلًا: سيظهر عليه زر «▶ تشغيل»' }
        'msi' { Add-Check 'ok' 'ملف التثبيت MSI: يمكن تشغيله دون تثبيت (من تبويب «نسخة محمولة»)' }
        default {
            $repo = Get-GitHubRepoFromText @($i.homepage, $i.publisherurl, $i.releasenotesurl, $(if ($m) { $m.best.url }))
            if ($repo) { Add-Check 'ok' "له صفحة على GitHub ($repo): ابحث فيها عن نسخة محمولة من تبويب «نسخة محمولة»" }
        }
    }
    $lic = if ($i.license -match $script:OssPattern) { 'oss' } else { 'freeware' }
    Add-Check 'ok' "الرخصة: $($i.license) → $(if ($lic -eq 'oss') { 'مفتوح المصدر' } else { 'مجاني' })"
    [pscustomobject]@{ info = $i; manifest = $m; checks = $checks; licenseType = $lic
        canAdd = -not ($checks | Where-Object level -eq 'fail') }
}

function New-WingetEntry([string]$Id, [string]$DescAr, [string[]]$PageIds, [string]$LicType) {
    $i = Get-WingetInfo $Id
    $lt = if ($LicType) { $LicType } elseif ($i.license -match $script:OssPattern) { 'oss' } else { 'freeware' }
    [ordered]@{
        id = $Id; name = $i.name; description = @{ ar = $DescAr; en = $i.description }
        license = $(if ($i.license) { $i.license } else { 'Unknown' }); licenseType = $lt; pages = @($PageIds)
        source = [ordered]@{ type = 'winget'; id = $Id }; specVersion = $i.version; suggested = $true
        redistributable = ($lt -eq 'oss')
    }
}

function New-LocalEntry([string]$Path, [string]$ProgName, [string]$DescAr, [string[]]$PageIds, [string]$ArgsText, [string]$LicType, [string]$Lic, [bool]$IsPortable) {
    $Path = (Resolve-Path -LiteralPath $Path).ProviderPath
    $id = 'local.' + (Get-SafeName ($ProgName -replace '\s+', ''))
    $dest = Join-Path $script:Repo "local-packages\$id"
    New-Item -ItemType Directory -Force $dest | Out-Null
    Copy-Item -LiteralPath $Path -Destination $dest -Force
    $type = Get-InstallerTypeFromFile $Path
    # Portable: no setup to run; the disc can install it (copy + Start menu shortcut) or run it without installing.
    if ($IsPortable -and $type -ne 'zip') { $type = 'portable' }
    if ($IsPortable) { $ArgsText = $null }
    $sig = Get-FileSignatureInfo $Path
    $vi = (Get-Item -LiteralPath $Path).VersionInfo
    if (-not $IsPortable -and -not $ArgsText -and $script:DefaultSilent.ContainsKey($type)) { $ArgsText = $script:DefaultSilent[$type] }
    $lt = if ($LicType) { $LicType } else { 'freeware' }
    [ordered]@{
        id = $id; name = $ProgName; description = @{ ar = $DescAr; en = $null }
        license = $(if ($Lic) { $Lic } else { 'See publisher' }); licenseType = $lt; pages = @($PageIds)
        source = [ordered]@{ type = 'local'; path = "local-packages/$id/$([IO.Path]::GetFileName($Path))"; installerType = $type; args = $ArgsText
            sha256 = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant(); signer = $sig.signer; signatureStatus = $sig.status }
        specVersion = $(if ($vi.ProductVersion) { $vi.ProductVersion.Trim() } else { $null }); suggested = $true
        redistributable = ($lt -eq 'oss')
    }
}

function Add-CatalogProgram($Entry) {
    $c = Read-Catalog
    if ($c.programs | Where-Object { $_.id -eq $Entry.id }) { throw "'$($Entry.id)' is already in the catalog" }
    $valid = @($c.pages.id)
    $bad = @($Entry.pages | Where-Object { $valid -notcontains $_ })
    if ($bad) { throw "Unknown page(s): $($bad -join ', '). Valid: $($valid -join ', ')" }
    if (-not $Entry.pages) { throw 'Pick at least one page' }
    $Entry.order = 1 + (($c.programs | Measure-Object order -Maximum).Maximum)
    $Entry.addedBy = 'add-program'; $Entry.addedAt = (Get-Date).ToString('s')
    $c.programs = @($c.programs) + @($Entry)
    Save-Catalog $c
}

# ---------------------------------------------------------------- portable versions
function Get-CacheEntry([string]$Id) {
    $f = Join-Path $script:BuildRoot "cache\$(Get-SafeName $Id)\entry.json"
    if (Test-Path $f) { Get-Content -Raw $f | ConvertFrom-Json -AsHashtable } else { $null }
}

function Get-PortableState($Program) {
    # How this catalog program can "run without installing": native | portable (has a spec) | msi (possible) | none.
    $e = Get-CacheEntry $Program.id
    $t = if ($e) { $e.install.type } elseif ($Program.source.installerType) { $Program.source.installerType } else { $null }
    $nested = if ($e) { $e.install.nestedType } else { $Program.source.nestedType }
    if ($Program.portable) { return [pscustomobject]@{ state = 'portable'; type = $t; text = "✓ محمول ($(switch ($Program.portable.resolver) { 'msiAdmin' { 'MSI' } 'github' { 'GitHub' } 'local' { 'ملف' } default { $_ } }))" } }
    if ($t -eq 'portable' -or ($t -eq 'zip' -and "$nested" -in '', 'portable')) { return [pscustomobject]@{ state = 'native'; type = $t; text = '✓ محمول أصلًا' } }
    if ($t -in 'msi', 'wix') { return [pscustomobject]@{ state = 'msi'; type = $t; text = 'ممكن من ملف MSI' } }
    [pscustomobject]@{ state = 'none'; type = $t; text = $(if ($t) { "غير متاح ($t)" } else { 'لم يُنزَّل بعد' }) }
}

function Get-PortableKind([string]$FileName) {
    switch -Regex ($FileName) {
        '\.7z\.exe$' { return 'sfx7z' }
        '\.zip$' { return 'zip' }
        '\.7z$' { return '7z' }
        '\.exe$' { return 'exe' }
        default { return $null }
    }
}

function Get-PortableKindFromFile([string]$Path) {
    # Like Get-PortableKind, but a self-extracting 7z is recognised by content (Kdenlive's "_standalone.exe").
    $kind = Get-PortableKind $Path
    if ($kind -ne 'exe') { return $kind }
    $fs = [IO.File]::OpenRead($Path)
    try {
        $buf = New-Object byte[] ([Math]::Min($fs.Length, 4MB))
        $n = $fs.Read($buf, 0, $buf.Length)
        for ($i = 0; $i -le $n - 6; $i++) {
            if ($buf[$i] -eq 0x37 -and $buf[$i + 1] -eq 0x7A -and $buf[$i + 2] -eq 0xBC -and $buf[$i + 3] -eq 0xAF -and $buf[$i + 4] -eq 0x27 -and $buf[$i + 5] -eq 0x1C) { return 'sfx7z' }
        }
    } finally { $fs.Dispose() }
    'exe'
}

function ConvertTo-AssetPattern([string]$Name) {
    # "OBS-Studio-32.2.2-Windows-x64.zip" -> '^OBS-Studio-[\d.]+-Windows-x64\.zip$' so next month's release still matches.
    $parts = [regex]::Split($Name, '(\d+(?:\.\d+)+)')
    $rx = for ($i = 0; $i -lt $parts.Count; $i++) { if ($i % 2) { '[\d.]+' } else { [regex]::Escape($parts[$i]) } }
    '^' + ($rx -join '') + '$'
}

function Get-GitHubPortableAssets([string]$RepoName) {
    # Release files that look like a ready-to-run Windows build (zip / 7z / portable exe), newest release first.
    $h = @{ 'User-Agent' = 'FreeToolkit-Builder' }
    $tok = try { (& gh auth token 2>$null) } catch { $null }
    if ($tok) { $h.Authorization = "Bearer $tok" }
    $rel = Invoke-RestMethod "https://api.github.com/repos/$RepoName/releases/latest" -Headers $h
    @($rel.assets | Where-Object { $_.name -match '(?i)\.(zip|7z|exe)$' -and $_.name -notmatch '(?i)arm64|aarch64|woa|macos|darwin|linux|\.sig$|symbols|pdb|debug|src|source' } | ForEach-Object {
            $kind = Get-PortableKind $_.name
            $score = 0
            if ($_.name -match '(?i)portable') { $score += 3 }
            if ($_.name -match '(?i)x64|x86_64|win64|64') { $score += 2 }
            if ($_.name -match '(?i)setup|install') { $score -= 4 }
            if ($kind -eq 'exe' -and $_.name -notmatch '(?i)portable') { $score -= 2 }
            [pscustomobject]@{ Name = $_.name; SizeMB = [math]::Round($_.size / 1MB, 1); Kind = $kind; Digest = [bool]($_.digest -match '^sha256:')
                Url = $_.browser_download_url; Pattern = (ConvertTo-AssetPattern $_.name); Score = $score; Tag = $rel.tag_name
                Verified = $(if ($_.digest -match '^sha256:') { '✓ بصمة رسمية' } else { '⚠ بلا بصمة' }) }
        } | Sort-Object Score -Descending)
}

function Get-SevenZrPath {
    $p = Join-Path $script:BuildRoot 'cache\_tools\7zr\7zr.exe'
    if (Test-Path $p) { return $p }
    $r = Resolve-DirectSource ([pscustomobject]@{ resolver = 'github'; repo = 'ip7z/7zip'; assetPattern = '^7zr\.exe$' })
    New-Item -ItemType Directory -Force (Split-Path $p) | Out-Null
    Invoke-WebRequest $r.url -OutFile $p -Headers @{ 'User-Agent' = 'FreeToolkit-Builder' }
    if ((Get-FileHash $p).Hash.ToLowerInvariant() -ne $r.sha256) { Remove-Item $p; throw '7zr.exe hash mismatch' }
    @{ version = $r.version; sha256 = $r.sha256 } | ConvertTo-Json | Set-Content (Join-Path (Split-Path $p) '7zr.json') -Encoding utf8NoBOM
    $p
}

function Get-ArchiveExes([string]$Path) {
    # .exe files inside a portable archive (relative paths), to pick the program's main file.
    switch (Get-PortableKindFromFile $Path) {
        'zip' {
            Add-Type -AssemblyName System.IO.Compression.FileSystem
            $z = [IO.Compression.ZipFile]::OpenRead($Path)
            try { return @($z.Entries | Where-Object { $_.FullName -match '\.exe$' } | ForEach-Object { $_.FullName }) } finally { $z.Dispose() }
        }
        { $_ -in '7z', 'sfx7z' } {
            $x = Get-SevenZrPath
            $lines = & $x l -slt -ba $Path 2>$null
            return @($lines | Where-Object { $_ -match '^Path = (.+\.exe)$' } | ForEach-Object { $Matches[1] })
        }
        'exe' { return @([IO.Path]::GetFileName($Path)) }
    }
    @()
}

function Get-MsiExes([string]$Path) {
    # File names in the MSI's File table, read without installing or unpacking it.
    $i = New-Object -ComObject WindowsInstaller.Installer
    $db = $i.GetType().InvokeMember('OpenDatabase', 'InvokeMethod', $null, $i, @($Path, 0))
    $v = $db.GetType().InvokeMember('OpenView', 'InvokeMethod', $null, $db, @('SELECT FileName FROM File'))
    $null = $v.GetType().InvokeMember('Execute', 'InvokeMethod', $null, $v, $null)
    $names = while ($r = $v.GetType().InvokeMember('Fetch', 'InvokeMethod', $null, $v, $null)) {
        (($r.GetType().InvokeMember('StringData', 'GetProperty', $null, $r, 1)) -split '\|')[-1]
    }
    @($names | Where-Object { $_ -like '*.exe' } | Select-Object -Unique)
}

function Get-ProgramExes([string]$Id) {
    # Main-file candidates for a program already downloaded to the build cache (its MSI).
    $e = Get-CacheEntry $Id
    if (-not $e) { throw 'لم يُنزَّل البرنامج بعد: ابنِ الأسطوانة مرة، أو اضغط «تجربة» بعد الحفظ' }
    $f = Join-Path $script:BuildRoot "cache\$(Get-SafeName $Id)\$($e.file)"
    if ($e.install.type -in 'msi', 'wix') { return Get-MsiExes $f }
    Get-ArchiveExes $f
}

function New-PortableSpec([string]$Source, [hashtable]$Opt) {
    # $Source: msi | github | local. Same shape as the hand-written entries in catalog.json.
    $s = [ordered]@{}
    switch ($Source) {
        'msi' { $s.resolver = 'msiAdmin' }
        'github' { $s.resolver = 'github'; $s.repo = $Opt.repo; $s.assetPattern = $Opt.assetPattern; $s.kind = $Opt.kind }
        'local' {
            $file = (Resolve-Path -LiteralPath $Opt.path).ProviderPath
            $dest = Join-Path $script:Repo "local-packages\$($Opt.id)\portable"
            New-Item -ItemType Directory -Force $dest | Out-Null
            Get-ChildItem $dest -File | Remove-Item -Force
            Copy-Item -LiteralPath $file -Destination $dest -Force
            $name = [IO.Path]::GetFileName($file)
            $s.resolver = 'local'; $s.path = "local-packages/$($Opt.id)/portable/$name"; $s.kind = (Get-PortableKindFromFile $file)
            $s.sha256 = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash.ToLowerInvariant()
            $vi = (Get-Item -LiteralPath $file).VersionInfo
            $s.version = if ($vi.ProductVersion) { $vi.ProductVersion.Trim() } else { (Get-Date -Format 'yyyy.MM.dd') }
        }
        default { throw "Unknown portable source '$Source'" }
    }
    if ($Opt.runFile) { $s.runFile = $Opt.runFile }
    if ($Opt.runArgs) { $s.runArgs = $Opt.runArgs }
    if ($Opt.console) { $s.console = $true }
    if ($Opt.makeDirs) { $s.makeDirs = @($Opt.makeDirs) }
    $s
}

function Get-FreeSpaceGB([string]$Path) {
    $root = [IO.Path]::GetPathRoot((Resolve-Path -LiteralPath (Split-Path $Path -Parent)).ProviderPath)
    [math]::Round(([IO.DriveInfo]::new($root)).AvailableFreeSpace / 1GB, 1)
}
