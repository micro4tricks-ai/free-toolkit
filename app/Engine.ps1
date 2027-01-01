# Free Toolkit install engine. Windows PowerShell 5.1 compatible (runs on any Windows 10/11).
# Used by the UI (FreeToolkit.ps1) inside a background runspace, and by tests.

# Windows PowerShell 5.1 only: drop PowerShell 7 module paths inherited from a parent pwsh process.
if ($PSVersionTable.PSVersion.Major -le 5) {
    $env:PSModulePath = (@([Environment]::GetFolderPath('MyDocuments') + '\WindowsPowerShell\Modules',
            "$env:ProgramFiles\WindowsPowerShell\Modules", "$env:WINDIR\system32\WindowsPowerShell\v1.0\Modules") -join ';')
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
. (Join-Path $PSScriptRoot 'Recipe.ps1')   # shared with the disc build

$script:InstallTimeoutMinutes = 45
# WinGet 1.30.320 (December 2026) refuses a portable package in an administrator window, which this one always is,
# unless it is installed for the whole PC (0x8A15007D).
$script:WingetPortableRefused = -1978335107
$script:FirstRunIds = @('Microsoft.DotNet.DesktopRuntime.8', 'Microsoft.DotNet.DesktopRuntime.10',
    'Microsoft.VCRedist.2015+.x64', 'Microsoft.VCRedist.2015+.x86', 'Microsoft.DirectX')

function Read-FtCatalog([string]$DiscRoot) {
    $json = [IO.File]::ReadAllText((Join-Path $DiscRoot 'catalog.json'), [Text.Encoding]::UTF8)
    Add-Type -AssemblyName System.Web.Extensions
    $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer
    $ser.MaxJsonLength = [int]::MaxValue
    return $ser.DeserializeObject($json)   # nested Dictionary<string,object> / object[]
}

function Get-FtSha256([string]$Path) {
    $sha = [Security.Cryptography.SHA256]::Create()
    $fs = [IO.File]::Open($Path, 'Open', 'Read', 'Read')
    try { return ([BitConverter]::ToString($sha.ComputeHash($fs)) -replace '-', '').ToLowerInvariant() } finally { $fs.Dispose(); $sha.Dispose() }
}

function Write-FtLog([string]$LogPath, [string]$Text) {
    if (-not $LogPath) { return }
    $line = '{0}  {1}' -f (Get-Date).ToString('yyyy-MM-dd HH:mm:ss'), $Text
    [IO.File]::AppendAllText($LogPath, $line + [Environment]::NewLine, [Text.Encoding]::UTF8)
}

function Get-FtInstalledApps {
    $roots = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall')
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($r in $roots) {
        if (-not (Test-Path $r)) { continue }
        foreach ($k in Get-ChildItem $r -ErrorAction SilentlyContinue) {
            $p = Get-ItemProperty $k.PSPath -ErrorAction SilentlyContinue
            if (-not $p.DisplayName) { continue }
            $list.Add([pscustomobject]@{ Name = [string]$p.DisplayName; Version = [string]$p.DisplayVersion; Key = $k.PSChildName })
        }
    }
    # MSIX apps (Windows Terminal, NAPS2, ...) are not under Uninstall; list them by package identity name.
    try {
        foreach ($a in @(Get-AppxPackage -ErrorAction Stop)) {
            $list.Add([pscustomobject]@{ Name = 'Appx:' + $a.Name; Version = [string]$a.Version; Key = 'Appx:' + $a.Name })
        }
    } catch {}
    # Portable programs installed by Free Toolkit itself.
    $ft = Join-Path $env:ProgramFiles 'FreeToolkit'
    if (Test-Path $ft) {
        foreach ($d in Get-ChildItem $ft -Directory) {
            $v = ''; $vf = Join-Path $d.FullName '.freetoolkit-version'
            if (Test-Path $vf) { $v = (Get-Content $vf -Raw).Trim() }
            $list.Add([pscustomobject]@{ Name = 'FreeToolkit:' + $d.Name; Version = $v; Key = 'FreeToolkit:' + $d.Name })
        }
    }
    return $list
}

function Get-FtRootLength([string]$Root) {
    # How much of a listed file's full name is $Root. Windows lists C:\Users\LONGNA~1 by its long name, so the length of $Root itself can be wrong.
    $one = Get-ChildItem -LiteralPath $Root -Force | Select-Object -First 1
    if ($one) { $one.FullName.Length - $one.Name.Length } else { $Root.TrimEnd('\').Length + 1 }
}

function Get-FtNormalizedName([string]$s) {
    # "Mozilla Firefox (x64 en-US)" -> "mozilla firefox", "7-Zip 26.04 (x64)" -> "7-zip"
    $s = $s -replace '\(.*?\)', ' ' -replace '\bv?\d+(\.\d+)+\b', ' ' -replace '\b(x64|x86|64-bit|32-bit)\b', ' '
    return (($s -replace '\s+', ' ').Trim()).ToLowerInvariant()
}

function Find-FtInstalled($Program, $Apps) {
    $safe = $Program['safeId']
    $det = $Program['detect']
    $codes = @(); $names = @(); $pkgs = @()
    if ($det) { $codes = @($det['productCodes']); $names = @($det['displayNames']); $pkgs = @($det['packageNames']) }
    if ($names.Count -eq 0) { $names = @($Program['name']) }
    foreach ($a in $Apps) {
        if ($a.Key -eq ('FreeToolkit:' + $safe)) { return $a }
        foreach ($c in $codes) { if ($c -and $a.Key -eq $c) { return $a } }
        foreach ($n in $pkgs) { if ($n -and $a.Key -eq ('Appx:' + $n)) { return $a } }
    }
    # Programs that register nothing (Tor Browser unpacks to the Desktop): look for their main file.
    foreach ($path in @($(if ($det) { $det['paths'] }))) {
        if (-not $path) { continue }
        # Wildcards allowed for versioned folders (NetBeans-25).
        $hit = Get-Item -Path ([Environment]::ExpandEnvironmentVariables($path)) -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($hit) {
            return [pscustomobject]@{ Name = $Program['name']; Version = [string]$hit.VersionInfo.ProductVersion; Key = 'path:' + $hit.FullName }
        }
    }
    foreach ($n in $names) {
        $nn = Get-FtNormalizedName $n
        if ($nn.Length -lt 3) { continue }
        foreach ($a in $Apps) {
            $an = Get-FtNormalizedName $a.Name
            if ($an -eq $nn -or $an.StartsWith($nn + ' ')) { return $a }
        }
    }
    return $null
}

function Compare-FtVersion([string]$A, [string]$B) {
    # Returns -1 / 0 / 1 comparing dotted versions numerically (non-numeric parts ignored).
    $pa = @([regex]::Matches($A, '\d+') | ForEach-Object { [int64]$_.Value })
    $pb = @([regex]::Matches($B, '\d+') | ForEach-Object { [int64]$_.Value })
    for ($i = 0; $i -lt [Math]::Max($pa.Count, $pb.Count); $i++) {
        $x = if ($i -lt $pa.Count) { $pa[$i] } else { 0 }
        $y = if ($i -lt $pb.Count) { $pb[$i] } else { 0 }
        if ($x -lt $y) { return -1 }; if ($x -gt $y) { return 1 }
    }
    return 0
}

function Test-FtInternet {
    try {
        $req = [Net.WebRequest]::Create('https://cdn.winget.microsoft.com/cache/source.msix')
        $req.Method = 'HEAD'; $req.Timeout = 4000
        $resp = $req.GetResponse(); $resp.Close(); return $true
    } catch { return $false }
}

function Get-FtWinget {
    $c = Get-Command winget.exe -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    $p = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
    if (Test-Path $p) { return $p }
    $pkg = Get-ChildItem "$env:ProgramFiles\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe" -ErrorAction SilentlyContinue | Select-Object -Last 1
    if ($pkg) { return $pkg.FullName }
    return $null
}

function Invoke-FtProcess([string]$File, [string]$Arguments, [string]$LogPath) {
    Write-FtLog $LogPath "RUN $File $Arguments"
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $File; $psi.Arguments = $Arguments; $psi.UseShellExecute = $false
    $psi.WorkingDirectory = Split-Path $File -Parent
    if (-not $psi.WorkingDirectory -or -not (Test-Path $psi.WorkingDirectory)) { $psi.WorkingDirectory = $env:TEMP }
    $p = [Diagnostics.Process]::Start($psi)
    if (-not $p.WaitForExit($script:InstallTimeoutMinutes * 60 * 1000)) {
        try { $p.Kill() } catch {}
        throw "Timed out after $($script:InstallTimeoutMinutes) minutes"
    }
    return $p.ExitCode
}

function New-FtShortcut([string]$Name, [string]$Target) {
    $dir = Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\Free Toolkit'
    New-Item -ItemType Directory -Force $dir | Out-Null
    $safe = ($Name -replace '[\\/:*?"<>|]', '_')
    $sh = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $dir "$safe.lnk"))
    $sh.TargetPath = $Target; $sh.WorkingDirectory = Split-Path $Target -Parent; $sh.Save()
}

function Test-FtPackageFile($Program, [string]$Path) {
    # Same bytes as when the disc was built, and still signed by the same publisher.
    $hash = Get-FtSha256 $Path
    if ($Program['sha256'] -and $hash -ne $Program['sha256']) { throw "SHA256 mismatch ($hash)" }
    $sig = $Program['signature']
    if ($sig -and $sig['status'] -eq 'Valid' -and $Path -notmatch '\.(zip|yaml)$') {
        $now = Get-AuthenticodeSignature -LiteralPath $Path
        # NotTrusted/UnknownError can happen on offline PCs (revocation); the hash above already proves integrity.
        if ($now.Status -eq 'HashMismatch' -or $now.Status -eq 'NotSigned') { throw "Signature check failed: $($now.Status)" }
        if ($now.SignerCertificate -and $sig['thumbprint'] -and $now.SignerCertificate.Thumbprint -ne $sig['thumbprint']) {
            throw 'Signed by a different certificate than at build time'
        }
    }
}

function Add-FtMachinePath([string]$Dir, [string]$LogPath) {
    $key = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment'
    # Read as written: entries such as %SystemRoot%\system32 must go back as they are, not expanded.
    $cur = [string](Get-Item $key).GetValue('Path', '', 'DoNotExpandEnvironmentNames')
    if (($cur -split ';') -contains $Dir) { return }
    Set-ItemProperty $key -Name Path -Value ($cur.TrimEnd(';') + ';' + $Dir) -Type ExpandString
    Write-FtLog $LogPath "Added to PATH: $Dir"
}

function Install-FtPortable($Program, [string]$SourceDir, [object[]]$Files, [string]$Version, [string]$LogPath) {
    $dest = Join-Path (Join-Path $env:ProgramFiles 'FreeToolkit') $Program['safeId']
    New-Item -ItemType Directory -Force $dest | Out-Null
    Copy-Item -Path (Join-Path $SourceDir '*') -Destination $dest -Recurse -Force
    Get-ChildItem $dest -Recurse -File | ForEach-Object { $_.IsReadOnly = $false }
    Set-Content -Path (Join-Path $dest '.freetoolkit-version') -Value $Version
    $targets = @($Files | Where-Object { $_ })
    if ($targets.Count -eq 0) { $targets = @(Get-ChildItem $dest -Filter *.exe -Recurse | Select-Object -First 1 | ForEach-Object { $_.FullName.Substring((Get-FtRootLength $dest)) }) }
    $inst = $Program['install']
    if ($inst -and $inst['addToPath']) {
        # Command-line tools: make them runnable from any terminal, like winget does.
        foreach ($dir in @($targets | ForEach-Object { Split-Path (Join-Path $dest $_) -Parent } | Select-Object -Unique)) { Add-FtMachinePath $dir $LogPath }
    }
    if ($inst -and $inst['noShortcut']) { Write-FtLog $LogPath "Portable copied to $dest"; return }
    if ($targets.Count -gt 6) {
        New-FtShortcut $Program['name'] $dest
        Write-FtLog $LogPath "Portable copied to $dest (folder shortcut)"
        return
    }
    foreach ($t in $targets) {
        $exe = Join-Path $dest $t
        if (Test-Path $exe) {
            $label = if ($targets.Count -gt 1) { "$($Program['name']) - $([IO.Path]::GetFileNameWithoutExtension($t))" } else { $Program['name'] }
            New-FtShortcut $label $exe
        }
    }
    Write-FtLog $LogPath "Portable copied to $dest"
}

function Get-FtPortableExeName($Program) {
    # Single-file portables are stored under WinGet's long file name; give them their real command name back.
    $alias = $null
    foreach ($nf in @($Program['install']['nestedFiles'])) { if ($nf -and $nf['alias']) { $alias = $nf['alias'] } }
    if ($alias) { return "$alias.exe" }
    return (([string]$Program['name']) -replace '[\\/:*?"<>|&+]', '').Trim() + '.exe'
}

function Get-FtRunSpec($Program) {
    # What "run without installing" uses, or $null: an official portable build shipped next to the setup
    # (portable.file), the setup's own MSI unpacked without installing (msiAdmin), or the package itself
    # when it is portable already (one exe, or a zip of the program folder).
    $pp = $Program['portable']
    if ($pp -and $pp['kind']) { return $pp }
    $inst = $Program['install']
    if (-not $inst) { return $null }
    if ($inst['type'] -eq 'portable') { return @{ kind = 'exe'; runFile = $inst['runFile']; console = [bool]$inst['noShortcut'] } }
    if ($inst['type'] -eq 'zip' -and [string]$inst['nestedType'] -in '', 'portable') {
        return @{ kind = 'zip'; runFile = $inst['runFile']; console = [bool]$inst['noShortcut']; nested = $true }
    }
    return $null
}

function Test-FtCanRun($Program) { return [bool]($Program['onDisc'] -and (Get-FtRunSpec $Program)) }

function Test-FtTrustedDir([string]$Path) {
    # True only for a real folder (not a junction) owned by Administrators/SYSTEM, with inheritance cut off and
    # no write-type right for anyone else. The owner matters too: an owner can always rewrite the ACL.
    $sys = New-Object Security.Principal.SecurityIdentifier 'S-1-5-18'
    $adm = New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-544'
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $false }
    $acl = Get-Acl -LiteralPath $Path -ErrorAction Stop
    $owner = $acl.GetOwner([Security.Principal.SecurityIdentifier])
    if ($owner -ne $adm -and $owner -ne $sys) { return $false }
    if (-not $acl.AreAccessRulesProtected) { return $false }
    $write = [Security.AccessControl.FileSystemRights]'WriteData, AppendData, WriteExtendedAttributes, WriteAttributes, DeleteSubdirectoriesAndFiles, Delete, ChangePermissions, TakeOwnership'
    foreach ($r in $acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier])) {
        if ($r.AccessControlType -ne 'Allow' -or $r.IdentityReference -eq $adm -or $r.IdentityReference -eq $sys) { continue }
        if ($r.FileSystemRights -band $write) { return $false }
    }
    return $true
}

