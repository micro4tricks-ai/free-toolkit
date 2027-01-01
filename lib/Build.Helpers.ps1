# Shared helpers for build.ps1 and tools/add-program.ps1 (PowerShell 7, builder machine only).

# WinGet writes UTF-8. Without this PowerShell reads it with the console's old code page, and characters such as “ ” © arrive broken.
try { [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false) } catch { }   # no console: nothing to set

# The part that the window needs too (to save programs to a USB stick): silent switches, recipes, MSIX packages.
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'app\Recipe.ps1')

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
            $rel = if ($Source.tag) {   # one fixed release, when a newer one is worse for an offline PC (the catalog's note says why)
                Invoke-RestMethod "https://api.github.com/repos/$($Source.repo)/releases/tags/$($Source.tag)" -Headers $h
            } elseif ($Source.tagPrefix) {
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

function Get-ManifestVersion([string]$YamlPath) {
    # Read as text: a YAML reader makes the number 2 of version 2.0, and 3.1 of 3.10.
    $m = [regex]::Match([IO.File]::ReadAllText($YamlPath), '(?m)^PackageVersion:[ \t]*(?<q>[''"]?)(?<v>[^''"\r\n#]+)')
    if (-not $m.Success) { throw "No PackageVersion in $YamlPath" }
    $m.Groups['v'].Value.Trim()
}

function Get-ManifestDependencies([string]$YamlPath) {
    if (-not (Test-Path -LiteralPath $YamlPath)) { return @() }
    return @(Get-DependencyIds (Get-Content -Raw -LiteralPath $YamlPath | ConvertFrom-Yaml))
}
