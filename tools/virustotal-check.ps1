#requires -Version 7
<#
  Checks every package on the disc against VirusTotal.

  1. Looks each file up by SHA-256 (nothing is uploaded for files VirusTotal already knows).
  2. With -UploadUnknown, uploads the files VirusTotal has never seen (≤ 650 MB) and waits for the scan.
     Uploading shares the file with VirusTotal and its partners.
  Writes <Out>\virustotal-report.md and a JSON with every verdict. Resumable (cached per hash).

  The API key is read from $env:VT_API_KEY or <BuildRoot>\vt.key (never stored in the repo).
  Free API: 4 requests/minute, 500/day — the script paces itself.

  Usage: pwsh ./tools/virustotal-check.ps1 [-Disc C:\FreeToolkit-build\disc-full-personal] [-UploadUnknown]
#>
param(
    [string]$Disc = 'C:\FreeToolkit-build\disc-full-personal',
    [string]$BuildRoot = $(if ($env:FREETOOLKIT_BUILD) { $env:FREETOOLKIT_BUILD } else { 'C:\FreeToolkit-build' }),
    [string]$Out = 'C:\FreeToolkit-build\virustotal',
    [switch]$UploadUnknown,
    [int]$PerMinute = 4
)
$ErrorActionPreference = 'Stop'
$key = if ($env:VT_API_KEY) { $env:VT_API_KEY } elseif (Test-Path "$BuildRoot\vt.key") { (Get-Content "$BuildRoot\vt.key" -Raw).Trim() } else { throw "No VirusTotal API key: set VT_API_KEY or put it in $BuildRoot\vt.key" }
$H = @{ 'x-apikey' = $key; 'accept' = 'application/json' }
New-Item -ItemType Directory -Force "$Out\cache" | Out-Null
$script:last = [DateTime]::MinValue
function Wait-Slot { $gap = 60.0 / $PerMinute + 0.5; $wait = $gap - ((Get-Date) - $script:last).TotalSeconds; if ($wait -gt 0) { Start-Sleep -Milliseconds ([int]($wait * 1000)) }; $script:last = Get-Date }

function Get-VtFile([string]$Sha) {
    Wait-Slot
    try { return (Invoke-RestMethod "https://www.virustotal.com/api/v3/files/$Sha" -Headers $H).data.attributes }
    catch { if ($_.Exception.Response.StatusCode.value__ -eq 404) { return $null }; throw }
}

function Send-VtFile([string]$Path) {
    $size = (Get-Item -LiteralPath $Path).Length
    if ($size -gt 650MB) { return 'too big to upload (650 MB limit)' }
    $url = 'https://www.virustotal.com/api/v3/files'
    if ($size -gt 32MB) { Wait-Slot; $url = (Invoke-RestMethod 'https://www.virustotal.com/api/v3/files/upload_url' -Headers $H).data }
    Wait-Slot
    # curl.exe (in Windows) streams big multipart uploads reliably; Invoke-RestMethod -Form failed on some files.
    $json = & curl.exe -s -S --fail-with-body -X POST $url -H "x-apikey: $key" -F "file=@$Path" 2>&1 | Out-String
    try { $r = $json | ConvertFrom-Json } catch { $r = $null }
    if (-not $r.data.id) { throw "upload failed: $($json.Trim())" }
    return $r.data.id   # analysis id
}

# Files to check: every program package, its frameworks / extra files, and the driver packs.
$cat = Get-Content -Raw "$Disc\catalog.json" | ConvertFrom-Json -AsHashtable
$sums = @{}; foreach ($l in Get-Content "$Disc\SHA256SUMS.txt") { $sums[$l.Substring(66)] = $l.Substring(0, 64) }
$items = [Collections.Generic.List[object]]::new()
foreach ($p in $cat.programs | Where-Object onDisc) {
    $items.Add([pscustomobject]@{ name = $p.name; file = $p.file; sha = $p.sha256 })
    foreach ($x in @($p.install.frameworks) + @($p.install.extraFiles)) { if ($x) { $items.Add([pscustomobject]@{ name = "$($p.name) (+ $(Split-Path $x.file -Leaf))"; file = $x.file; sha = $x.sha256 }) } }
}
foreach ($rel in $sums.Keys | Where-Object { $_ -like 'drivers/SDIO/*' -and $_ -match '\.(exe|7z)$' } | Sort-Object) {
    $items.Add([pscustomobject]@{ name = "SDIO: $(Split-Path $rel -Leaf)"; file = $rel; sha = $sums[$rel] })
}
foreach ($rel in 'Start.exe') { $items.Add([pscustomobject]@{ name = 'Free Toolkit launcher'; file = $rel; sha = $sums[$rel] }) }
Write-Host "Checking $($items.Count) files"

