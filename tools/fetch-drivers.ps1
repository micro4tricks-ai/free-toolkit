#requires -Version 7
<#
  Offline network + sound drivers for the disc (Snappy Driver Installer Origin driver packs).

  A freshly installed Windows often has no driver for the network card (no internet to fetch one)
  or the sound card. This fetches SDIO with only its LAN / Wi-Fi / Bluetooth / sound driver packs and
  their indexes from the official SDIO torrent, and assembles <BuildRoot>\drivers-sdio\SDIO, which
  build.ps1 copies to the disc as drivers\SDIO. The UI's "Network & sound drivers" button runs it.

  The torrent is the publisher's only distribution channel for driver packs. aria2 checks every
  piece against the torrent's SHA-1 hashes; seeding stops as soon as the download completes.

  Usage: pwsh ./tools/fetch-drivers.ps1 [-BuildRoot C:\FreeToolkit-build]
#>
param([string]$BuildRoot = $(if ($env:FREETOOLKIT_BUILD) { $env:FREETOOLKIT_BUILD } else { 'C:\FreeToolkit-build' }), [switch]$SkipDownload)
$ErrorActionPreference = 'Stop'

# Driver pack name prefixes (DP_<name>_<date>.7z). Network first, then sound.
$Packs = @(
    'DP_LAN_Intel_', 'DP_LAN_Others_', 'DP_LAN_Realtek-NT_', 'DP_Net_SDIO01_', 'DP_WLAN-WiFi_', 'DP_wBluetooth_', 'DP_Bluetooth_SDIO01_',
    'DP_Sound_CMedia_', 'DP_Sound_Conexant_', 'DP_Sound_Creative_', 'DP_Sound_IDT_', 'DP_Sound_Intel_', 'DP_Sound_Others_',
    'DP_Sound_VIA_', 'DP_Sound_Thesycon_', 'DP_Sounds_HDMI_', 'DP_Sounds_Realtek_2', 'DP_Sounds_Realtek_DCH_',
    'DP_Media_SDIO01_', 'DP_Media-intel_SDIO01_', 'DP_Media-realtek_SDIO01_'
)
# Application files not needed on the disc. The disc runs SDIO-XP: the same app without the torrent client,
# so it never opens network ports (no firewall prompt) and works on Windows XP to 11.
$SkipApp = '^(del_old_driverpacks\.bat|autorun\.inf|SDIOTranslationTool\.exe|SDIO_(x64_)?R\d+\.exe|SDIO_auto\.bat|scripts/.*)$'

$work = Join-Path $BuildRoot 'sdio-torrent'
$final = Join-Path $BuildRoot 'drivers-sdio\SDIO'
New-Item -ItemType Directory -Force $work | Out-Null

# 1. aria2 (official GitHub build through WinGet, hash-checked by WinGet) — kept in the build folder, not installed.
$aria = Get-ChildItem (Join-Path $BuildRoot 'tools\aria2') -Recurse -Filter aria2c.exe -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $aria) {
    $dl = Join-Path $BuildRoot 'tools\aria2-dl'
    & winget download --id aria2.aria2 --exact --source winget --download-directory $dl --accept-source-agreements --accept-package-agreements --disable-interactivity | Out-Null
    Expand-Archive (Get-ChildItem $dl -Filter *.zip | Select-Object -First 1).FullName (Join-Path $BuildRoot 'tools\aria2') -Force
    Remove-Item $dl -Recurse -Force
    $aria = Get-ChildItem (Join-Path $BuildRoot 'tools\aria2') -Recurse -Filter aria2c.exe | Select-Object -First 1
}

# 2. The current update torrent from the official site.
$torrent = Join-Path $work 'SDIO_Update.torrent'
Invoke-WebRequest 'https://www.glenn.delahoy.com/downloads/sdio/SDIO_Update.torrent' -OutFile $torrent -Headers @{ 'User-Agent' = 'Mozilla/5.0 FreeToolkit-Builder' }

