# What turns a WinGet manifest and a downloaded file into the recipe the window installs from: silent switches, return codes,
# files inside zips, MSIX frameworks. Used by build.ps1 (PowerShell 7) and by the window when it saves programs to a USB stick
# (Windows PowerShell 5.1), so everything here must run in both.

$script:DefaultSilent = @{
    inno     = '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-'
    nullsoft = '/S'
    msi      = '/qn /norestart'
    wix      = '/qn /norestart'
    burn     = '/quiet /norestart'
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
        $wg = if (Get-Command Get-FtWinget -ErrorAction SilentlyContinue) { Get-FtWinget } else { 'winget' }
        & $wg download --id $id --exact --source winget --architecture $Arch --download-directory $dl --skip-dependencies `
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

function Get-FileSignatureInfo([string]$Path) {
    try {
        $sig = Get-AuthenticodeSignature -LiteralPath $Path
        $subject = if ($sig.SignerCertificate) { $sig.SignerCertificate.Subject } else { $null }
        $cn = if ($subject -match 'CN="?([^,"]+)') { $Matches[1] } else { $subject }
        [ordered]@{ status = "$($sig.Status)"; signer = $cn; thumbprint = $sig.SignerCertificate.Thumbprint }
    } catch { [ordered]@{ status = 'Unknown'; signer = $null; thumbprint = $null } }
}

# WinGet dependency ids already covered by a catalog program (the desktop runtime includes the base runtime).
$script:DepAliases = @{ 'Microsoft.DotNet.Runtime.10' = 'Microsoft.DotNet.DesktopRuntime.10'; 'Microsoft.DotNet.Runtime.8' = 'Microsoft.DotNet.DesktopRuntime.8'; 'yt-dlp.FFmpeg' = 'Gyan.FFmpeg' }

function Get-DependencyIds($Manifest) {
    # WinGet PackageDependencies (package-level and per-installer), e.g. VC++ / .NET runtimes, Git for TortoiseGit.
    $deps = @($Manifest.Dependencies.PackageDependencies) + @($Manifest.Installers | ForEach-Object { $_.Dependencies.PackageDependencies })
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

function ConvertFrom-FtScalar([string]$First, [string[]]$More) {
    # One YAML value, with the lines it continues on. Lines join with a space; an empty line is a line break.
    $lines = @($First) + @($More | Where-Object { $null -ne $_ } | ForEach-Object { $_.Trim() })
    if ($First -match '^[|]-?$') { return ($lines[1..($lines.Count)] -join "`n").TrimEnd() }
    $text = New-Object Text.StringBuilder $lines[0]
    $breaks = 0; $glue = $false
    for ($i = 1; $i -lt $lines.Count; $i++) {
        if (-not $lines[$i]) { $breaks++; continue }
        if ($First[0] -eq '"' -and -not $breaks -and $text.ToString() -match '(?<!\\)(\\\\)*\\$') { [void]$text.Remove($text.Length - 1, 1); $glue = $true }
        [void]$text.Append($(if ($breaks) { "`n" * $breaks } elseif ($glue) { '' } else { ' ' })).Append($lines[$i])
        $breaks = 0; $glue = $false
    }
    $s = $text.ToString()
    if ($s -match '^[>|&*!%@`{\[]' -and $s -notin '[]', '{}') { throw "YAML value not understood: $($s.Substring(0, [Math]::Min(40, $s.Length)))" }
    if ($s -in '', '~', 'null', '[]', '{}') { return $null }
    if ($s[0] -eq "'") {
        if ($s -notmatch "(?s)^'((?:[^']|'')*)'$") { throw 'YAML: unfinished quoted value' }
        return $Matches[1].Replace("''", "'")
    }
    if ($s[0] -eq '"') {
        if ($s -notmatch '(?s)^"((?:[^"\\]|\\.)*)"$') { throw 'YAML: unfinished quoted value' }
        return [regex]::Replace($Matches[1], '\\(x[0-9A-Fa-f]{2}|u[0-9A-Fa-f]{4}|U[0-9A-Fa-f]{8}|.)', {
                param($m)
                $e = $m.Groups[1].Value
                if ($e.Length -gt 1) { return [char]::ConvertFromUtf32([Convert]::ToInt32($e.Substring(1), 16)) }
                switch -CaseSensitive ($e) { 'n' { "`n" } 't' { "`t" } 'r' { "`r" } '0' { "`0" } 'N' { [string][char]0x85 } '_' { [string][char]0xA0 } { $_ -in '"', '\', '/', ' ' } { $e } default { throw "YAML: unknown escape \$e" } }
            })
    }
    return $s
}

function ConvertFrom-FtYamlBlock([string[]]$Lines) {
    # A mapping, a list or a value, from lines that all belong to it. Refuses what it does not know.
    $first = @($Lines | Where-Object { $_.Trim() })[0]
    if (-not $first) { return $null }
    $ind = $first.Length - $first.TrimStart().Length
    $isList = $first.Substring($ind) -match '^-( |$)'
    # Cut into parts: each starts at this indentation. In a mapping, a list under a key may start at the key's own column.
    $parts = New-Object Collections.Generic.List[object]
    foreach ($l in $Lines) {
        $col = $l.Length - $l.TrimStart().Length
        if ($l.Trim() -and $col -lt $ind) { throw 'YAML: unexpected indentation' }
        $dash = $l.Trim() -and $l.Substring([Math]::Min($col, $l.Length)) -match '^-( |$)'
        if ($l.Trim() -and $col -eq $ind -and ($isList -or -not $dash)) { $parts.Add((New-Object Collections.Generic.List[string])) }
        $parts[$parts.Count - 1].Add($l)
    }
    if ($isList) {
        $out = @(foreach ($part in $parts) {
                if ($part[0].Substring($ind) -notmatch '^-( |$)') { throw 'YAML: a list with something else in it' }
                $rest = $part[0].Substring($ind + 1)
                $body = @((' ' * ($ind + 1)) + $rest) + @($part | Select-Object -Skip 1)
                if ($rest.Trim() -match '^[A-Za-z][A-Za-z0-9]*:( |$)') { ConvertFrom-FtYamlBlock $body }
                else { ConvertFrom-FtScalar $rest.Trim() @($part | Select-Object -Skip 1) }
            })
        return , $out
    }
    $map = @{}
    foreach ($part in $parts) {
        if ($part[0].Substring($ind) -notmatch '^([A-Za-z][A-Za-z0-9]*):(?: +(.*))?$') { throw "YAML line not understood: $($part[0].Trim())" }
        $key = $Matches[1]; $val = ([string]$Matches[2]).Trim()
        $more = @($part | Select-Object -Skip 1)
        $map[$key] = if ($val) { ConvertFrom-FtScalar $val $more } else { ConvertFrom-FtYamlBlock $more }
    }
    return $map
}

function Read-FtManifest([string]$Path) {
    # The manifest "winget download" writes beside a file. Only what an install recipe needs is read: descriptions, release
    # notes and translations are left alone. (The disc build reads the same files with the powershell-yaml module.)
    $want = 'PackageIdentifier', 'PackageVersion', 'PackageName', 'PackageUrl', 'Publisher', 'PublisherUrl', 'ShortDescription', 'LicenseUrl', 'Installers',
    'InstallerType', 'InstallerSwitches', 'NestedInstallerType', 'NestedInstallerFiles', 'ExpectedReturnCodes', 'InstallerSuccessCodes', 'Dependencies', 'AppsAndFeaturesEntries'
    $keep = New-Object Collections.Generic.List[string]; $on = $false
    foreach ($l in [IO.File]::ReadAllLines($Path, [Text.Encoding]::UTF8)) {
        if ($l -match '^([A-Za-z][A-Za-z0-9]*):( |$)') { $on = $want -contains $Matches[1] }
        elseif ($l -match '^(#|---)') { continue }
        elseif ($l -and $l[0] -notin ' ', '-') { throw "YAML line not understood: $l" }
        if ($on) { $keep.Add($l) }
    }
    $m = ConvertFrom-FtYamlBlock $keep.ToArray()
    if (-not $m -or -not $m.PackageVersion -or -not @($m.Installers)[0].InstallerSha256) { throw 'The WinGet manifest lacks a version or a hash' }
    return $m
}