function Test-FtDiscProtected([string]$DiscRoot) {
    # The toolkit runs elevated and trusts the files beside it (its scripts, catalog.json with the hashes).
    # That is safe on read-only media (the disc, a mounted ISO, Ventoy) or in a folder only admins can change;
    # a copy in a normal user folder could be edited by any program the user runs.
    try { if (([IO.DriveInfo]::new([IO.Path]::GetPathRoot($DiscRoot))).DriveType -eq 'CDRom') { return $true } } catch { }
    $trusted = 'S-1-5-18', 'S-1-5-32-544', 'S-1-5-80-956008885-3418522649-1831038044-1853292631-2271478464'   # SYSTEM, Administrators, TrustedInstaller
    $write = [Security.AccessControl.FileSystemRights]'WriteData, AppendData, Delete, DeleteSubdirectoriesAndFiles, ChangePermissions, TakeOwnership'
    foreach ($p in $DiscRoot, (Join-Path $DiscRoot 'app')) {
        $acl = Get-Acl -LiteralPath $p -ErrorAction Stop   # unreadable or missing: the caller treats it as not protected
        if ($trusted -notcontains $acl.GetOwner([Security.Principal.SecurityIdentifier]).Value) { return $false }
        foreach ($r in $acl.GetAccessRules($true, $true, [Security.Principal.SecurityIdentifier])) {
            if ($r.AccessControlType -ne 'Allow' -or $trusted -contains $r.IdentityReference.Value) { continue }
            if ($r.PropagationFlags -band [Security.AccessControl.PropagationFlags]::InheritOnly) { continue }   # applies to children only
            if ($r.FileSystemRights -band $write) { return $false }
        }
    }
    return $true
}