# 3. List the torrent's files (minimal bencode reader).
function Read-Bencode([byte[]]$d, [ref]$i) {
    $c = [char]$d[$i.Value]
    if ($c -eq 'i') { $j = [Array]::IndexOf($d, [byte][char]'e', $i.Value); $v = [long][Text.Encoding]::ASCII.GetString($d, $i.Value + 1, $j - $i.Value - 1); $i.Value = $j + 1; return $v }
    if ($c -eq 'l') { $i.Value++; $l = [Collections.Generic.List[object]]::new(); while ([char]$d[$i.Value] -ne 'e') { $l.Add((Read-Bencode $d $i)) }; $i.Value++; return , $l }
    if ($c -eq 'd') { $i.Value++; $h = @{}; while ([char]$d[$i.Value] -ne 'e') { $k = [Text.Encoding]::UTF8.GetString((Read-Bencode $d $i)); $h[$k] = Read-Bencode $d $i }; $i.Value++; return $h }
    $colon = [Array]::IndexOf($d, [byte][char]':', $i.Value); $n = [int][Text.Encoding]::ASCII.GetString($d, $i.Value, $colon - $i.Value)
    $bytes = [byte[]]::new($n); [Array]::Copy($d, $colon + 1, $bytes, 0, $n); $i.Value = $colon + 1 + $n; return , $bytes
}
$pos = 0; $meta = Read-Bencode ([IO.File]::ReadAllBytes($torrent)) ([ref]$pos)
$root = [Text.Encoding]::UTF8.GetString($meta.info.name)
$files = for ($k = 0; $k -lt $meta.info.files.Count; $k++) {
    $f = $meta.info.files[$k]
    [pscustomobject]@{ Index = $k + 1; Length = $f.length; Path = (@($f.path | ForEach-Object { [Text.Encoding]::UTF8.GetString($_) }) -join '/') }
}
$wanted = @($files | Where-Object {
        $name = Split-Path $_.Path -Leaf
        if ($_.Path -match '^(drivers|indexes/SDIO)/') { [bool]($Packs | Where-Object { $name.StartsWith($_) }) }
        else { $true }   # the application, its languages and themes (small)
    } | Where-Object { $_.Path -notmatch $SkipApp })
Write-Host ("Selected {0} files, {1:N2} GB" -f $wanted.Count, (($wanted | Measure-Object Length -Sum).Sum / 1GB))

# 4. Download (resumes and re-verifies whatever is already there), no seeding afterwards.
if (-not $SkipDownload) {
& $aria.FullName "--select-file=$(($wanted.Index | Sort-Object) -join ',')" "--dir=$work" '--seed-time=0' '--file-allocation=none' `
    '--bt-max-peers=80' '--summary-interval=0' '--console-log-level=warn' '--check-integrity=true' $torrent
if ($LASTEXITCODE -ne 0) { throw "aria2 failed with exit code $LASTEXITCODE" }
}

# 5. Assemble a clean folder with only the selected files (torrent pieces spill into neighbouring packs).
if (Test-Path $final) { Remove-Item $final -Recurse -Force }
foreach ($f in $wanted) {
    $src = Join-Path $work ($root + '/' + $f.Path)
    $dst = Join-Path $final $f.Path
    if ((Get-Item -LiteralPath $src).Length -ne $f.Length) { throw "Incomplete file: $($f.Path)" }
    New-Item -ItemType Directory -Force (Split-Path $dst -Parent) | Out-Null
    New-Item -ItemType HardLink -Path $dst -Target $src | Out-Null
}
# SDIO re-indexes a pack whose index is older than it, which is slow and can't be saved on a read-only disc.
$newest = (Get-ChildItem (Join-Path $final 'drivers') -Filter *.7z | Sort-Object LastWriteTime | Select-Object -Last 1).LastWriteTime
Get-ChildItem (Join-Path $final 'indexes') -Recurse -File | ForEach-Object { $_.LastWriteTime = $newest.AddMinutes(5) }
$packs = @(Get-ChildItem (Join-Path $final 'drivers') -Filter *.7z)
[ordered]@{ fetched = (Get-Date).ToString('s'); torrent = 'https://www.glenn.delahoy.com/downloads/sdio/SDIO_Update.torrent'
    app = (Get-ChildItem $final -Filter 'SDIO-XP_x64_R*.exe' | Select-Object -First 1).Name; packs = @($packs.Name)
    sizeGB = [math]::Round((Get-ChildItem $final -Recurse -File | Measure-Object Length -Sum).Sum / 1GB, 2) } |
    ConvertTo-Json | Set-Content (Join-Path (Split-Path $final -Parent) 'drivers.json') -Encoding utf8NoBOM
Write-Host "Done: $final ($($packs.Count) driver packs)" -ForegroundColor Green
