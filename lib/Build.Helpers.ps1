# Shared helpers for build.ps1 and tools/add-program.ps1 (PowerShell 7, builder machine only).

# WinGet writes UTF-8. Without this PowerShell reads it with the console's old code page, and characters such as “ ” © arrive broken.
try { [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false) } catch { }   # no console: nothing to set

$script:DefaultSilent = @{
    inno     = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-'
    nullsoft = '/S'
    msi      = '/qn /norestart'
    wix      = '/qn /norestart'
    burn     = '/quiet /norestart'
}

function Get-SafeName([string]$s) { ($s -replace '[^A-Za-z0-9._+-]', '_') }

function ConvertTo-IconPng([string]$Source, [string]$Dest, [int]$Size = 64) {
    # Normalizes a program icon (.ico or .png) to a 64px PNG for the cards.
    try {
        Add-Type -AssemblyName System.Drawing
        if ($Source -like '*.ico') {
            $ico = [System.Drawing.Icon]::new($Source, $Size, $Size)
            $img = $ico.ToBitmap(); $ico.Dispose()
        } else { $img = [System.Drawing.Image]::FromFile($Source) }
        $bmp = [System.Drawing.Bitmap]::new($Size, $Size)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.InterpolationMode = 'HighQualityBicubic'; $g.SmoothingMode = 'AntiAlias'
        $g.DrawImage($img, 0, 0, $Size, $Size); $g.Dispose(); $img.Dispose()
        $bmp.Save($Dest, [System.Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
        return $true
    } catch { return $false }
}

function Get-InstallerTypeFromFile([string]$Path) {
    # Guess the installer technology from extension and well-known markers in the PE stub.
    $ext = [IO.Path]::GetExtension($Path).ToLowerInvariant()
    switch ($ext) {
        '.msi' { return 'msi' }
        { $_ -in '.msix', '.msixbundle', '.appx', '.appxbundle' } { return 'msix' }
        '.zip' { return 'zip' }
    }
    if ($ext -ne '.exe') { return 'exe' }
    $len = [Math]::Min((Get-Item -LiteralPath $Path).Length, 4MB)
    $fs = [IO.File]::OpenRead($Path)
    try { $buf = [byte[]]::new($len); [void]$fs.Read($buf, 0, $len) } finally { $fs.Dispose() }
    $ascii = [Text.Encoding]::ASCII.GetString($buf)
    $uni = [Text.Encoding]::Unicode.GetString($buf)
    if ($ascii -match '\.wixburn') { return 'burn' }
    if ($ascii -match 'Inno Setup' -or $uni -match 'Inno Setup') { return 'inno' }
    if ($ascii -match 'Nullsoft|NSIS' -or $uni -match 'Nullsoft') { return 'nullsoft' }
    return 'exe'
}

function Get-FileSignatureInfo([string]$Path) {
    try {
        $sig = Get-AuthenticodeSignature -LiteralPath $Path
        $subject = if ($sig.SignerCertificate) { $sig.SignerCertificate.Subject } else { $null }
        $cn = if ($subject -match 'CN="?([^,"]+)') { $Matches[1] } else { $subject }
        [ordered]@{ status = "$($sig.Status)"; signer = $cn; thumbprint = $sig.SignerCertificate.Thumbprint }
    } catch { [ordered]@{ status = 'Unknown'; signer = $null; thumbprint = $null } }
}

function Get-WingetLatestVersion([string]$Id) {
    $out = & winget show --id $Id --exact --source winget --accept-source-agreements --disable-interactivity 2>&1 | Out-String
    if ($out -match '(?m)^Version:\s*(.+)$') { return $Matches[1].Trim() }
    if ($out -match "Found .+ \[$([regex]::Escape($Id))\]") { return $null }
    throw "winget show failed for ${Id}: $(($out -split "`n" | Where-Object { $_.Trim() } | Select-Object -Last 2) -join ' ')"
}

function Invoke-WingetDownload([string]$Id, [string]$Dir) {
    # Prefer the x64 machine-wide installer; fall back step by step when a package does not offer it.
    $attempts = @(
        @('--architecture', 'x64', '--scope', 'machine'),
        @('--architecture', 'x64'),
        @('--scope', 'machine'),
        @()
    )
    $log = ''
    foreach ($extra in $attempts) {
        if (Test-Path $Dir) { Remove-Item -LiteralPath $Dir -Recurse -Force }
        New-Item -ItemType Directory -Path $Dir | Out-Null
        $wargs = @('download', '--id', $Id, '--exact', '--source', 'winget', '--download-directory', $Dir,
            '--accept-source-agreements', '--accept-package-agreements', '--skip-dependencies', '--disable-interactivity') + $extra
        $out = & winget @wargs 2>&1 | Out-String
        $log += "winget $($wargs -join ' ')`n$out`n"
        $yaml = Get-ChildItem -LiteralPath $Dir -Filter *.yaml -File -ErrorAction SilentlyContinue | Select-Object -First 1
        $bin = Get-ChildItem -LiteralPath $Dir -File -ErrorAction SilentlyContinue | Where-Object Extension -ne '.yaml' | Select-Object -First 1
        if ($LASTEXITCODE -eq 0 -and $yaml -and $bin) { return @{ ok = $true; yaml = $yaml.FullName; file = $bin.FullName; log = $log } }
    }
    return @{ ok = $false; log = $log }
}

function Get-PublishedSha256([string]$Url) {
    # "<64 hex>  <file name>" text files published next to downloads.
    $t = [string](Invoke-RestMethod $Url -Headers @{ 'User-Agent' = 'FreeToolkit-Builder' })
    if ($t -match '\b([0-9a-fA-F]{64})\b') { return $Matches[1].ToLowerInvariant() }
    throw "No SHA-256 in $Url"
}

function Resolve-DirectSource($Source) {
    # Returns @{ url; version; fileName } for non-winget programs, or $null for manual-only ones.
    $h = @{ 'User-Agent' = 'FreeToolkit-Builder' }
    switch ($Source.resolver) {
        'github' {
            $rel = if ($Source.tagPrefix) {
                # Monorepos (bitwarden/clients) publish several apps; take the newest release of the one we want.
                $all = Invoke-RestMethod "https://api.github.com/repos/$($Source.repo)/releases?per_page=50" -Headers $h   # one array object: enumerate it below
                $all | Where-Object { -not $_.prerelease -and -not $_.draft -and $_.tag_name.StartsWith($Source.tagPrefix) } | Select-Object -First 1
            } else { Invoke-RestMethod "https://api.github.com/repos/$($Source.repo)/releases/latest" -Headers $h }
            if (-not $rel) { throw "No release with tag prefix '$($Source.tagPrefix)' in $($Source.repo)" }
            # preferLast: take the last matching asset (a rebuilt "5.13.1b" uploaded after "5.13.1").
            $matching = @($rel.assets | Where-Object name -match $Source.assetPattern)
            $asset = if ($Source.preferLast) { $matching | Select-Object -Last 1 } else { $matching | Select-Object -First 1 }
            if (-not $asset) { throw "No asset matching '$($Source.assetPattern)' in $($Source.repo) $($rel.tag_name)" }
            $ver = if ($Source.tagPrefix) { $rel.tag_name.Substring($Source.tagPrefix.Length) } else { $rel.tag_name -replace '^v', '' }
            $sha = if ($asset.digest -match '^sha256:([0-9a-f]{64})$') { $Matches[1] } else { $null }   # GitHub-published hash
            return @{ url = $asset.browser_download_url; version = $ver; fileName = $asset.name; sha256 = $sha }
        }
        'scrape' {
            $page = Invoke-WebRequest $Source.page -Headers $h
            $m = [regex]::Match($page.Content, $Source.linkPattern)
            if (-not $m.Success) { throw "Download link not found on $($Source.page)" }
            $u = [Uri]::new([Uri]$Source.page, $m.Value).AbsoluteUri
            $ver = if ($Source.versionPattern -and ($u -match $Source.versionPattern)) { $Matches[1] } else { $null }
            # sha256Suffix: the site publishes "<file>.sha256" next to the file (download.kde.org).
            $sha = if ($Source.sha256Suffix) { Get-PublishedSha256 "$u.sha256" } else { $null }
            return @{ url = $u; version = $ver; fileName = [IO.Path]::GetFileName(([Uri]$u).AbsolutePath); sha256 = $sha }
        }
        'kde' {
            # download.kde.org/stable/<project>/<newest version>/windows/<newest matching file> + its .sha256
            $base = "https://download.kde.org/stable/$($Source.project)/"
            $vers = @([regex]::Matches((Invoke-WebRequest $base -Headers $h).Content, 'href="(\d+(?:\.\d+)+)/"') | ForEach-Object { $_.Groups[1].Value } | Sort-Object { [version]$_ })
            if (-not $vers) { throw "No versions listed at $base" }
            $dirUrl = "$base$($vers[-1])/windows/"
            $names = @([regex]::Matches((Invoke-WebRequest $dirUrl -Headers $h).Content, 'href="([^"/?]+)"') | ForEach-Object { $_.Groups[1].Value } |
                    Where-Object { $_ -match $Source.assetPattern } | Select-Object -Unique | Sort-Object { [version]([regex]::Match($_, '\d+(\.\d+)+').Value) })
            if (-not $names) { throw "No file matching '$($Source.assetPattern)' at $dirUrl" }
            $u = $dirUrl + $names[-1]
            return @{ url = $u; version = [regex]::Match($names[-1], '\d+(\.\d+)+').Value; fileName = $names[-1]; sha256 = (Get-PublishedSha256 "$u.sha256") }
        }
        'vscode' {
            # Microsoft's update API gives the newest archive (zip) with its SHA-256.
            $j = Invoke-RestMethod "https://update.code.visualstudio.com/api/update/$($Source.platform)/stable/latest" -Headers $h
            return @{ url = $j.url; version = $j.productVersion; fileName = [IO.Path]::GetFileName(([Uri]$j.url).AbsolutePath); sha256 = ([string]$j.sha256hash).ToLowerInvariant() }
        }
        'redirect' {
            $handler = [System.Net.Http.HttpClientHandler]::new(); $handler.AllowAutoRedirect = $false
            $client = [System.Net.Http.HttpClient]::new($handler)
            $client.DefaultRequestHeaders.UserAgent.ParseAdd('FreeToolkit-Builder')
            try { $loc = "$($client.GetAsync($Source.url).GetAwaiter().GetResult().Headers.Location)" } finally { $client.Dispose() }
            if (-not $loc) { throw "No redirect from $($Source.url)" }
            $name = [Uri]::UnescapeDataString([IO.Path]::GetFileName(([Uri]$loc).AbsolutePath))
            $ver = if ($Source.versionPattern -and ($name -match $Source.versionPattern)) { $Matches[1] } else { $null }
            return @{ url = $loc; version = $ver; fileName = $name }
        }
        'direct' {
            $name = [Uri]::UnescapeDataString([IO.Path]::GetFileName(([Uri]$Source.downloadUrl).AbsolutePath))
            return @{ url = $Source.downloadUrl; version = $null; fileName = $name }
        }
        default { return $null }   # manual: shown on the disc as a link to the official page
    }
}

function Get-InstallSpec($Manifest, [string]$File) {
    # Turns a winget merged manifest (hashtable) into the install recipe the disc UI executes offline.
    $inst = $Manifest.Installers | Select-Object -First 1
    $type = if ($inst.InstallerType) { $inst.InstallerType } else { $Manifest.InstallerType }
    $sw = if ($inst.InstallerSwitches) { $inst.InstallerSwitches } else { $Manifest.InstallerSwitches }
    $spec = [ordered]@{ type = $type; args = $null; nestedType = $null; nestedFiles = @(); successCodes = @(0, 3010, 1641); alreadyInstalledCodes = @() }

    foreach ($rc in @($inst.ExpectedReturnCodes) + @($Manifest.ExpectedReturnCodes)) {
        if ($rc.ReturnResponse -in 'alreadyInstalled', 'installedSuccessfullyButNeedsReboot', 'rebootRequiredToFinish', 'rebootInitiated') {
            if ($rc.ReturnResponse -eq 'alreadyInstalled') { $spec.alreadyInstalledCodes += [int64]$rc.InstallerReturnCode }
            else { $spec.successCodes += [int64]$rc.InstallerReturnCode }
        }
    }
    foreach ($c in @($inst.InstallerSuccessCodes) + @($Manifest.InstallerSuccessCodes)) { if ($null -ne $c) { $spec.successCodes += [int64]$c } }
    $spec.successCodes = @($spec.successCodes | Select-Object -Unique)

    if ($type -eq 'zip') {
        $spec.nestedType = if ($inst.NestedInstallerType) { $inst.NestedInstallerType } else { $Manifest.NestedInstallerType }
        $nf = if ($inst.NestedInstallerFiles) { $inst.NestedInstallerFiles } else { $Manifest.NestedInstallerFiles }
        $spec.nestedFiles = @($nf | ForEach-Object { [ordered]@{ path = $_.RelativeFilePath; alias = $_.PortableCommandAlias } })
    }
    $effective = if ($type -eq 'zip') { $spec.nestedType } else { $type }
    $silent = $null
    if ($sw -and $sw.Silent) { $silent = $sw.Silent }
    elseif ($script:DefaultSilent.ContainsKey($effective)) { $silent = $script:DefaultSilent[$effective] }
    if ($sw -and $sw.Custom) { $silent = "$silent $($sw.Custom)".Trim() }
    if ($effective -in 'inno', 'nullsoft', 'msi', 'wix', 'burn', 'exe' -and -not $silent) {
        $spec.warning = 'No silent switch in manifest'
    }
    $spec.args = $silent
    return $spec
}

# MSIX frameworks a fresh/offline Windows may lack, and the WinGet package that ships each one.
$script:MsixFrameworkSources = @{
    'Microsoft.VCLibs.140.00.UWPDesktop' = 'Microsoft.VCLibs.Desktop.14'
    'Microsoft.VCLibs.140.00'            = 'Microsoft.VCLibs.14'
    'Microsoft.UI.Xaml.2.8'              = 'Microsoft.UI.Xaml.2.8'
}

function Read-ZipXml($Zip, [string]$EntryName) {
    $entry = $Zip.GetEntry($EntryName)
    if (-not $entry) { return $null }
    $r = [IO.StreamReader]::new($entry.Open())
    try { return [xml]$r.ReadToEnd() } finally { $r.Dispose() }
}

function Get-MsixInfo([string]$Path) {
    # @{ name; arch; frameworks = @(names) } of an .msix/.appx, or of a bundle's x64 (else x86, else first) app package.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($Path)
    try {
        $x = Read-ZipXml $zip 'AppxManifest.xml'
        if ($x) {
            return @{ name = $x.Package.Identity.Name; arch = [string]$x.Package.Identity.ProcessorArchitecture
                frameworks = @($x.Package.Dependencies.PackageDependency | Where-Object { $_ } | ForEach-Object { $_.Name }) }
        }
        $b = Read-ZipXml $zip 'AppxMetadata/AppxBundleManifest.xml'
        if (-not $b) { return $null }
        $apps = @($b.Bundle.Packages.Package | Where-Object { $_.Type -eq 'application' })
        $pick = @($apps | Where-Object Architecture -eq 'x64') + @($apps | Where-Object Architecture -eq 'x86') + $apps | Select-Object -First 1
        $tmp = Join-Path $env:TEMP ('ft_' + [guid]::NewGuid().ToString('N') + '.msix')
        [IO.Compression.ZipFileExtensions]::ExtractToFile($zip.GetEntry($pick.FileName), $tmp, $true)
        try { $inner = Get-MsixInfo $tmp } finally { Remove-Item $tmp -ErrorAction SilentlyContinue }
        $inner.name = $b.Bundle.Identity.Name
        return $inner
    } finally { $zip.Dispose() }
}

function Get-MsixFrameworkFiles([string]$Name, [string]$Arch, [string]$CacheDir) {
    # Downloads a framework once (official WinGet source) and returns its .appx/.msix files for $Arch (or neutral).
    $id = $script:MsixFrameworkSources[$Name]
    if (-not $id) { return @() }
    $dir = Join-Path $CacheDir "$Name-$Arch"
    if (-not (Test-Path (Join-Path $dir '.done'))) {
        if (Test-Path $dir) { Remove-Item $dir -Recurse -Force }
        $dl = Join-Path $dir 'download'; New-Item -ItemType Directory -Force $dl | Out-Null
        & winget download --id $id --exact --source winget --architecture $Arch --download-directory $dl --skip-dependencies `
            --accept-source-agreements --accept-package-agreements --disable-interactivity 2>&1 | Out-Null
        foreach ($z in Get-ChildItem $dl -Filter *.zip -File) { Expand-Archive $z.FullName (Join-Path $dl $z.BaseName) -Force }
        foreach ($f in Get-ChildItem $dl -Recurse -File | Where-Object Extension -in '.appx', '.msix') {
            $i = Get-MsixInfo $f.FullName
            if ($i -and $i.name -eq $Name -and $i.arch -in $Arch, 'neutral') { Copy-Item $f.FullName $dir }
        }
        Remove-Item $dl -Recurse -Force
        if (Get-ChildItem $dir -File) { Set-Content (Join-Path $dir '.done') $id }
    }
    return @(Get-ChildItem $dir -File | Where-Object Extension -in '.appx', '.msix')
}

function Get-MsixIdentityName([string]$Path) {
    # MSIX apps never appear under Uninstall; the UI finds them by package identity name (Get-AppxPackage).
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($Path)
    try {
        $entry = $zip.GetEntry('AppxManifest.xml')
        if (-not $entry) { $entry = $zip.GetEntry('AppxMetadata/AppxBundleManifest.xml') }
        if (-not $entry) { return $null }
        $r = [IO.StreamReader]::new($entry.Open())
        try { [xml]$x = $r.ReadToEnd() } finally { $r.Dispose() }
        return $x.DocumentElement.Identity.Name
    } finally { $zip.Dispose() }
}

function Get-ManifestDependencies([string]$YamlPath) {
    # WinGet PackageDependencies (package-level and per-installer), e.g. VC++ / .NET runtimes, Git for TortoiseGit.
    if (-not (Test-Path -LiteralPath $YamlPath)) { return @() }
    $m = Get-Content -Raw -LiteralPath $YamlPath | ConvertFrom-Yaml
    $deps = @($m.Dependencies.PackageDependencies) + @($m.Installers | ForEach-Object { $_.Dependencies.PackageDependencies })
    return @($deps | Where-Object { $_ } | ForEach-Object { $_.PackageIdentifier } | Select-Object -Unique)
}

function Get-DetectSpec($Manifest, [string]$Name) {
    $inst = $Manifest.Installers | Select-Object -First 1
    $names = [System.Collections.Generic.List[string]]::new()
    $codes = [System.Collections.Generic.List[string]]::new()
    foreach ($e in @($inst.AppsAndFeaturesEntries) + @($Manifest.AppsAndFeaturesEntries)) {
        if ($e.DisplayName) { $names.Add($e.DisplayName) }
        if ($e.ProductCode) { $codes.Add($e.ProductCode) }
    }
    if ($inst.ProductCode) { $codes.Add($inst.ProductCode) }
    if ($names.Count -eq 0) { $names.Add($(if ($Manifest.PackageName) { $Manifest.PackageName } else { $Name })) }
    [ordered]@{ displayNames = @($names | Select-Object -Unique); productCodes = @($codes | Select-Object -Unique) }
}