function Get-FtWorkRoot {
    # Where the elevated toolkit unpacks and copies files before running them. %TEMP% is writable by any
    # non-elevated process of the same user, which could swap a file between unpacking and the elevated run
    # (UAC bypass). So, when elevated: %ProgramFiles%\FreeToolkitWork. Only administrators can create anything
    # in Program Files, so nobody else can plant this folder beforehand; it is still created with a protected
    # ACL and checked, and if it is ever not as expected the toolkit stops (it never deletes what it finds).
    $admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    # Not elevated: nothing to escalate to. Kept short: MSI images nest deep (Blender's Python tests reach
    # ~180 characters below the folder) and Windows Installer stops at the 260-character path limit.
    if (-not $admin) { return (Join-Path $env:TEMP 'ftw') }
    $root = Join-Path $env:ProgramFiles 'FreeToolkitWork'
    if (-not (Test-Path -LiteralPath $root)) {
        $sys = New-Object Security.Principal.SecurityIdentifier 'S-1-5-18'
        $adm = New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-544'
        $sec = New-Object Security.AccessControl.DirectorySecurity
        $sec.SetOwner($adm)
        $sec.SetAccessRuleProtection($true, $false)
        foreach ($sid in $sys, $adm) {
            $sec.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule($sid, 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
        }
        $sec.AddAccessRule((New-Object Security.AccessControl.FileSystemAccessRule((New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-545'), 'ReadAndExecute', 'ContainerInherit,ObjectInherit', 'None', 'Allow')))
        # The ACL is applied as part of creating the folder.
        if ($PSVersionTable.PSVersion.Major -le 5) { [void][IO.Directory]::CreateDirectory($root, $sec) }
        else { [void][IO.FileSystemAclExtensions]::CreateDirectory($sec, $root) }
    }
    if (-not (Test-FtTrustedDir $root)) { throw "The toolkit's work folder ($root) is not secured as expected; stopping instead of using it" }
    return $root
}

function New-FtWorkDir([string]$Prefix = 'ft_') {
    $d = Join-Path (Get-FtWorkRoot) ($Prefix + [guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($d)   # New-Item fails below a short name (C:\Users\LONGNA~1) when the folder above is new too
    return $d
}

function Get-FtRunRoot { Join-Path (Get-FtWorkRoot) 'run' }

function Start-FtPortableRun($Program, [string]$DiscRoot, [string]$LogPath, [switch]$NoLaunch) {
    # "Run without installing": unpacks to <Get-FtRunRoot>\<id> (no Program Files, no shortcuts,
    # no uninstall entry) and starts it. The disc is read-only and many portables save settings beside
    # their exe, so they cannot run from the disc itself. Returns @{ mode = app|folder|console; dir; targets }.
    $spec = Get-FtRunSpec $Program
    if (-not $spec) { throw 'This program has no portable version' }
    $inst = $Program['install']
    $kind = [string]$spec['kind']
    $rel = if ($spec['file']) { [string]$spec['file'] } else { [string]$Program['file'] }
    $ver = if ($spec['version']) { [string]$spec['version'] } else { [string]$Program['version'] }
    # No version in the folder name (path length, see Get-FtWorkRoot): the ready marker holds the version instead.
    $dir = Join-Path (Get-FtRunRoot) $Program['safeId']
    $ready = Join-Path $dir '.freetoolkit-ready'
    Write-FtLog $LogPath "=== Run without installing: $($Program['name']) $ver ($kind)"
    if ((Test-Path $ready) -and ((Get-Content $ready -TotalCount 1) -eq $ver)) { Write-FtLog $LogPath "Already unpacked: $dir" }
    else {
        $file = Join-Path $DiscRoot ($rel -replace '/', '\')
        if (-not (Test-Path -LiteralPath $file)) { throw "File missing on disc: $rel" }
        if ($spec['file']) { if ((Get-FtSha256 $file) -ne $spec['sha256']) { throw "SHA256 mismatch: $rel" } }
        else { Test-FtPackageFile $Program $file }
        if (Test-Path $dir) { Remove-Item $dir -Recurse -Force -ErrorAction Stop }
        New-Item -ItemType Directory -Force $dir -ErrorAction Stop | Out-Null
        switch ($kind) {
            'zip' { [IO.Compression.ZipFile]::ExtractToDirectory($file, $dir) }
            'exe' { Copy-Item -LiteralPath $file -Destination (Join-Path $dir (Get-FtPortableExeName $Program)) }
            '7z' {
                # 7zr.exe (official, from 7-Zip) ships on the disc for the archives published as .7z (FreeCAD).
                $x = $spec['extractor']
                $xp = if ($x) { Join-Path $DiscRoot ($x['file'] -replace '/', '\') } else { $null }
                if (-not $xp -or -not (Test-Path $xp) -or (Get-FtSha256 $xp) -ne $x['sha256']) { throw '7zr.exe missing or changed on the disc' }
                $code = Invoke-FtProcess $xp "x `"$file`" `"-o$dir`" -y -bso0 -bsp0" $LogPath
                if ($code -ne 0) { throw "7zr exit code $code" }
            }
            'sfx7z' {
                # Self-extracting 7z (PortableGit, Kdenlive standalone): unpack only, nothing is installed.
                $code = Invoke-FtProcess $file "-y `"-o$dir`"" $LogPath
                if ($code -ne 0) { throw "Self-extractor exit code $code" }
            }
            'msiAdmin' {
                # Windows Installer's administrative install: copies the program's files out of the MSI without
                # installing anything (no registry, no uninstall entry). Official, and needs no extra download.
                Wait-FtMsiIdle $LogPath
                $code = Invoke-FtProcess (Join-Path $env:WINDIR 'System32\msiexec.exe') "/a `"$file`" /qn TARGETDIR=`"$dir`"" $LogPath
                if ($code -ne 0) { throw "msiexec /a exit code $code" }
                Get-ChildItem $dir -Filter *.msi -File | Remove-Item -Force   # the admin image keeps a copy of the MSI
            }
            default { throw "Unknown portable kind '$kind'" }
        }
        foreach ($d in @($spec['makeDirs'])) { if ($d) { New-Item -ItemType Directory -Force (Join-Path $dir $d) | Out-Null } }   # e.g. VS Code's "data" = portable mode
        foreach ($m in @($spec['markerFiles'])) { if ($m) { New-Item -ItemType File -Force (Join-Path $dir $m) | Out-Null } }
        Get-ChildItem $dir -Recurse -File | ForEach-Object { $_.IsReadOnly = $false }
        Set-Content -Path $ready -Value $ver
        Write-FtLog $LogPath "Unpacked to $dir"
    }
    $rf = [string]$spec['runFile']
    $targets = @(@(
        if ($rf -match '[\\/]') {
            # Hand-picked main program (x64dbg's launcher, Ventoy2Disk); wildcards cover versioned folders.
            Get-ChildItem -Path (Join-Path $dir ($rf -replace '/', '\')) -File -ErrorAction SilentlyContinue | Select-Object -First 1 | ForEach-Object FullName
        } elseif ($rf) {
            # Just a file name: the shallowest match (MSI images nest it under PFiles64\<Vendor>\...).
            Get-ChildItem $dir -Recurse -File -Filter $rf -ErrorAction SilentlyContinue | Sort-Object { $_.FullName.Split('\').Count } | Select-Object -First 1 | ForEach-Object FullName
        } elseif ($kind -eq 'exe') { Join-Path $dir (Get-FtPortableExeName $Program) }
        elseif ($spec['nested']) { foreach ($nf in @($inst['nestedFiles'])) { if ($nf) { Join-Path $dir (([string]$nf['path']) -replace '/', '\') } } }
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) })
    if (-not $targets) { $targets = @(Get-ChildItem $dir -Filter *.exe -Recurse | Select-Object -First 1 | ForEach-Object FullName) }
    if (-not $targets) { throw "No program file found in $dir" }
    $folders = @($targets | ForEach-Object { Split-Path $_ -Parent } | Select-Object -Unique)
    $mode = if ($spec['console']) { 'console' } elseif ($targets.Count -eq 1) { 'app' } else { 'folder' }
    $runArgs = ([string]$spec['runArgs']).Replace('{dirUrl}', ($dir -replace '\\', '/')).Replace('{dir}', $dir)
    Write-FtLog $LogPath "Mode: $mode  $($targets -join ', ') $runArgs"
    if (-not $NoLaunch) {
        switch ($mode) {
            'console' {
                # Command-line tools (adb, ffmpeg, node): a terminal where they work by name.
                $cmds = ($targets | ForEach-Object { [IO.Path]::GetFileNameWithoutExtension($_) }) -join '  '
                Start-Process cmd.exe -ErrorAction Stop -WorkingDirectory $folders[0] -ArgumentList '/k', "title Free Toolkit - $cmds & set `"PATH=$($folders -join ';');%PATH%`" & echo. & echo   $cmds & echo."
            }
            'app' {
                if ($runArgs) { Start-Process -FilePath $targets[0] -ArgumentList $runArgs -WorkingDirectory $folders[0] -ErrorAction Stop }
                else { Start-Process -FilePath $targets[0] -WorkingDirectory $folders[0] -ErrorAction Stop }
            }
            'folder' {
                # Suites of many tools (Sysinternals, TestDisk): open the folder and let the user pick.
                $open = if ($folders.Count -eq 1) { $folders[0] } else { $dir }
                Start-Process explorer.exe "`"$open`"" -ErrorAction Stop
            }
        }
    }
    return @{ mode = $mode; dir = $dir; targets = $targets }
}

function Clear-FtRunCache([string[]]$Keep) {
    # Removes what "run without installing" unpacked, except folders still in use by a running program.
    $root = Get-FtRunRoot
    if (-not (Test-Path $root)) { return }
    $busy = @(Get-Process | ForEach-Object { try { $_.Path } catch { } } | Where-Object { $_ })
    foreach ($d in Get-ChildItem $root -Directory) {
        if ($Keep -contains $d.FullName) { continue }
        $prefix = $d.FullName + '\'
        if (@($busy | Where-Object { $_.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase) }).Count) { continue }
        Remove-Item $d.FullName -Recurse -Force -ErrorAction SilentlyContinue
    }
}

function Wait-FtMsiIdle([string]$LogPath, [int]$MaxMinutes = 10) {
    # Windows Installer runs one install at a time (Windows Update on a fresh PC often holds it);
    # starting another meanwhile fails with 1618.
    $deadline = (Get-Date).AddMinutes($MaxMinutes); $logged = $false
    while ((Get-Date) -lt $deadline) {
        $m = $null
        if (-not [Threading.Mutex]::TryOpenExisting('Global\_MSIExecute', [ref]$m)) { return }
        $m.Dispose()
        if (-not $logged) { Write-FtLog $LogPath 'Waiting for another installation to finish...'; $logged = $true }
        Start-Sleep -Seconds 5
    }
}

function Invoke-FtInstallerFile($Program, [string]$Type, [string]$File, [string]$Arguments, [string]$LogPath, [string[]]$Frameworks) {
    if ($Type -eq 'msix') {
        if ($Frameworks) {
            Write-FtLog $LogPath "Frameworks: $($Frameworks -join ', ')"
            Add-AppxPackage -Path $File -DependencyPath $Frameworks -ErrorAction Stop
        } else { Add-AppxPackage -Path $File -ErrorAction Stop }
        return 0
    }
    for ($try = 1; ; $try++) {
        Wait-FtMsiIdle $LogPath
        $code = if ($Type -in 'msi', 'wix') {
            $a = if ($Arguments) { $Arguments } else { '/qn /norestart' }
            Invoke-FtProcess (Join-Path $env:WINDIR 'System32\msiexec.exe') ("/i `"$File`" $a") $LogPath
        } else { Invoke-FtProcess $File $Arguments $LogPath }
        if ($code -ne 1618 -or $try -ge 3) { return $code }   # 1618 = another install in progress
        Write-FtLog $LogPath 'Another installation is in progress (1618); retrying'
    }
}

function Invoke-FtFromLocalCopy($Program, [string]$Type, [string]$File, [string]$Arguments, [string]$LogPath, [string[]]$Frameworks) {
    # Copies the installer's folder (with any files it reads from beside it) to an admin-only folder and runs it from there.
    $tmp = New-FtWorkDir
    try {
        Copy-Item -Path (Join-Path (Split-Path $File -Parent) '*') -Destination $tmp -Recurse -Force
        Get-ChildItem $tmp -Recurse -File | ForEach-Object { $_.IsReadOnly = $false }
        Write-FtLog $LogPath "Running from a local copy: $tmp"
        return Invoke-FtInstallerFile $Program $Type (Join-Path $tmp (Split-Path $File -Leaf)) $Arguments $LogPath $Frameworks
    } finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}

function Get-FtWingetPackageRoot { Join-Path $env:ProgramFiles 'WinGet\Packages' }   # portables installed with --scope machine

function New-FtWingetShortcut($Program, [string]$WingetId, [string]$LogPath) {
    # WinGet puts a portable's command on the PATH but makes no Start menu entry: add one, as for portables from the disc.
    $inst = $Program['install']
    if ($inst -and $inst['noShortcut']) { return }
    $dir = Get-ChildItem (Get-FtWingetPackageRoot) -Directory -Filter "${WingetId}_*" -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $dir) { Write-FtLog $LogPath "No folder for $WingetId in $(Get-FtWingetPackageRoot): no shortcut made"; return }
    $main = $null
    if ($inst -and $inst['runFile']) { $main = Get-ChildItem -Path (Join-Path $dir.FullName ($inst['runFile'] -replace '/', '\')) -File -ErrorAction SilentlyContinue | Select-Object -First 1 }
    $exes = @(Get-ChildItem $dir.FullName -Recurse -File -Filter *.exe)
    if (-not $main -and $exes.Count -eq 1) { $main = $exes[0] }
    if (-not $main) {
        # Several programs: the one named after the package (the shortest such name: Godot, not Godot_console).
        $want = ([string]$Program['name'] -replace '[^A-Za-z0-9]', '').ToLowerInvariant()
        if ($want) {
            $main = $exes | Where-Object { ($_.BaseName -replace '[^A-Za-z0-9]', '').ToLowerInvariant().StartsWith($want) } |
                Sort-Object { $_.FullName.Split('\').Count }, { $_.BaseName.Length } | Select-Object -First 1
        }
    }
    if ($main) { New-FtShortcut $Program['name'] $main.FullName; return }
    # A set of tools (TestDisk, Sysinternals): its folder. Most packages have one folder inside the package folder.
    $inner = @(Get-ChildItem $dir.FullName -Directory)
    $open = if ($inner.Count -eq 1 -and -not (Get-ChildItem $dir.FullName -File -Filter *.exe)) { $inner[0] } else { $dir }
    if ($exes) { New-FtShortcut $Program['name'] $open.FullName }
}

function Get-FtWingetId($Program) {
    # Some programs come from the publisher's own page for the disc but are in WinGet too (wingetId).
    $src = $Program['source']
    if (-not $src) { return $null }
    if ($src['type'] -eq 'winget') { return $src['id'] }
    return $src['wingetId']
}

function Install-FtOnline($Program, [string]$WingetId, [string]$LogPath) {
    # Programs that are not on the disc: WinGet downloads them from their official source and checks their hash.
    $wg = Get-FtWinget
    if (-not $wg) { throw 'Not on this disc, and WinGet is not available on this PC' }
    $common = '--accept-source-agreements --accept-package-agreements --disable-interactivity'
    $done = @{ status = 'online'; code = 0; message = 'Downloaded and installed from the official source' }
    $inst = $Program['install']
    if ($inst -and $inst['wingetDownload']) {
        # WinGet lists this setup as a portable program and would only file it away: download it, then run it.
        $tmp = New-FtWorkDir
        try {
            $code = Invoke-FtProcess $wg "download --id `"$WingetId`" --exact --source winget --download-directory `"$tmp`" $common" $LogPath
            if ($code -ne 0) { throw "winget exit code $code" }
            $setup = Get-ChildItem $tmp -Filter *.exe -File | Select-Object -First 1
            if (-not $setup) { throw 'WinGet downloaded no setup file' }
            $code = Invoke-FtProcess $setup.FullName ([string]$inst['args']) $LogPath
            if ($code -notin 0, 3010, 1641) { throw "Installer exit code $code" }
            if ($code -ne 0) { $done.status = 'reboot'; $done.code = $code; $done.message = 'Installed; restart needed' }
            return $done
        } finally { Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue }
    }
    $ask = "install --id `"$WingetId`" --exact --source winget --silent $common"
    if ($inst -and $inst['extraArgs']) { $ask += " --custom `"$($inst['extraArgs'])`"" }   # added to the publisher's own switches, as from the disc
    $code = Invoke-FtProcess $wg $ask $LogPath
    if ($code -eq $script:WingetPortableRefused) {
        Write-FtLog $LogPath 'WinGet installs portable programs from an administrator window only for the whole PC; asking again'
        $code = Invoke-FtProcess $wg "$ask --scope machine" $LogPath
        if ($code -eq 0) { try { New-FtWingetShortcut $Program $WingetId $LogPath } catch { Write-FtLog $LogPath "Shortcut: $($_.Exception.Message)" } }
    }
    if ($code -eq 0) { return $done }
    if ($code -eq -1978335189) { return @{ status = 'already'; code = $code; message = 'Already up to date' } }
    throw "winget exit code $code"
}

function Install-FtProgram($Program, [string]$DiscRoot, [string]$LogPath, [switch]$DryRun, [switch]$AllowOnline) {
    # Returns @{ status = ok|reboot|already|failed|opened|online; code; message }
    $name = $Program['name']
    Write-FtLog $LogPath "=== $name ($($Program['id'])) version $($Program['version'])"
    try {
        if (-not $Program['onDisc']) {
            $src = $Program['source']
            $wingetId = Get-FtWingetId $Program
            if ($wingetId -and -not $AllowOnline) {
                return @{ status = 'needsNet'; code = 0; message = 'Not here and no internet: connect and install again' }
            }
            if ($wingetId) {
                if ($DryRun) { return @{ status = 'online'; code = 0; message = 'dry run: winget install' } }
                return (Install-FtOnline $Program $wingetId $LogPath)
            }
            $url = if ($Program['homepage']) { $Program['homepage'] } else { $src['url'] }
            if (-not $DryRun -and $url) { Start-Process explorer.exe $url }
            return @{ status = 'opened'; code = 0; message = 'Opened the official download page' }
        }

        # Setups that only download (rustup) cannot work offline: say so instead of failing.
        if ($Program['install'] -and $Program['install']['needsInternet'] -and -not $AllowOnline) {
            return @{ status = 'needsNet'; code = 0; message = 'This setup downloads its files: connect to the internet and install again' }
        }
        # MSI custom actions written in VBScript (MySQL) fail with 2738 once Windows' optional VBScript is removed.
        if ($Program['install'] -and $Program['install']['needsVBScript'] -and -not (Test-Path (Join-Path $env:WINDIR 'System32\vbscript.dll'))) {
            throw 'This setup needs VBScript: turn it on in Settings > System > Optional features > VBSCRIPT, then install again'
        }
        $file = Join-Path $DiscRoot ($Program['file'] -replace '/', '\')
        if (-not (Test-Path -LiteralPath $file)) { throw "File missing on disc: $($Program['file'])" }
        Test-FtPackageFile $Program $file
        $inst = $Program['install']
        foreach ($x in @($inst['extraFiles'])) {
            # Files the setup reads from its own folder (e.g. Bitwarden's full package): must be intact too.
            if ($x -and (Get-FtSha256 (Join-Path $DiscRoot ($x['file'] -replace '/', '\'))) -ne $x['sha256']) { throw "SHA256 mismatch: $($x['file'])" }
        }
        $type = [string]$inst['type']
        $argsText = ("$($inst['args']) $($inst['extraArgs'])".Trim()).Replace('{disc}', $DiscRoot.TrimEnd('\'))   # e.g. a control script shipped on the disc
        if ($DryRun) { Write-FtLog $LogPath "DRY RUN $type $file $argsText"; return @{ status = 'ok'; code = 0; message = "dry run: $type $argsText" } }

        $code = 0
        switch ($type) {
            'portable' {
                $tmp = New-FtWorkDir
                $exeName = Get-FtPortableExeName $Program
                Copy-Item -LiteralPath $file -Destination (Join-Path $tmp $exeName)
                Install-FtPortable $Program $tmp @($exeName) $Program['version'] $LogPath
                Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
            }
            'zip' {
                $tmp = New-FtWorkDir
                [IO.Compression.ZipFile]::ExtractToDirectory($file, $tmp)
                $nested = [string]$inst['nestedType']
                $paths = @($inst['nestedFiles'] | Where-Object { $_ } | ForEach-Object { [string]$_['path'] })
                if ($nested -eq 'portable' -or -not $nested) {
                    Install-FtPortable $Program $tmp $paths $Program['version'] $LogPath
                } else {
                    $target = Join-Path $tmp ($paths | Select-Object -First 1)
                    $code = Invoke-FtInstallerFile $Program $nested $target $argsText $LogPath
                }
                Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
            }
            default {
                # Interactive setups (FreeFileSync: silent mode is paid-only) run their normal wizard.
                if (-not $argsText -and $type -ne 'msix' -and -not $inst['interactive']) { throw "No silent switch known for this $type installer" }
                $fw = @(foreach ($f in @($inst['frameworks'])) {
                        if (-not $f) { continue }
                        $fp = Join-Path $DiscRoot ($f['file'] -replace '/', '\')
                        if ((Get-FtSha256 $fp) -ne $f['sha256']) { throw "SHA256 mismatch: $($f['file'])" }
                        $fp
                    })
                $okFirst = @($inst['successCodes'] | Where-Object { $null -ne $_ } | ForEach-Object { [int64]$_ }) + @($inst['alreadyInstalledCodes'] | Where-Object { $null -ne $_ } | ForEach-Object { [int64]$_ })
                if ($okFirst.Count -eq 0) { $okFirst = @(0, 3010, 1641) }
                $onDiscMedia = $false
                try { $onDiscMedia = ([IO.DriveInfo]::new([IO.Path]::GetPathRoot($file))).DriveType -eq 'CDRom' } catch { }
                if ($inst['copyLocal'] -and $type -ne 'msix') {
                    $code = Invoke-FtFromLocalCopy $Program $type $file $argsText $LogPath $fw
                } else {
                    $code = Invoke-FtInstallerFile $Program $type $file $argsText $LogPath $fw
                    # Some setups unpack next to themselves (Chrome Canary: exit 109) and fail on a read-only disc:
                    # retry once from a copy on the hard disk.
                    if ($onDiscMedia -and $type -notin 'msi', 'wix', 'msix' -and $okFirst -notcontains [int64]$code -and $code -ne 1618) {
                        Write-FtLog $LogPath "Exit code $code from the read-only disc; retrying from a local copy"
                        $code = Invoke-FtFromLocalCopy $Program $type $file $argsText $LogPath $fw
                    }
                }
            }
        }
        Write-FtLog $LogPath "exit code $code"
        $already = @($inst['alreadyInstalledCodes']) | Where-Object { $null -ne $_ -and [int64]$_ -eq [int64]$code }
        if ($already) { return @{ status = 'already'; code = $code; message = 'Already installed' } }
        $okCodes = @($inst['successCodes'] | Where-Object { $null -ne $_ } | ForEach-Object { [int64]$_ })
        if ($okCodes.Count -eq 0) { $okCodes = @(0, 3010, 1641) }
        if ($okCodes -notcontains [int64]$code) { throw "Installer exit code $code" }
        if ($code -eq 3010 -or $code -eq 1641) { return @{ status = 'reboot'; code = $code; message = 'Installed; restart needed' } }
        return @{ status = 'ok'; code = $code; message = 'Installed' }
    } catch {
        Write-FtLog $LogPath "FAILED: $($_.Exception.Message)"
        return @{ status = 'failed'; code = -1; message = $_.Exception.Message }
    }
}

function Get-FtInstallOrder($Programs) {
    # Runtimes first, then everything else in catalog order, but never before something it requires.
    $first = @($Programs | Where-Object { $script:FirstRunIds -contains $_['id'] } | Sort-Object { [array]::IndexOf($script:FirstRunIds, $_['id']) })
    # Setups that stop to ask something (Equalizer APO's device picker) go last, so they don't hold up the rest.
    $rest = @($Programs | Where-Object { $script:FirstRunIds -notcontains $_['id'] } |
            Sort-Object { if ($_['install'] -and $_['install']['interactive']) { 1 } else { 0 } }, { [int]$_['order'] })
    $byId = @{}; foreach ($p in $Programs) { $byId[$p['id']] = $p }
    $out = New-Object System.Collections.Generic.List[object]
    $done = @{}
    $visit = {
        param($p)
        if ($done[$p['id']]) { return }
        $done[$p['id']] = $true
        foreach ($r in @($p['requires'])) { if ($r -and $byId[$r]) { & $visit $byId[$r] } }
        $out.Add($p)
    }
    foreach ($p in @($first + $rest)) { & $visit $p }
    return $out.ToArray()
}

function Resolve-FtQueue($Selected, $AllPrograms, $Apps) {
    # Adds what the selected programs require (recursively) unless it is already installed.
    # Returns the install order; added programs carry 'requiredBy' (names) for the queue display.
    $byId = @{}; foreach ($p in $AllPrograms) { $byId[$p['id']] = $p }
    $picked = [ordered]@{}; foreach ($p in $Selected) { $picked[$p['id']] = $p }
    $requiredBy = @{}
    $stack = New-Object System.Collections.Stack
    foreach ($p in $Selected) { $stack.Push($p) }
    while ($stack.Count) {
        $p = $stack.Pop()
        foreach ($r in @($p['requires'])) {
            if (-not $r -or -not $byId[$r]) { continue }
            if (-not $requiredBy[$r]) { $requiredBy[$r] = New-Object System.Collections.Generic.List[string] }
            if (-not $requiredBy[$r].Contains([string]$p['name'])) { $requiredBy[$r].Add([string]$p['name']) }
            if ($picked.Contains($r)) { continue }
            if ($Apps -and (Find-FtInstalled $byId[$r] $Apps)) { continue }
            $picked[$r] = $byId[$r]; $stack.Push($byId[$r])
        }
    }
    $list = @(Get-FtInstallOrder @($picked.Values))
    foreach ($p in $list) {
        [void]$p.Remove('requiredBy')
        if ($requiredBy[$p['id']] -and -not ($Selected | Where-Object { $_['id'] -eq $p['id'] })) { $p['requiredBy'] = @($requiredBy[$p['id']]) }
    }
    return $list
}

function Test-FtDisc([string]$DiscRoot, [scriptblock]$OnProgress) {
    # Checks every file against SHA256SUMS.txt, and the packages the catalog names against the catalog when the list does not have
    # them. Returns @{ total; ok; bad = @(paths); missing = @(paths) }
    $sums = Join-Path $DiscRoot 'SHA256SUMS.txt'
    $lines = @(if (Test-Path -LiteralPath $sums) { [IO.File]::ReadAllLines($sums, [Text.Encoding]::UTF8) | Where-Object { $_ -match '^[0-9a-f]{64}  ' } })
    $res = @{ total = 0; ok = 0; bad = @(); missing = @() }
    if (-not $lines.Count) { $res.missing += 'SHA256SUMS.txt'; $res.total = 1 }   # saving to a stick was cut off: never "intact"
    $listed = @{}; foreach ($l in $lines) { $listed[$l.Substring(66)] = $true }
    $programs = try { @((Read-FtCatalog $DiscRoot)['programs']) } catch { @() }
    $lines += @(foreach ($p in $programs) { if ($p -and $p['onDisc']) { foreach ($f in Get-FtSavedRefs $p) { if (-not $listed[$f['file']]) { "$($f['sha256'])  $($f['file'])" } } } })
    $res.total += $lines.Count
    $i = 0
    foreach ($l in $lines) {
        $i++
        $hash = $l.Substring(0, 64); $rel = $l.Substring(66)
        $path = Join-Path $DiscRoot ($rel -replace '/', '\')
        if ($OnProgress) { & $OnProgress $i $lines.Count $rel }
        if (-not (Test-Path -LiteralPath $path)) { $res.missing += $rel; continue }
        if ((Get-FtSha256 $path) -eq $hash) { $res.ok++ } else { $res.bad += $rel }
    }
    return $res
}

# ------------------------------------------------------------------ saving programs to a USB stick
# <target>\FreeToolkit gets this window, a catalog and the chosen programs, and then works like the disc, without internet.
# Every program has a folder named after its content (packages\<id>-<hash>), and folders the catalog no longer names are removed
# last: pulling the stick out half way leaves what was there before in working order.

function ConvertTo-FtPlain($Object) {
    # A copy made of dictionaries and arrays only, like what Read-FtCatalog returns.
    $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $ser.MaxJsonLength = [int]::MaxValue
    return , $ser.DeserializeObject((ConvertTo-Json $Object -Depth 12 -Compress))
}

function Write-FtCatalog($Catalog, [string]$Root) {
    $f = Join-Path $Root 'catalog.json'
    [IO.File]::WriteAllText("$f.new", (ConvertTo-Json $Catalog -Depth 14 -Compress), (New-Object Text.UTF8Encoding $false))
    Move-Item -LiteralPath "$f.new" -Destination $f -Force
}

function Resolve-FtSaveTarget([string]$Folder, [string]$DiscRoot) {
    # Where to save when the user picks $Folder. Returns @{ path } or @{ error = taken|inside|readonly }.
    $mediumOf = { param($d) try { [string](Read-FtCatalog $d)['medium'] } catch { '' } }
    $path = if ((Test-Path -LiteralPath (Join-Path $Folder 'catalog.json')) -and (& $mediumOf $Folder) -in 'usb', 'online') { $Folder } else { Join-Path $Folder 'FreeToolkit' }
    $path = [IO.Path]::GetFullPath($path).TrimEnd('\'); $root = [IO.Path]::GetFullPath($DiscRoot).TrimEnd('\')
    $same = $path -eq $root
    if (-not $same -and ($path + '\').StartsWith($root + '\', [StringComparison]::OrdinalIgnoreCase)) { return @{ error = 'inside' } }
    # Never write into a folder that is not ours.
    if ((Test-Path -LiteralPath $path) -and @(Get-ChildItem -LiteralPath $path -Force | Where-Object { $_.Name -notin 'catalog.json.new', '.freetoolkit-write' } | Select-Object -First 1).Count) {
        $m = & $mediumOf $path
        if ($m -ne 'usb' -and -not ($same -and $m -eq 'online')) { return @{ error = 'taken' } }
    }
    try {
        New-Item -ItemType Directory -Force $path -ErrorAction Stop | Out-Null
        $probe = Join-Path $path '.freetoolkit-write'; [IO.File]::WriteAllText($probe, ''); [IO.File]::Delete($probe)
    } catch { return @{ error = 'readonly' } }
    return @{ path = $path; same = $same }
}

function Get-FtSavedRefs($Program) {
    # Every file of a program that the catalog names with a hash.
    $inst = $Program['install']; $pp = $Program['portable']
    return @(@($Program) + @(if ($inst) { @($inst['extraFiles']) + @($inst['frameworks']) }) + @(if ($pp -and $pp['file']) { $pp }) | Where-Object { $_ -and $_['file'] })
}

function Test-FtSaved($Program, [string]$Root, [switch]$Intact) {
    # -Intact: read the files too, so that saving again repairs a damaged one.
    if (-not $Program -or -not $Program['onDisc']) { return $false }
    foreach ($r in Get-FtSavedRefs $Program) {
        $f = Join-Path $Root ($r['file'] -replace '/', '\')
        if (-not (Test-Path -LiteralPath $f)) { return $false }
        if ($Intact) { try { if ((Get-FtSha256 $f) -ne $r['sha256']) { return $false } } catch { return $false } }
    }
    return $true
}

function Copy-FtChecked([string]$From, [string]$To, [string]$Sha256) {
    $len = (Get-Item -LiteralPath $From).Length
    $d = try { New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($To)) } catch { $null }
    if ($d -and $d.IsReady) {
        if ($d.DriveFormat -eq 'FAT32' -and $len -ge 4GB) { throw 'This file is larger than 4 GB, which a FAT32 stick cannot hold: format the stick as exFAT' }
        if ($d.AvailableFreeSpace -lt $len + 20MB) { throw "Not enough space: needs $([Math]::Ceiling($len / 1MB)) MB, $([Math]::Floor($d.AvailableFreeSpace / 1MB)) MB free" }
    }
    New-Item -ItemType Directory -Force (Split-Path $To -Parent) | Out-Null
    Copy-Item -LiteralPath $From -Destination $To -Force -ErrorAction Stop
    (Get-Item -LiteralPath $To).IsReadOnly = $false
    if ((Get-FtSha256 $To) -ne $Sha256) { throw "The copy differs from the original: $(Split-Path $To -Leaf)" }
}

function Get-FtWingetVersion([string]$Winget, [string]$Id) {
    # The newest version, or $null when WinGet's answer is not understood (it speaks the language of Windows): then the file is fetched again.
    $out = & $Winget show --id $Id --exact --source winget --accept-source-agreements --disable-interactivity 2>$null | Out-String
    if ($out -match '(?m)^Version:\s*(\S.*?)\s*$') { return $Matches[1] }
    return $null
}

function Get-FtDownload([string]$Winget, [string]$Id, [string]$Dir, [string]$LogPath) {
    # Same order as the disc build: the 64-bit setup for the whole PC first, then whatever the package offers.
    $code = 0
    foreach ($extra in '--architecture x64 --scope machine', '--architecture x64', '--scope machine', '') {
        if (Test-Path $Dir) { Remove-Item -LiteralPath $Dir -Recurse -Force }
        New-Item -ItemType Directory $Dir | Out-Null
        $code = Invoke-FtProcess $Winget "download --id `"$Id`" --exact --source winget --download-directory `"$Dir`" --skip-dependencies --accept-source-agreements --accept-package-agreements --disable-interactivity $extra".Trim() $LogPath
        $yaml = Get-ChildItem -LiteralPath $Dir -Filter *.yaml -File | Select-Object -First 1
        $file = Get-ChildItem -LiteralPath $Dir -File | Where-Object { $_.Extension -ne '.yaml' } | Select-Object -First 1
        if ($code -eq 0 -and $yaml -and $file) { return @{ file = $file.FullName; manifest = Read-FtManifest $yaml.FullName } }
    }
    throw "winget exit code $code"
}

function Save-FtProgram($Program, [string]$DiscRoot, [string]$Target, $Old, [string[]]$CatalogIds, [string]$LogPath, [switch]$Refresh) {
    # Puts one program on the stick. $Old: its entry there, if any. -Refresh: the window runs from that same stick, so there is
    # nothing to copy from and WinGet is asked for a newer version. Returns @{ status = saved|kept|site|failed; message; program }
    # (Save-FtSelection adds partial: saved, but not something it needs).
    Write-FtLog $LogPath "=== Save $($Program['name']) ($($Program['id']))"
    $safe = [string]$Program['safeId']; $work = $null
    $staging = Join-Path $Target "packages\_new_$safe"
    try {
        $has = Test-FtSaved $Old $Target -Intact
        if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force }
        $new = ConvertTo-FtPlain $Program
        [void]$new.Remove('requiredBy')
        if ($Program['onDisc'] -and -not $Refresh) {
            # An older disc must not replace a newer version that was downloaded to the stick.
            if ($has -and ($Old['sha256'] -eq $Program['sha256'] -or (Compare-FtVersion $Old['version'] $Program['version']) -gt 0)) { return @{ status = 'kept'; message = [string]$Old['version']; program = $Old } }
            $dirName = "$safe-$($Program['sha256'].Substring(0, 8))"
            $from = (Split-Path ($Program['file'] -replace '/', '\') -Parent) -replace '\\', '/'
            foreach ($r in Get-FtSavedRefs $new) {
                $inner = ([string]$r['file']).Substring($from.Length + 1)
                Copy-FtChecked (Join-Path $DiscRoot ($r['file'] -replace '/', '\')) (Join-Path $staging ($inner -replace '/', '\')) $r['sha256']
                $r['file'] = "packages/$dirName/$inner"
            }
        } else {
            $id = Get-FtWingetId $Program
            if (-not $id) { return $(if ($has) { @{ status = 'kept'; message = [string]$Old['version']; program = $Old } } else { @{ status = 'site'; message = [string]$Program['source']['url'] } }) }
            $wg = Get-FtWinget
            if (-not $wg) { throw 'WinGet is not available on this PC' }
            if ($has) {
                $latest = Get-FtWingetVersion $wg $id
                if ($latest -and $latest -eq $Old['version']) { return @{ status = 'kept'; message = $latest; program = $Old } }
            }
            $work = New-FtWorkDir
            $dl = Get-FtDownload $wg $id (Join-Path $work 'd') $LogPath
            $m = $dl.manifest; $first = @($m.Installers)[0]
            $sha = Get-FtSha256 $dl.file
            if ($sha -ne ([string]$first.InstallerSha256).ToLowerInvariant()) { throw "SHA256 mismatch: manifest $($first.InstallerSha256) file $sha" }
            $hand = $Program['handSet']
            $inst = Get-InstallSpec $m $dl.file
            if ($hand -and $hand['install']) { foreach ($k in $hand['install'].Keys) { $inst[$k] = $hand['install'][$k] } }
            $kind = if ($inst.type -eq 'zip') { [string]$inst.nestedType } else { [string]$inst.type }
            if (-not $inst.args -and -not $inst['interactive'] -and $kind -notin '', 'portable', 'msix', 'appx') { throw "No silent switch known for this $kind installer" }
            $inst.Remove('warning')
            $detect = if ($hand -and $hand['detect']) { $hand['detect'] } else { Get-DetectSpec $m $Program['name'] }
            $name = Split-Path $dl.file -Leaf
            $dirName = "$safe-$($sha.Substring(0, 8))"
            Copy-FtChecked $dl.file (Join-Path $staging $name) $sha
            if ($inst.type -eq 'msix') {
                $app = Get-MsixInfo $dl.file
                if (-not $app) { throw 'This MSIX package has no readable manifest' }
                $detect['packageNames'] = @(Get-MsixIdentityName $dl.file)
                $inst.frameworks = @(foreach ($n in $app.frameworks) {
                        $fw = @(Get-MsixFrameworkFiles $n $(if ($app.arch -eq 'x86') { 'x86' } else { 'x64' }) (Join-Path $work 'fw'))
                        if (-not $fw -and $script:MsixFrameworkSources[$n]) { throw "$n, which it needs, could not be downloaded" }
                        if (-not $fw) { Write-FtLog $LogPath "Also needs $n, which has no known source" }
                        foreach ($f in $fw) {
                            $h = Get-FtSha256 $f.FullName
                            Copy-FtChecked $f.FullName (Join-Path $staging "frameworks\$($f.Name)") $h
                            @{ file = "packages/$dirName/frameworks/$($f.Name)"; sha256 = $h }
                        }
                    })
            }
            $requires = @(@(if ($hand) { $hand['requires'] }) + @(Get-DependencyIds $m) | Where-Object { $_ } | ForEach-Object { if ($script:DepAliases[$_]) { $script:DepAliases[$_] } else { $_ } } | Select-Object -Unique | Where-Object { $_ -ne $Program['id'] })
            $unknown = @($requires | Where-Object { $CatalogIds -notcontains $_ })
            if ($unknown) { Write-FtLog $LogPath "Also needs, but not in the list of programs: $($unknown -join ', ')" }
            $add = @{ onDisc = $true; version = [string]$m.PackageVersion; file = "packages/$dirName/$name"; sha256 = $sha; size = (Get-Item -LiteralPath $dl.file).Length
                signature = Get-FileSignatureInfo $dl.file; publisher = [string]$m.Publisher; homepage = [string]$(if ($m.PackageUrl) { $m.PackageUrl } else { $m.PublisherUrl }); licenseUrl = [string]$m.LicenseUrl
                install = $inst; detect = $detect; requires = @($requires | Where-Object { $CatalogIds -contains $_ }) }
            if ($hand -and $hand['portable'] -and $inst.type -in 'msi', 'wix') { $add.portable = $hand['portable'] } else { [void]$new.Remove('portable') }
            $add = ConvertTo-FtPlain $add
            foreach ($k in $add.Keys) { $new[$k] = $add[$k] }
        }
        $final = Join-Path $Target "packages\$dirName"
        if (Test-Path -LiteralPath $final) { Remove-Item -LiteralPath $final -Recurse -Force }   # ours and incomplete: a complete one is kept above
        Move-Item -LiteralPath $staging -Destination $final -ErrorAction Stop
        Write-FtLog $LogPath "Saved version $($new['version']) in $dirName"
        return @{ status = 'saved'; message = [string]$new['version']; program = $new }
    } catch {
        Write-FtLog $LogPath "FAILED: $($_.Exception.Message)"
        if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force -ErrorAction SilentlyContinue }
        return @{ status = 'failed'; message = $_.Exception.Message }
    } finally { if ($work) { Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue } }
}

function Save-FtSelection($Selected, $Catalog, [string]$DiscRoot, [string]$Target, [string]$LogPath, [scriptblock]$OnStart, [scriptblock]$OnDone, [scriptblock]$OnCheck, [scriptblock]$ShouldStop) {
    # Saves the selected programs and what they need. Calls OnStart(index), OnDone(index, result) and OnCheck(number, total).
    # Returns @{ damaged = @(files); stopped }.
    $same = [IO.Path]::GetFullPath($Target).TrimEnd('\') -eq [IO.Path]::GetFullPath($DiscRoot).TrimEnd('\')
    $old = if (Test-Path -LiteralPath (Join-Path $Target 'catalog.json')) { Read-FtCatalog $Target } else { $null }
    $entries = [ordered]@{}
    foreach ($p in $Catalog['programs']) {
        # Not on the stick until saved: without the files it had where this window runs from.
        $e = ConvertTo-FtPlain $p
        [void]$e.Remove('requiredBy')
        if (-not ($same -and $p['onDisc'])) { $e['onDisc'] = $false; foreach ($k in 'file', 'sha256', 'signature', 'portable', 'icon') { [void]$e.Remove($k) } }
        if ($p['icon']) { $e['icon'] = $p['icon'] }
        $entries[$p['id']] = $e
    }
    if ($old) { foreach ($p in $old['programs']) { if ($p['onDisc']) { $entries[$p['id']] = $p } } }
    $out = ConvertTo-FtPlain @{ schema = 1; name = $Catalog['name']; release = $Catalog['release']; built = (Get-Date).ToString('s'); profile = $Catalog['profile']; edition = 'personal'; medium = 'usb'
        pages = $Catalog['pages']; profiles = $Catalog['profiles']; alternatives = $Catalog['alternatives']; extensions = $Catalog['extensions'] }
    $write = { $out['programs'] = @($entries.Values); Write-FtCatalog $out $Target }

    # The catalog first: it marks the folder as ours if the rest is cut off. The list of hashes is written last, and until then there is none.
    & $write
    Remove-Item -LiteralPath (Join-Path $Target 'SHA256SUMS.txt') -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force (Join-Path $Target 'packages'), (Join-Path $Target 'tools') | Out-Null
    if (-not $same) {
        foreach ($f in Get-ChildItem -LiteralPath (Join-Path $DiscRoot 'app') -Recurse -File) {
            $to = Join-Path $Target ('app' + $f.FullName.Substring((Join-Path $DiscRoot 'app').Length))
            Copy-FtChecked $f.FullName $to (Get-FtSha256 $f.FullName)
        }
        foreach ($rel in 'Start.cmd', 'tools\update-all.cmd') { Copy-FtChecked (Join-Path $DiscRoot $rel) (Join-Path $Target $rel) (Get-FtSha256 (Join-Path $DiscRoot $rel)) }
    }
    $text = @(
        'حقيبة البرامج الحرّة — نسخة محفوظة على ذاكرة USB', '', 'شغّل Start.cmd ووافق على صلاحيات المسؤول، ثم اختر البرامج واضغط «تثبيت». تُثبَّت البرامج المحفوظة هنا دون إنترنت.',
        'هذه النسخة لأجهزتك أنت، لأن رخص بعض البرامج لا تسمح بتوزيعها.', 'زر «التحقق من سلامة الملفات» يكشف الملفات التالفة. لكنه لا يحميك إذا عدّل أحد الملفات عمدًا، فلا تشغّلها من ذاكرة مرّت على جهاز لا تثق به.', '',
        'Free Toolkit: saved to a USB stick', '', 'Run Start.cmd, allow administrator rights, pick programs and press "Install". The programs saved here install without internet.',
        'This copy is for your own PCs: the licenses of some programs do not allow passing them on.', '"Check the files" finds damaged files. It does not protect you from someone who changed them on purpose, so do not run it from a stick that was in a PC you do not trust.')
    [IO.File]::WriteAllText((Join-Path $Target 'اقرأني.txt'), ($text -join "`r`n") + "`r`n", (New-Object Text.UTF8Encoding $true))

    $ids = @($Catalog['programs'] | ForEach-Object { $_['id'] })
    $byId = @{}; foreach ($p in $Catalog['programs']) { $byId[$p['id']] = $p }
    $planned = @{}; foreach ($p in $Selected) { $planned[$p['id']] = $true }
    $results = @{}   # every program is saved once, whoever asks for it
    $stopped = $false; $i = 0
    foreach ($p in $Selected) {
        if ($ShouldStop -and (& $ShouldStop)) { $stopped = $true; break }
        if ($OnStart) { & $OnStart $i }
        if (-not $results[$p['id']]) { $results[$p['id']] = Save-FtProgram $p $DiscRoot $Target $entries[$p['id']] $ids $LogPath -Refresh:$same }
        $r = $results[$p['id']]
        # What it needs (Visual C++, .NET, Java) goes along; WinGet tells only now.
        $with = @(); $seen = @{}; $todo = New-Object Collections.Queue
        if ($r.program) { $entries[$p['id']] = $r.program; foreach ($d in @($r.program['requires'])) { if ($d) { $todo.Enqueue($d) } } }
        while ($todo.Count) {
            $d = $todo.Dequeue()
            if ($seen[$d] -or -not $byId[$d]) { continue }
            $seen[$d] = $true
            if (-not $results[$d]) {
                $results[$d] = Save-FtProgram $byId[$d] $DiscRoot $Target $entries[$d] $ids $LogPath -Refresh:$same
                if ($results[$d].program) { $entries[$d] = $results[$d].program; if (-not $planned[$d]) { $with += [string]$byId[$d]['name'] } }
            }
            $rd = $results[$d]
            if ($rd.program) { foreach ($x in @($rd.program['requires'])) { if ($x) { $todo.Enqueue($x) } } }
            elseif ($r.program -and -not (Test-FtSaved $entries[$d] $Target)) { $r.status = 'partial'; $r.message = "$($byId[$d]['name']), which it needs, was not saved: $($rd.message)" }
        }
        if ($r.program) { & $write }
        $r.with = $with
        if ($OnDone) { & $OnDone $i $r }
        $i++
    }

    # Folders of older versions: only names this function makes, and only when the catalog does not use them.
    $used = @{}; foreach ($e in $entries.Values) { if ($e['onDisc']) { foreach ($f in Get-FtSavedRefs $e) { $used[($f['file'] -split '/')[1]] = $true } } }
    foreach ($d in Get-ChildItem -LiteralPath (Join-Path $Target 'packages') -Directory) {
        if (-not $used[$d.Name] -and $d.Name -match '^_new_|-[0-9a-f]{8}$') { Remove-Item -LiteralPath $d.FullName -Recurse -Force }
    }
    # Read everything back: the list of hashes, and a check of what was saved before.
    $known = @{}; foreach ($e in $entries.Values) { if ($e['onDisc']) { foreach ($f in Get-FtSavedRefs $e) { $known[$f['file']] = $f['sha256'] } } }
    $skip = Get-FtRootLength $Target
    $files = @(Get-ChildItem -LiteralPath $Target -Recurse -File | Where-Object { $_.Name -ne 'SHA256SUMS.txt' } | ForEach-Object { $_.FullName.Substring($skip) -replace '\\', '/' } | Sort-Object)
    $damaged = @(); $n = 0
    $sums = foreach ($rel in $files) {
        $n++; if ($OnCheck) { & $OnCheck $n $files.Count }
        $h = Get-FtSha256 (Join-Path $Target ($rel -replace '/', '\'))
        if ($known[$rel] -and $known[$rel] -ne $h) { $damaged += $rel; $h = $known[$rel] }
        "$h  $rel"
    }
    [IO.File]::WriteAllLines((Join-Path $Target 'SHA256SUMS.txt'), [string[]]@($sums), (New-Object Text.UTF8Encoding $false))
    Write-FtLog $LogPath "Save finished. Damaged files: $($damaged.Count)"
    return @{ damaged = $damaged; stopped = $stopped }
}