$results = foreach ($it in $items) {
    $cache = "$Out\cache\$($it.sha).json"
    $r = if (Test-Path $cache) { Get-Content $cache -Raw | ConvertFrom-Json } else { $null }
    if ($r.status -eq 'queued' -and $r.analysis -match 'too big') {
        $r = [pscustomobject]@{ status = 'too big'; message = $r.analysis }   # VirusTotal's 650 MB upload limit
        $r | ConvertTo-Json -Depth 5 | Set-Content $cache -Encoding utf8NoBOM
    }
    if ($r.status -eq 'queued' -and $r.analysis) {
        # Uploaded earlier: read the finished analysis directly (the file report can lag behind it).
        Wait-Slot
        $an = (Invoke-RestMethod "https://www.virustotal.com/api/v3/analyses/$($r.analysis)" -Headers $H).data.attributes
        if ($an.status -eq 'completed') {
            $r = [pscustomobject]@{ status = 'known'; malicious = $an.stats.malicious; suspicious = $an.stats.suspicious; harmless = $an.stats.harmless; undetected = $an.stats.undetected
                names = @($an.results.PSObject.Properties | Where-Object { $_.Value.category -in 'malicious', 'suspicious' } | ForEach-Object { "$($_.Name): $($_.Value.result)" })
                date = (Get-Date -Format 'yyyy-MM-dd'); uploaded = $true }
            $r | ConvertTo-Json -Depth 5 | Set-Content $cache -Encoding utf8NoBOM
        }
    }
    if (-not $r -or $r.status -in 'unknown', 'queued') {
        $a = Get-VtFile $it.sha
        if ($a) {
            $s = $a.last_analysis_stats
            $r = [pscustomobject]@{ status = 'known'; malicious = $s.malicious; suspicious = $s.suspicious; harmless = $s.harmless; undetected = $s.undetected
                names = @($a.last_analysis_results.PSObject.Properties | Where-Object { $_.Value.category -in 'malicious', 'suspicious' } | ForEach-Object { "$($_.Name): $($_.Value.result)" })
                date = ([DateTimeOffset]::FromUnixTimeSeconds($a.last_analysis_date)).ToString('yyyy-MM-dd') }
        } elseif ($UploadUnknown -and -not $r) {
            try {
                $id = Send-VtFile (Join-Path $Disc ($it.file -replace '/', '\'))
                $r = [pscustomobject]@{ status = 'queued'; analysis = $id }
            } catch { $r = [pscustomobject]@{ status = 'unknown'; error = "$($_.Exception.Message)" }; Write-Warning "$($it.name): $($_.Exception.Message)" }
        } elseif (-not $r) { $r = [pscustomobject]@{ status = 'unknown' } }
        $r | ConvertTo-Json -Depth 5 | Set-Content $cache -Encoding utf8NoBOM
    }
    $flag = if ($r.status -eq 'too big') { 'toobig' } elseif ($r.status -ne 'known') { $r.status } elseif ($r.malicious -ge 3) { 'ALERT' } elseif ($r.malicious -gt 0 -or $r.suspicious -gt 0) { 'few' } else { 'clean' }
    Write-Host ("  {0,-7} {1}" -f $flag, $it.name)
    [pscustomobject]@{ name = $it.name; file = $it.file; sha = $it.sha; flag = $flag; result = $r }
}
$results | ConvertTo-Json -Depth 6 | Set-Content "$Out\virustotal-results.json" -Encoding utf8NoBOM

$md = [Text.StringBuilder]::new()
[void]$md.AppendLine("# VirusTotal check — $(Get-Date -Format 'yyyy-MM-dd HH:mm')"); [void]$md.AppendLine('')
foreach ($g in 'clean', 'few', 'ALERT', 'toobig', 'queued', 'unknown') { [void]$md.AppendLine("- **$g**: $(@($results | Where-Object flag -eq $g).Count)") }
[void]$md.AppendLine(''); [void]$md.AppendLine('`few` = 1–2 engines flagged it (usually false positives on installers/packers); `ALERT` = 3 or more engines; `toobig` = over VirusTotal''s 650 MB upload limit and unknown to it (checked against the official hash only).')
foreach ($r in $results | Where-Object { $_.flag -ne 'clean' }) {
    [void]$md.AppendLine(''); [void]$md.AppendLine("### $($r.flag): $($r.name)")
    [void]$md.AppendLine("- File: ``$($r.file)`` · [VirusTotal](https://www.virustotal.com/gui/file/$($r.sha))")
    if ($r.result.status -eq 'known') { [void]$md.AppendLine("- $($r.result.malicious) malicious, $($r.result.suspicious) suspicious, $($r.result.undetected) undetected (scan of $($r.result.date))"); foreach ($n in $r.result.names) { [void]$md.AppendLine("  - $n") } }
}
Set-Content "$Out\virustotal-report.md" $md.ToString() -Encoding utf8NoBOM
Write-Host "Report: $Out\virustotal-report.md"
