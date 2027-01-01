#requires -Version 7
<#
.SYNOPSIS
  Builds the Free Toolkit disc (حقيبة البرامج الحرّة): downloads every program from its official
  source through WinGet (SHA256-verified), stages the disc folder and writes a read-only UDF ISO.

.EXAMPLE
  ./build.ps1 -Profile basic                 # small test disc (essentials only)
  ./build.ps1                                # full personal disc
  ./build.ps1 -Edition public                # only redistributable programs on the disc
  ./build.ps1 -Edition online                # a small zip with no programs in it: the window downloads what the user picks
  ./build.ps1 -Update                        # ask WinGet for newer versions, download only what changed
#>
param(
    [ValidateSet('basic', 'student', 'dev', 'design', 'full')][string]$Profile = 'full',
    [ValidateSet('personal', 'public', 'online')][string]$Edition = 'personal',
    [string]$BuildRoot = $(if ($env:FREETOOLKIT_BUILD) { $env:FREETOOLKIT_BUILD } else { 'C:\FreeToolkit-build' }),
    [string]$IsoPath,
    [switch]$Update,
    [switch]$SkipDownload,
    [switch]$SkipIso,
    [switch]$NoDrivers,
    [switch]$DownloadOnly,
    [switch]$ReplaceIso,   # delete the old ISO first when the drive has no room for both
    [string[]]$Only,
    [int]$Throttle = 4
)
$ErrorActionPreference = 'Stop'
if ($Only) { $Only = @($Only -split "," | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
$Repo = $PSScriptRoot
. "$Repo\lib\Build.Helpers.ps1"
# The small edition holds no programs: nothing to download, no manifests to read, no ISO.
$Online = $Edition -eq 'online'
if ($Online) { $SkipDownload = $true; $SkipIso = $true; $NoDrivers = $true }
else { Import-Module powershell-yaml -ErrorAction SilentlyContinue }
if (-not $Online -and -not (Get-Module powershell-yaml)) {
    Install-Module powershell-yaml -Scope CurrentUser -Force -Repository PSGallery
    Import-Module powershell-yaml
}

$stamp = Get-Date -Format 'yyyy-MM'
$suffix = @($(if ($Profile -ne 'full') { $Profile }), $(if ($Edition -ne 'personal') { $Edition })) | Where-Object { $_ }
$isoName = 'FreeToolkit_' + (@($stamp) + $suffix -join '_') + '.iso'
if (-not $IsoPath) { $IsoPath = Join-Path $BuildRoot "out\$isoName" }
$cacheRoot = Join-Path $BuildRoot 'cache'
$discRoot = Join-Path $BuildRoot $(if ($Online) { 'online\FreeToolkit' } else { "disc-$Profile-$Edition" })   # online: the folder name inside the zip
$stateFile = Join-Path $BuildRoot "state\last-build-$Profile-$Edition.json"
foreach ($d in $cacheRoot, (Split-Path $IsoPath), (Split-Path $stateFile)) { New-Item -ItemType Directory -Force $d | Out-Null }
# The disc folder is made of hardlinks to the cache (no second copy), which only NTFS has. Downloading
# (-DownloadOnly, e.g. from the manager on a USB stick formatted exFAT) works anywhere.
if (-not $DownloadOnly -and -not $Online) {
    $fs = (Get-Volume -FilePath $BuildRoot -ErrorAction SilentlyContinue).FileSystem
    if ($fs -and $fs -ne 'NTFS') { throw "The build folder ($BuildRoot) is on a $fs drive; building the disc needs NTFS. Run 'Setup on this PC.cmd' to copy the kit to this PC first." }
}

$catalog = Get-Content -Raw "$Repo\catalog\catalog.json" | ConvertFrom-Json -AsHashtable
$profilePages = $catalog.buildProfiles[$Profile]
$programs = $catalog.programs
foreach ($p in $programs) {
    $p.inProfile = [bool]($p.pages | Where-Object { $profilePages -contains $_ })
    $redist = if ($p.ContainsKey('redistributable_override')) { $p.redistributable_override } else { $p.redistributable }
    $p.wantOnDisc = $p.inProfile -and -not $Online -and ($Edition -eq 'personal' -or $redist)
}
# Smaller profiles still carry what their programs need (e.g. VC++ for CopyQ, the JDK for NetBeans).
foreach ($p in @($programs | Where-Object wantOnDisc)) {
    $deps = @(@($p.requires) + @(Get-ManifestDependencies (Join-Path $cacheRoot "$(Get-SafeName $p.id)\manifest.yaml")) | Where-Object { $_ } | ForEach-Object { if ($depAliases[$_]) { $depAliases[$_] } else { $_ } })
    foreach ($d in $programs | Where-Object { $deps -contains $_.id -and -not $_.wantOnDisc }) {
        $redist = if ($d.ContainsKey('redistributable_override')) { $d.redistributable_override } else { $d.redistributable }
        $d.wantOnDisc = $Edition -eq 'personal' -or $redist
    }
}
$toFetch = @($programs | Where-Object { $_.wantOnDisc -and (-not $Only -or $Only -contains $_.id) })

Write-Host "== Free Toolkit build: profile=$Profile edition=$Edition programs on disc=$($toFetch.Count)/$($programs.Count)" -ForegroundColor Cyan

# ---------------------------------------------------------------- 1. download (official sources)
if (-not $SkipDownload) {
    & winget source update --name winget --disable-interactivity | Out-Null
    $helpers = "$Repo\lib\Build.Helpers.ps1"
    $results = $toFetch | ForEach-Object -ThrottleLimit $Throttle -Parallel {
        $p = $_
        $ErrorActionPreference = 'Stop'
        . $using:helpers
        Import-Module powershell-yaml
        $dir = Join-Path $using:cacheRoot (Get-SafeName $p.id)
        $entryFile = Join-Path $dir 'entry.json'
        $old = if (Test-Path $entryFile) { Get-Content -Raw $entryFile | ConvertFrom-Json -AsHashtable } else { $null }
        $res = [ordered]@{ id = $p.id; name = $p.name; status = 'failed'; version = $null; previous = $old.version; message = $null }
        try {
            if ($p.source.type -eq 'winget') {
                $latest = $null
                if ($old -and (Test-Path (Join-Path $dir $old.file))) {
                    if (-not $using:Update) { $res.status = 'cached'; $res.version = $old.version; return $res }
                    $latest = Get-WingetLatestVersion $p.source.id
                    if ($latest -eq $old.version) { $res.status = 'cached'; $res.version = $old.version; return $res }
                }
                $tmp = Join-Path $using:cacheRoot ('_tmp_' + (Get-SafeName $p.id))
                $dl = Invoke-WingetDownload $p.source.id $tmp
                if (-not $dl.ok) {
                    $tail = ($dl.log -split "`n" | Where-Object { $_.Trim() -and $_ -notmatch '^\s*[-\\|/]\s*$|█|▒' } | Select-Object -Last 3) -join ' / '
                    throw "winget download failed: $tail"
                }
                $m = Get-Content -Raw -LiteralPath $dl.yaml | ConvertFrom-Yaml
                $inst = $m.Installers | Select-Object -First 1
                $install = Get-InstallSpec $m $dl.file
                $entry = [ordered]@{
                    id = $p.id; version = Get-ManifestVersion $dl.yaml; file = [IO.Path]::GetFileName($dl.file)
                    manifestFile = 'manifest.yaml'; install = $install; detect = Get-DetectSpec $m $p.name
                    descriptionEn = $m.ShortDescription; publisher = $m.Publisher; homepage = $(if ($m.PackageUrl) { $m.PackageUrl } else { $m.PublisherUrl })
                    licenseUrl = $m.LicenseUrl; sourceUrl = $inst.InstallerUrl; scope = $inst.Scope; architecture = $inst.Architecture
                    iconUrl = ($m.Icons | Where-Object { $_.IconFileType -in 'png', 'ico' } | Select-Object -First 1).IconUrl
                }
            } elseif ($p.source.type -eq 'local') {
                # Added with tools/add-program.ps1 from a setup file on the builder PC.
                $srcFile = Join-Path $using:Repo ($p.source.path -replace '/', '\')
                if (-not (Test-Path -LiteralPath $srcFile)) { throw "Local file missing: $($p.source.path)" }
                if ($old -and $old.sha256 -eq $p.source.sha256 -and (Test-Path (Join-Path $dir $old.file))) {
                    $res.status = 'cached'; $res.version = $old.version; return $res
                }
                $tmp = Join-Path $using:cacheRoot ('_tmp_' + (Get-SafeName $p.id))
                if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
                New-Item -ItemType Directory $tmp | Out-Null
                Copy-Item -LiteralPath $srcFile -Destination $tmp
                $fileName = [IO.Path]::GetFileName($srcFile)
                $install = [ordered]@{ type = $p.source.installerType; args = $p.source.args; nestedType = $null; nestedFiles = @(); successCodes = @(0, 3010, 1641); alreadyInstalledCodes = @(1638) }
                $entry = [ordered]@{
                    id = $p.id; version = $(if ($p.specVersion) { $p.specVersion } else { (Get-Date -Format 'yyyy.MM.dd') }); file = $fileName; manifestFile = $null
                    install = $install; detect = [ordered]@{ displayNames = @($p.name); productCodes = @() }
                    descriptionEn = $p.description.en; publisher = $p.source.signer; homepage = $null; licenseUrl = $null; sourceUrl = 'local'
                }
                $dl = @{ file = (Join-Path $tmp $fileName); yaml = $null }
            } else {
                $r = Resolve-DirectSource $p.source
                if (-not $r) { $res.status = 'manual'; $res.message = $p.source.reason; return $res }
                if ($old -and $r.version -and $old.version -eq $r.version -and (Test-Path (Join-Path $dir $old.file))) {
                    $res.status = 'cached'; $res.version = $old.version; return $res
                }
                $tmp = Join-Path $using:cacheRoot ('_tmp_' + (Get-SafeName $p.id))
                if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
                New-Item -ItemType Directory $tmp | Out-Null
                $target = Join-Path $tmp $r.fileName
                $hdr = @{ 'User-Agent' = 'Mozilla/5.0 FreeToolkit-Builder'; 'Referer' = $p.source.url }
                Invoke-WebRequest $r.url -OutFile $target -Headers $hdr -MaximumRedirection 10
                if ($r.sha256 -and (Get-FileHash -LiteralPath $target).Hash.ToLowerInvariant() -ne $r.sha256) {
                    throw "SHA256 mismatch with the hash GitHub publishes for $($r.fileName)"
                }
                $type = if ($p.source.installerType -and $p.source.installerType -ne 'auto') { $p.source.installerType } else { Get-InstallerTypeFromFile $target }
                $ver = $r.version
                if (-not $ver) { $vi = (Get-Item $target).VersionInfo; $ver = if ($vi.ProductVersion) { $vi.ProductVersion.Trim() } else { (Get-Date -Format 'yyyy.MM.dd') } }
                $silentArgs = if ($p.source.args) { $p.source.args } elseif ($script:DefaultSilent.ContainsKey($type)) { $script:DefaultSilent[$type] } else { $null }
                $install = [ordered]@{ type = $type; args = $silentArgs; nestedType = $p.source.nestedType; nestedFiles = @($p.source.nestedFiles); successCodes = @(0, 3010, 1641); alreadyInstalledCodes = @(1638) }
                if (-not $silentArgs -and $type -notin 'zip', 'portable', 'msix') { $install.warning = 'No known silent switch' }
                $entry = [ordered]@{
                    id = $p.id; version = $ver; file = $r.fileName; manifestFile = $null; install = $install
                    detect = [ordered]@{ displayNames = @($p.name); productCodes = @() }
                    descriptionEn = $null; publisher = $null; homepage = $p.source.url; licenseUrl = $null; sourceUrl = $r.url
                }
                $dl = @{ file = $target; yaml = $null }
            }

            # Verify and describe the file.
            $entry.sha256 = (Get-FileHash -LiteralPath $dl.file -Algorithm SHA256).Hash.ToLowerInvariant()
            if ($p.source.type -eq 'winget' -and $inst.InstallerSha256 -and $entry.sha256 -ne $inst.InstallerSha256.ToLowerInvariant()) {
                throw "SHA256 mismatch: manifest $($inst.InstallerSha256) file $($entry.sha256)"
            }
            $entry.size = (Get-Item -LiteralPath $dl.file).Length
            $entry.signature = Get-FileSignatureInfo $dl.file
            $entry.downloadedAt = (Get-Date).ToString('s')

            # Icon: WinGet's icon CDN when the manifest has one, otherwise the installer's own icon.
            $iconFile = $null
            if ($entry.iconUrl) {
                try {
                    $iconFile = 'icon' + [IO.Path]::GetExtension(([Uri]$entry.iconUrl).AbsolutePath)
                    Invoke-WebRequest $entry.iconUrl -OutFile (Join-Path $tmp $iconFile)
                } catch { $iconFile = $null }
            }
            if (-not $iconFile -and $dl.file -like '*.exe') {
                try {
                    Add-Type -AssemblyName System.Drawing
                    $ico = [System.Drawing.Icon]::ExtractAssociatedIcon($dl.file)
                    $bmp = $ico.ToBitmap(); $bmp.Save((Join-Path $tmp 'icon.png'), [System.Drawing.Imaging.ImageFormat]::Png)
                    $bmp.Dispose(); $ico.Dispose(); $iconFile = 'icon.png'
                } catch { $iconFile = $null }
            }
            $entry.iconFile = $iconFile

            # Official files a setup uses when they sit next to it (Bitwarden's web installer takes a local .nsis.7z
            # instead of downloading it), so the disc installs offline. Same version as the installer, hash-checked.
            if ($p.extraFiles) {
                $entry.extraFiles = @(foreach ($x in $p.extraFiles) {
                        $r = Resolve-DirectSource $x
                        if ($r.version -ne $entry.version) { throw "Extra file $($r.fileName) is version $($r.version) but the installer is $($entry.version)" }
                        $xf = Join-Path $tmp $r.fileName
                        Invoke-WebRequest $r.url -OutFile $xf -Headers @{ 'User-Agent' = 'FreeToolkit-Builder' } -MaximumRedirection 10
                        $xh = (Get-FileHash -LiteralPath $xf -Algorithm SHA256).Hash.ToLowerInvariant()
                        if ($r.sha256 -and $xh -ne $r.sha256) { throw "SHA256 mismatch for $($r.fileName): published $($r.sha256) file $xh" }
                        [ordered]@{ file = $r.fileName; sha256 = $xh }
                    })
            }
            if ($dl.yaml) { Move-Item -LiteralPath $dl.yaml -Destination (Join-Path $tmp 'manifest.yaml') -Force }
            $entry | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $tmp 'entry.json') -Encoding utf8NoBOM
            if (Test-Path $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
            Move-Item -LiteralPath $tmp -Destination $dir
            $res.status = if ($old) { 'updated' } else { 'downloaded' }
            $res.version = $entry.version
            if ($install.warning) { $res.message = $install.warning }
        } catch {
            $res.status = 'failed'; $res.message = "$($_.Exception.Message)".Trim()
        }
        $res
    } | ForEach-Object {
        $c = switch ($_.status) { 'failed' { 'Red' } 'manual' { 'Yellow' } 'cached' { 'DarkGray' } default { 'Green' } }
        Write-Host ("  [{0,-10}] {1} {2} {3}" -f $_.status, $_.id, $_.version, $_.message) -ForegroundColor $c
        $_
    }
} else { $results = @() }
# ---------------------------------------------------------------- 1b. official portable builds ("run without installing")
# For programs whose setup cannot simply be unpacked: the publisher's own portable zip / 7z, verified against the
# SHA-256 the publisher (or GitHub) publishes. Kept in <cache>\_portable\<id>. MSI setups need nothing here (msiAdmin).
$portableRoot = Join-Path $cacheRoot '_portable'
$results = @($results)   # one program (-Only) gives a single result, not a list
if (-not $SkipDownload) {
    $helpers = "$Repo\lib\Build.Helpers.ps1"
    $results += @($toFetch | Where-Object { $_.portable -and $_.portable.resolver -and $_.portable.resolver -ne 'msiAdmin' } | ForEach-Object -ThrottleLimit $Throttle -Parallel {
            $p = $_
            $ErrorActionPreference = 'Stop'
            . $using:helpers
            $dir = Join-Path $using:portableRoot (Get-SafeName $p.id)
            $ef = Join-Path $dir 'portable.json'
            $old = if (Test-Path $ef) { Get-Content -Raw $ef | ConvertFrom-Json -AsHashtable } else { $null }
            $res = [ordered]@{ id = "$($p.id) (portable)"; name = $p.name; status = 'failed'; version = $null; previous = $old.version; message = $null }
            try {
                if ($old -and -not $using:Update -and (Test-Path (Join-Path $dir $old.file))) { $res.status = 'cached'; $res.version = $old.version; return $res }
                $r = if ($p.portable.resolver -eq 'local') {
                    # Added from a file on this PC (tools/add-program.ps1): its hash was recorded when it was added.
                    $lf = Join-Path $using:Repo ($p.portable.path -replace '/', '\')
                    if (-not (Test-Path -LiteralPath $lf)) { throw "Local portable file missing: $($p.portable.path)" }
                    @{ local = $lf; version = $p.portable.version; fileName = [IO.Path]::GetFileName($lf); sha256 = $p.portable.sha256 }
                } else { Resolve-DirectSource $p.portable }
                if ($old -and $r.version -and $old.version -eq $r.version -and $old.sha256 -eq $(if ($r.local) { $r.sha256 } else { $old.sha256 }) -and (Test-Path (Join-Path $dir $old.file))) { $res.status = 'cached'; $res.version = $old.version; return $res }
                if (-not $r.sha256) { throw "No published SHA-256 for $($r.fileName): not shipping an unverified portable build" }
                $tmp = Join-Path $using:portableRoot ('_tmp_' + (Get-SafeName $p.id))
                if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
                New-Item -ItemType Directory -Force $tmp | Out-Null
                $target = Join-Path $tmp $r.fileName
                if ($r.local) { Copy-Item -LiteralPath $r.local -Destination $target }
                else { Invoke-WebRequest $r.url -OutFile $target -Headers @{ 'User-Agent' = 'Mozilla/5.0 FreeToolkit-Builder' } -MaximumRedirection 10 }
                $hash = (Get-FileHash -LiteralPath $target -Algorithm SHA256).Hash.ToLowerInvariant()
                if ($hash -ne $r.sha256) { throw "SHA256 mismatch for $($r.fileName): published $($r.sha256) file $hash" }
                [ordered]@{ version = $(if ($r.version) { $r.version } else { (Get-Date -Format 'yyyy.MM.dd') }); file = $r.fileName; sha256 = $hash
                    size = (Get-Item -LiteralPath $target).Length; sourceUrl = $r.url; downloadedAt = (Get-Date).ToString('s')
                } | ConvertTo-Json | Set-Content (Join-Path $tmp 'portable.json') -Encoding utf8NoBOM
                if (Test-Path $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
                Move-Item -LiteralPath $tmp -Destination $dir
                $res.status = if ($old) { 'updated' } else { 'downloaded' }; $res.version = $r.version
            } catch { $res.status = 'failed'; $res.message = "$($_.Exception.Message)".Trim() }
            $res
        } | ForEach-Object {
            $c = switch ($_.status) { 'failed' { 'Red' } 'cached' { 'DarkGray' } default { 'Green' } }
            Write-Host ("  [{0,-10}] {1} {2} {3}" -f $_.status, $_.id, $_.version, $_.message) -ForegroundColor $c
            $_
        })
}
if (-not $Online) { $results | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $BuildRoot "state\last-download-$Profile.json") -Encoding utf8NoBOM }
if ($DownloadOnly) { Write-Host "== Download only: $(@($results | Where-Object status -eq 'failed').Count) failed"; return }

# ---------------------------------------------------------------- 2. stage the disc folder
Write-Host "== Staging $discRoot" -ForegroundColor Cyan
if (Test-Path $discRoot) { Remove-Item -LiteralPath $discRoot -Recurse -Force }
New-Item -ItemType Directory -Force "$discRoot\packages", "$discRoot\app\icons", "$discRoot\docs", "$discRoot\tools" | Out-Null

# Prerequisites built once: icon and launcher.
if (-not (Test-Path "$Repo\app\icon.ico")) { & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$Repo\tools\make-icon.ps1" | Out-Host }
if (-not $Online -and (-not (Test-Path "$Repo\launcher\bin\Start.exe") -or (Get-Item "$Repo\launcher\Start.cs").LastWriteTime -gt (Get-Item "$Repo\launcher\bin\Start.exe").LastWriteTime)) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$Repo\launcher\build-launcher.ps1" | Out-Host
}

if (-not $Online) {
    Copy-Item "$Repo\launcher\bin\Start.exe" $discRoot
    Copy-Item "$Repo\app\icon.ico" $discRoot
}
# The small edition starts with Start.cmd only: an unsigned exe from the internet is what antivirus programs stop first.
Copy-Item "$Repo\disc-static\*" $discRoot -Recurse -Force -Exclude $(if ($Online) { 'autorun.inf' })
Get-ChildItem "$Repo\app" -Exclude icons | Copy-Item -Destination "$discRoot\app" -Recurse -Force
Copy-Item "$Repo\LICENSE" "$discRoot\app\LICENSE.txt"   # its text must go with every copy of this code

# Offline network + sound drivers (SDIO + driver packs from tools/fetch-drivers.ps1), unless -NoDrivers.
# Never on a public disc: the packs hold the hardware makers' drivers, and nothing says they may be passed on.
$discDrivers = $null
$drvSrc = Join-Path $BuildRoot 'drivers-sdio\SDIO'
if (-not $NoDrivers -and $Edition -eq 'personal' -and (Test-Path $drvSrc)) {
    foreach ($f in Get-ChildItem $drvSrc -Recurse -File) {
        $dst = Join-Path "$discRoot\drivers\SDIO" $f.FullName.Substring($drvSrc.Length + 1)
        New-Item -ItemType Directory -Force (Split-Path $dst -Parent) | Out-Null
        New-Item -ItemType HardLink -Path $dst -Target $f.FullName | Out-Null
    }
    $info = Get-Content -Raw (Join-Path $BuildRoot 'drivers-sdio\drivers.json') | ConvertFrom-Json -AsHashtable
    $discDrivers = [ordered]@{ folder = 'drivers/SDIO'; app64 = "drivers/SDIO/$($info.app)"; app32 = "drivers/SDIO/$($info.app -replace '_x64_', '_')"
        packs = $info.packs; sizeGB = $info.sizeGB; fetched = $info.fetched }
    Write-Host "   drivers: $($info.packs.Count) network/sound packs ($($info.sizeGB) GB)"
}

function Get-SevenZr {
    # 7zr.exe from 7-Zip's GitHub releases (hash checked), for portable builds published as .7z. Staged once.
    if ($script:SevenZr) { return $script:SevenZr }
    $d = Join-Path $cacheRoot '_tools\7zr'; $info = Join-Path $d '7zr.json'
    if (-not (Test-Path $info)) {
        $r = Resolve-DirectSource ([pscustomobject]@{ resolver = 'github'; repo = 'ip7z/7zip'; assetPattern = '^7zr\.exe$' })
        New-Item -ItemType Directory -Force $d | Out-Null
        Invoke-WebRequest $r.url -OutFile "$d\7zr.exe" -Headers @{ 'User-Agent' = 'FreeToolkit-Builder' }
        $hash = (Get-FileHash "$d\7zr.exe").Hash.ToLowerInvariant()
        if ($hash -ne $r.sha256) { throw "7zr.exe SHA256 mismatch: published $($r.sha256) file $hash" }
        @{ version = $r.version; sha256 = $hash } | ConvertTo-Json | Set-Content $info -Encoding utf8NoBOM
    }
    New-Item -ItemType Directory -Force "$discRoot\app\bin" | Out-Null
    if (-not (Test-Path "$discRoot\app\bin\7zr.exe")) { New-Item -ItemType HardLink -Path "$discRoot\app\bin\7zr.exe" -Target "$d\7zr.exe" | Out-Null }
    $script:SevenZr = [ordered]@{ file = 'app/bin/7zr.exe'; sha256 = (Get-Content -Raw $info | ConvertFrom-Json).sha256 }
    return $script:SevenZr
}

$catalogIds = @($programs | ForEach-Object { $_.id })
$tips = if (Test-Path "$Repo\catalog\tips.json") { Get-Content -Raw "$Repo\catalog\tips.json" | ConvertFrom-Json -AsHashtable } else { @{} }
$discPrograms = [System.Collections.Generic.List[object]]::new()
$missing = [System.Collections.Generic.List[object]]::new()
foreach ($p in $programs) {
    $safe = Get-SafeName $p.id
    $dir = Join-Path $cacheRoot $safe
    $entryFile = Join-Path $dir 'entry.json'
    # The small edition does not depend on what this PC has downloaded, and shows no versions: they would be old within days.
    $e = if (-not $Online -and (Test-Path $entryFile)) { Get-Content -Raw $entryFile | ConvertFrom-Json -AsHashtable } else { $null }
    $onDisc = $p.wantOnDisc -and $e -and (Test-Path (Join-Path $dir $e.file))
    if ($p.wantOnDisc -and -not $onDisc) { $missing.Add($p) }

    $dp = [ordered]@{
        id = $p.id; safeId = $safe; name = $p.name
        description = @{ ar = $p.description.ar; en = $(if ($p.description.en) { $p.description.en } elseif ($e -and $e.descriptionEn) { $e.descriptionEn } elseif ($tips[$p.id]) { @($tips[$p.id].en)[0] } else { $null }) }
        license = $p.license; licenseType = $p.licenseType; pages = $p.pages; order = $p.order
        source = $p.source; suggested = $p.suggested
        version = $(if ($e) { $e.version } elseif (-not $Online) { $p.specVersion }); onDisc = [bool]$onDisc
        homepage = $(if ($e) { $e.homepage } else { $p.source.url }); licenseUrl = $e.licenseUrl; notes = $p.notes
        tip = $tips[$p.id]   # hover card: what it is / what it's good for (catalog/tips.json)
    }
    # What the catalog sets by hand, apart from the rest: the window adds it to a fresh recipe when it saves the program to a USB stick.
    $hand = [ordered]@{}
    foreach ($k in 'install', 'detect', 'requires') { if ($p[$k]) { $hand[$k] = $p[$k] } }
    if ($p.portable -and $p.portable.resolver -eq 'msiAdmin') { $hand.portable = [ordered]@{ kind = 'msiAdmin'; runFile = $p.portable.runFile; runArgs = $p.portable.runArgs; console = [bool]$p.portable.console; makeDirs = @($p.portable.makeDirs | Where-Object { $_ }); markerFiles = @($p.portable.markerFiles | Where-Object { $_ }) } }
    if ($hand.Count) { $dp.handSet = $hand }
    if ($e) {
        $dp.install = $e.install; $dp.detect = $e.detect; $dp.size = $e.size; $dp.publisher = $e.publisher
        if ($p.install) {
            foreach ($k in $p.install.Keys) { $dp.install[$k] = $p.install[$k] }   # hand-tuned overrides win
            if ($p.install.args) { $dp.install.Remove('warning') }
        }
        if ($p.detect) { $dp.detect = $p.detect }
        if ($dp.install.type -eq 'msix' -and (Test-Path (Join-Path $dir $e.file))) {
            $pkgName = Get-MsixIdentityName (Join-Path $dir $e.file)
            if ($pkgName) { $dp.detect['packageNames'] = @($pkgName) }
        }
        # Programs this one needs installed first: WinGet dependencies that are in the catalog, plus hand-set ones.
        $need = @(@($p.requires) + @(if ($e.manifestFile) { Get-ManifestDependencies (Join-Path $dir $e.manifestFile) }) |
                Where-Object { $_ } | ForEach-Object { if ($depAliases[$_]) { $depAliases[$_] } else { $_ } } |
                Where-Object { $_ -and $_ -ne $p.id } | Select-Object -Unique)
        $req = @($need | Where-Object { $catalogIds -contains $_ })
        foreach ($x in $need) { if ($catalogIds -notcontains $x) { Write-Warning "$($p.id) needs $x, which is not in the catalog: without internet it may not work" } }
        if ($req) { $dp.requires = $req }
        if (-not (Test-Path "$Repo\catalog\icons\$safe.png") -and $e.iconFile -and (Test-Path (Join-Path $dir $e.iconFile))) {
            $iconName = "$safe.png"
            if (ConvertTo-IconPng (Join-Path $dir $e.iconFile) "$discRoot\app\icons\$iconName") { $dp.icon = "app/icons/$iconName" }
        }
    } else {
        # Not downloaded: the window still needs the hand-set details (main file, no shortcut) to install it online.
        if ($p.install) { $dp.install = [ordered]@{}; foreach ($k in $p.install.Keys) { $dp.install[$k] = $p.install[$k] } }
        $dp.detect = if ($p.detect) { $p.detect } else { [ordered]@{ displayNames = @($p.name); productCodes = @() } }
        $req = @(@($p.requires) | Where-Object { $_ } | ForEach-Object { if ($depAliases[$_]) { $depAliases[$_] } else { $_ } } | Where-Object { $_ -ne $p.id -and $catalogIds -contains $_ } | Select-Object -Unique)
        if ($req) { $dp.requires = $req }
    }
    # The program's own logo, kept in the repository so that every edition shows it. Without one, the icon of the setup file is used (above).
    if (Test-Path "$Repo\catalog\icons\$safe.png") {
        Copy-Item "$Repo\catalog\icons\$safe.png" "$discRoot\app\icons"; $dp.icon = "app/icons/$safe.png"
    }
    if ($onDisc) {
        $pkgDir = New-Item -ItemType Directory -Force "$discRoot\packages\$safe"
        New-Item -ItemType HardLink -Path (Join-Path $pkgDir $e.file) -Target (Join-Path $dir $e.file) | Out-Null
        if ($e.manifestFile -and (Test-Path (Join-Path $dir $e.manifestFile))) {
            New-Item -ItemType HardLink -Path (Join-Path $pkgDir 'manifest.yaml') -Target (Join-Path $dir $e.manifestFile) | Out-Null
        }
        $dp.file = "packages/$safe/$($e.file)"; $dp.sha256 = $e.sha256; $dp.signature = $e.signature
        if ($e.extraFiles) {
            $dp.install.extraFiles = @(foreach ($x in $e.extraFiles) {
                    New-Item -ItemType HardLink -Path (Join-Path $pkgDir $x.file) -Target (Join-Path $dir $x.file) | Out-Null
                    [ordered]@{ file = "packages/$safe/$($x.file)"; sha256 = $x.sha256 }
                })
        }
        if ($dp.install.type -eq 'msix') {
            # Frameworks the app needs (VCLibs, UI.Xaml) go next to it: a fresh or offline Windows may not have them.
            $info = Get-MsixInfo (Join-Path $dir $e.file)
            $arch = if ($info.arch -eq 'x86') { 'x86' } else { 'x64' }
            $fw = @(foreach ($n in $info.frameworks) { Get-MsixFrameworkFiles $n $arch (Join-Path $cacheRoot '_frameworks') })
            if ($fw) {
                $fwDir = New-Item -ItemType Directory -Force (Join-Path $pkgDir 'frameworks')
                $dp.install.frameworks = @(foreach ($f in $fw) {
                        New-Item -ItemType HardLink -Path (Join-Path $fwDir $f.Name) -Target $f.FullName | Out-Null
                        [ordered]@{ file = "packages/$safe/frameworks/$($f.Name)"; sha256 = (Get-FileHash -LiteralPath $f.FullName).Hash.ToLowerInvariant() }
                    })
            }
        }
    }
    # "Run without installing": how the disc gets a portable copy of this program (see Get-FtRunSpec in Engine.ps1).
    if ($onDisc -and $p.portable) {
        $pp = $p.portable
        $run = [ordered]@{ kind = $null; runFile = $pp.runFile; runArgs = $pp.runArgs; console = [bool]$pp.console
            makeDirs = @($pp.makeDirs | Where-Object { $_ }); markerFiles = @($pp.markerFiles | Where-Object { $_ }) }
        if ($pp.resolver -eq 'msiAdmin') {
            if ($dp.install.type -in 'msi', 'wix') { $run.kind = 'msiAdmin'; $dp.portable = $run }
            else { Write-Warning "$($p.id): msiAdmin needs an MSI setup, this one is $($dp.install.type)" }
        } else {
            $pdir = Join-Path $portableRoot $safe
            $pe = if (Test-Path "$pdir\portable.json") { Get-Content -Raw "$pdir\portable.json" | ConvertFrom-Json -AsHashtable } else { $null }
            if ($pe -and (Test-Path (Join-Path $pdir $pe.file))) {
                $ppDir = New-Item -ItemType Directory -Force "$discRoot\packages\$safe\portable"
                New-Item -ItemType HardLink -Path (Join-Path $ppDir $pe.file) -Target (Join-Path $pdir $pe.file) | Out-Null
                $run.kind = $pp.kind; $run.file = "packages/$safe/portable/$($pe.file)"; $run.sha256 = $pe.sha256; $run.version = $pe.version; $run.size = $pe.size
                if ($pp.kind -eq '7z') { $run.extractor = Get-SevenZr }
                $dp.portable = $run
            } else { Write-Warning "$($p.id): portable build not downloaded" }
        }
    }
    $discPrograms.Add($dp)
}

$discCatalog = [ordered]@{
    schema = 1; name = $catalog.name; built = (Get-Date).ToString('s'); release = $stamp
    profile = $Profile; edition = $Edition; medium = $(if ($Online) { 'online' } else { 'disc' })   # where the window runs from
    pages = $catalog.pages; profiles = $catalog.profiles
    alternatives = (Get-Content -Raw "$Repo\catalog\alternatives.json" | ConvertFrom-Json -AsHashtable)
    extensions = (Get-Content -Raw "$Repo\catalog\extensions.json" | ConvertFrom-Json -AsHashtable)
    programs = $discPrograms
    drivers = $discDrivers
}
$discCatalog | ConvertTo-Json -Depth 12 | Set-Content "$discRoot\catalog.json" -Encoding utf8NoBOM

if ($Online) {
    Remove-Item "$discRoot\packages" -Recurse
    & "$Repo\tools\make-docs.ps1" -Catalog "$discRoot\catalog.json" -Out "$discRoot\docs\اقرأني.html"
    $zip = Join-Path $BuildRoot ('out\' + ($isoName -replace '\.iso$', '.zip'))
    if (Test-Path $zip) { Remove-Item -LiteralPath $zip }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::CreateFromDirectory($discRoot, $zip, 'Optimal', $true)
    Write-Host ("== Done. {0}  {1:0.0} MB`n   SHA256 {2}" -f $zip, ((Get-Item $zip).Length / 1MB), (Get-FileHash $zip).Hash.ToLowerInvariant()) -ForegroundColor Green
    return
}

# ---------------------------------------------------------------- 3. changelog, docs, checksums
$prevState = if (Test-Path $stateFile) { Get-Content -Raw $stateFile | ConvertFrom-Json -AsHashtable } else { @{} }
$changes = foreach ($dp in $discPrograms | Where-Object onDisc) {
    $prev = $prevState[$dp.id]
    $spec = ($programs | Where-Object id -eq $dp.id).specVersion
    if ($prev -and $prev -ne $dp.version) { "- **$($dp.name)**: $prev ← $($dp.version)" }
    elseif (-not $prev -and $spec -and $spec -ne $dp.version) { "- **$($dp.name)**: $($dp.version) (كانت القائمة $spec، واعتُمد الأحدث من WinGet)" }
    elseif (-not $prev -and $prevState.Count -gt 0) { "- **$($dp.name)**: جديد $($dp.version)" }
}
$changelog = Join-Path $BuildRoot "state\CHANGELOG-$Profile-$Edition.md"   # versions on this disc; the repository stays unchanged
$head = "## $((Get-Date).ToString('yyyy-MM-dd HH:mm')) — $isoName`n`n" + $(if ($changes) { ($changes -join "`n") } else { '- لا توجد تغييرات في الإصدارات.' }) + "`n`n"
$oldLog = if (Test-Path $changelog) { (Get-Content -Raw $changelog) -replace '^# .*\r?\n\r?\n', '' } else { '' }
Set-Content $changelog ("# سجل التغييرات — حقيبة البرامج الحرّة`n`n" + $head + $oldLog) -Encoding utf8NoBOM
Copy-Item $changelog "$discRoot\CHANGELOG.md"

& "$Repo\tools\make-docs.ps1" -Catalog "$discRoot\catalog.json" -Out "$discRoot\docs\اقرأني.html"

Write-Host '== SHA256SUMS' -ForegroundColor Cyan
$sumLines = Get-ChildItem -LiteralPath $discRoot -Recurse -File | Where-Object Name -ne 'SHA256SUMS.txt' | ForEach-Object -ThrottleLimit 6 -Parallel {
    $rel = $_.FullName.Substring(($using:discRoot).Length + 1).Replace('\', '/')
    "$((Get-FileHash -LiteralPath $_.FullName -Algorithm SHA256).Hash.ToLowerInvariant())  $rel"
} | Sort-Object { $_.Substring(66) }
# Cross-check every package against the hash recorded at download time (WinGet manifest / official file).
# A mismatch here means a bad read on this PC: re-read up to twice, then stop rather than ship wrong sums.
$known = @{}; foreach ($dp in $discPrograms | Where-Object onDisc) {
    $known[$dp.file] = $dp.sha256
    foreach ($x in @($dp.install.extraFiles) + @($dp.install.frameworks) + @($dp.portable) + @($dp.portable.extractor)) { if ($x -and $x.file) { $known[$x.file] = $x.sha256 } }
}
$sumLines = foreach ($line in $sumLines) {
    $rel = $line.Substring(66)
    if ($known.ContainsKey($rel) -and $line.Substring(0, 64) -ne $known[$rel]) {
        $full = Join-Path $discRoot ($rel -replace '/', '\')
        $again = $null
        foreach ($try in 1..2) { $again = (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash.ToLowerInvariant(); if ($again -eq $known[$rel]) { break } }
        if ($again -ne $known[$rel]) { throw "Hash of $rel does not match its official hash after 3 reads — check the disk" }
        Write-Warning "Re-read fixed a bad hash for $rel"
        $line = "$again  $rel"
    }
    $line
}
[IO.File]::WriteAllLines("$discRoot\SHA256SUMS.txt", [string[]]$sumLines, [Text.UTF8Encoding]::new($false))

# ---------------------------------------------------------------- 4. ISO
$isoBytes = 0
if (-not $SkipIso) {
    $need = (Get-ChildItem -LiteralPath $discRoot -Recurse -File | Measure-Object Length -Sum).Sum
    $free = (Get-PSDrive ($IsoPath.Substring(0, 1))).Free
    # -ReplaceIso: the drive cannot hold the old and the new ISO together; the old one is deleted first
    # (it can always be rebuilt from the cache).
    if ($ReplaceIso -and (Test-Path $IsoPath) -and $free -lt $need * 1.05) {
        if ((Get-DiskImage -ImagePath $IsoPath -ErrorAction SilentlyContinue).Attached) { throw "The old ISO is mounted: eject it first ($IsoPath)" }
        $free += (Get-Item $IsoPath).Length
        Remove-Item -LiteralPath $IsoPath -Force
        Write-Host "Deleted the old ISO to make room (-ReplaceIso)"
    }
    if ($free -lt $need * 1.05) { throw "Not enough space for the ISO: need $([Math]::Round($need/1GB,1)) GB, free $([Math]::Round($free/1GB,1)) GB" }
    if (Test-Path $IsoPath) {
        $keep = $IsoPath -replace '\.iso$', ".previous-$((Get-Item $IsoPath).LastWriteTime.ToString('yyyyMMdd-HHmm')).iso"
        Move-Item $IsoPath $keep
        Write-Host "Kept previous ISO as $keep"
    }
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$Repo\lib\New-IsoFile.ps1" -Source $discRoot -Path $IsoPath -Label 'FreeToolkit' | Out-Host
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $IsoPath)) { throw 'ISO creation failed' }
    $isoBytes = (Get-Item $IsoPath).Length

    # Mount the finished ISO and check every file against SHA256SUMS, exactly like a user would.
    Write-Host '== Verifying the ISO' -ForegroundColor Cyan
    $img = Mount-DiskImage -ImagePath $IsoPath -PassThru
    try {
        $dl = ($img | Get-Volume).DriveLetter
        $bad = [IO.File]::ReadAllLines("${dl}:\SHA256SUMS.txt") | ForEach-Object -ThrottleLimit 4 -Parallel {
            $f = "$($using:dl):\$($_.Substring(66) -replace '/', '\')"
            $ok = $false
            foreach ($try in 1..2) { if ((Test-Path -LiteralPath $f) -and (Get-FileHash -LiteralPath $f).Hash.ToLowerInvariant() -eq $_.Substring(0, 64)) { $ok = $true; break } }
            if (-not $ok) { $_.Substring(66) }
        }
    } finally { Dismount-DiskImage -ImagePath $IsoPath | Out-Null }
    if ($bad) { throw "ISO verification failed for: $($bad -join ', ')" }
    $isoVerified = $true
    Write-Host '   all files match SHA256SUMS' -ForegroundColor Green
}

# ---------------------------------------------------------------- 5. state + build report
$state = @{}; foreach ($dp in $discPrograms | Where-Object onDisc) { $state[$dp.id] = $dp.version }
$state | ConvertTo-Json | Set-Content $stateFile -Encoding utf8NoBOM

$onDisc = @($discPrograms | Where-Object onDisc)
$failed = @($results | Where-Object status -eq 'failed')
$manual = @($programs | Where-Object { $_.source.resolver -eq 'manual' })
$warn = @($onDisc | Where-Object { $_.install.warning })
$unsigned = @($onDisc | Where-Object { $_.signature.status -ne 'Valid' -and $_.file -notmatch '\.(zip|msix|msixbundle|appx|appxbundle)$' })
$report = @"
# تقرير البناء — $isoName

- **التاريخ:** $((Get-Date).ToString('yyyy-MM-dd HH:mm'))
- **الملف التعريفي:** $Profile · **النسخة:** $Edition
- **ملف ISO:** ``$IsoPath`` — $([Math]::Round($isoBytes / 1GB, 2)) GB
- **فحص ملف ISO بعد البناء:** $(if ($isoVerified) { 'رُكِّبت الأسطوانة وتُحقِّق من جميع الملفات ببصمة SHA256 ✓' } else { 'لم يُجرَ' })
- **البرامج على الأسطوانة:** $($onDisc.Count) من $($programs.Count) (يظهر الباقي في الواجهة بعلامة «يُنزَّل عند التثبيت»)
- **نُزِّل/حُدِّث في هذا البناء:** $(if ($SkipDownload) { '(جرى التنزيل في خطوة منفصلة، والملفات من ذاكرة التخزين المؤقت)' } else { '' }) $(@($results | Where-Object status -in 'downloaded','updated').Count) · **من الكاش:** $(@($results | Where-Object status -eq 'cached').Count) · **فشل:** $($failed.Count)

## البرامج التي فشل تنزيلها (تُنزَّل عند التثبيت)
$(if ($failed) { ($failed | ForEach-Object { "- **$($_.name)** (``$($_.id)``): $($_.message)" }) -join "`n" } else { '- لا يوجد.' })

## برامج يجب تنزيلها يدويًا من موقعها
$(($manual | ForEach-Object { "- **$($_.name)**: $($_.source.reason) — $($_.source.url)" }) -join "`n")

## تحذيرات التثبيت الصامت
$(if ($warn) { ($warn | ForEach-Object { "- **$($_.name)** ($($_.install.type)): $($_.install.warning)" }) -join "`n" } else { '- لا يوجد.' })

## ملفات بلا توقيع Authenticode صالح (يُتحقَّق منها ببصمة SHA256 فقط)
$(if ($unsigned) { ($unsigned | ForEach-Object { "- $($_.name): $($_.signature.status)" }) -join "`n" } else { '- لا يوجد.' })
"@
$reportPath = Join-Path (Split-Path $IsoPath) ([IO.Path]::GetFileNameWithoutExtension($IsoPath) + '.build-report.md')
Set-Content $reportPath $report -Encoding utf8NoBOM
Write-Host "== Done. ISO: $IsoPath  Report: $reportPath" -ForegroundColor Green
# A failed download does not stop the build: say so at the end too, where it is seen.
$left = @($missing | Where-Object { $_.source.resolver -ne 'manual' })
if ($left) {
    Write-Host "== Not on this disc, because the download failed: $(@($left | ForEach-Object { $_.name }) -join ', ')" -ForegroundColor Yellow
    Write-Host '   Run the same command again: only what is missing is downloaded.' -ForegroundColor Yellow
}
