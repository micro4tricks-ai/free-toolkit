#requires -Version 7
<#
  Real silent-install test of every on-disc program in Windows Sandbox (networking off).
  Programs run in batches; each batch gets a fresh sandbox (installs are thrown away when it closes),
  so the host disk only ever holds one batch. Resumable: programs with a result file are skipped.
  A program that hangs or kills the sandbox is recorded as such and the next batch continues after it.

  Usage: pwsh ./tools/sandbox-test.ps1 [-Disc C:\FreeToolkit-build\disc-full-personal] [-Only id1,id2] [-Retest]
  Output: <Out>\results\*.json, <Out>\logs\*.log, <Out>\sandbox-report.md
#>
param(
    [string]$Disc = 'C:\FreeToolkit-build\disc-full-personal',
    [string]$Out = 'C:\FreeToolkit-build\sandbox-test',
    [string[]]$Only,
    [switch]$Retest,
    [switch]$WithPrereqs,
    [switch]$DebugLogs,
    [double]$BatchGB = 5,
    [int]$BatchMax = 25,
    [int]$StallMinutes = 55,
    [int]$MemoryMB = 8192
)
$ErrorActionPreference = 'Stop'
$Repo = Split-Path $PSScriptRoot -Parent
if ($Only.Count -eq 1) { $Only = $Only[0] -split ',' | ForEach-Object Trim }
foreach ($d in 'results', 'logs', 'live', 'batches', 'wsb', 'hangs') { New-Item -ItemType Directory -Force (Join-Path $Out $d) | Out-Null }
if (-not (Test-Path "$env:WINDIR\System32\WindowsSandbox.exe")) { throw 'Windows Sandbox is not enabled (Containers-DisposableClientVM).' }

$firstRun = @('Microsoft.DotNet.DesktopRuntime.8', 'Microsoft.DotNet.DesktopRuntime.10',
    'Microsoft.VCRedist.2015+.x64', 'Microsoft.VCRedist.2015+.x86', 'Microsoft.DirectX')
$cat = Get-Content -Raw (Join-Path $Disc 'catalog.json') | ConvertFrom-Json -AsHashtable
$progs = @($cat.programs | Where-Object onDisc)
$progs = @(@($progs | Where-Object { $firstRun -contains $_.id } | Sort-Object { [array]::IndexOf($firstRun, $_.id) }) +
    @($progs | Where-Object { $firstRun -notcontains $_.id } | Sort-Object { [int]$_.order }))
if ($Only) { $progs = @($progs | Where-Object { $Only -contains $_.id -or $Only -contains $_.safeId }) }
if ($Retest) { foreach ($p in $progs) { Remove-Item (Join-Path $Out "results\$($p.safeId).json") -ErrorAction SilentlyContinue } }
$prereqs = @($cat.programs | Where-Object { $_.onDisc -and $firstRun -contains $_.id } | ForEach-Object id)

function Get-Pending { @($progs | Where-Object { -not (Test-Path (Join-Path $Out "results\$($_.safeId).json")) }) }
function Get-SandboxProcs { @(Get-Process -Name 'WindowsSandbox*' -ErrorAction SilentlyContinue) }
function Stop-Sandbox {
    $wsb = Get-Command wsb.exe -ErrorAction SilentlyContinue
    if ($wsb) { foreach ($l in (& $wsb.Source list 2>$null)) { if ($l -match '[0-9a-f-]{36}') { & $wsb.Source stop --id $Matches[0] 2>$null | Out-Null } } }
    Start-Sleep 5
    Get-SandboxProcs | Stop-Process -Force -ErrorAction SilentlyContinue
}
function Write-Result($p, [string]$status, [string]$message, [int]$batch) {
    $r = [ordered]@{ id = $p.id; safeId = $p.safeId; name = $p.name; batch = $batch; type = $p.install.type; args = $p.install.args
        status = $status; code = -1; message = $message; seconds = 0; detected = $false; detectedAs = ''; detectedVersion = ''
        catalogVersion = $p.version; newEntries = @(); launchedApps = @() }
    $r | ConvertTo-Json -Depth 5 | Set-Content (Join-Path $Out "results\$($p.safeId).json") -Encoding utf8NoBOM
}

if (Get-SandboxProcs) { throw 'A Windows Sandbox is already running; close it first (only one can run at a time).' }
$batchNo = @(Get-ChildItem (Join-Path $Out 'batches') -Filter *.json).Count
while (($pending = Get-Pending).Count -gt 0) {
    $batchNo++
    # Fill the batch up to the size/count caps (at least one program, however big).
    $ids = @(); $bytes = 0
    foreach ($p in $pending) {
        if ($ids.Count -ge $BatchMax -or ($ids.Count -gt 0 -and $bytes + $p.size -gt $BatchGB * 1GB)) { break }
        $ids += $p.id; $bytes += $p.size
    }
    # Runtimes are tested in the first batch; re-installing them in every sandbox costs ~8 min each offline,
    # so later batches only get them with -WithPrereqs (use it to retest failures that need a runtime).
    $pre = if ($WithPrereqs) { @($prereqs | Where-Object { $ids -notcontains $_ }) } else { @() }
    @{ ids = $ids; prereqs = $pre; debugLogs = [bool]$DebugLogs } | ConvertTo-Json | Set-Content (Join-Path $Out "batches\$batchNo.json") -Encoding utf8NoBOM
    Remove-Item (Join-Path $Out 'live\current.txt'), (Join-Path $Out 'live\screen.png') -ErrorAction SilentlyContinue

    $wsbPath = Join-Path $Out "wsb\batch-$batchNo.wsb"
    @"
<Configuration>
  <Networking>Disable</Networking>
  <vGPU>Disable</vGPU>
  <ClipboardRedirection>Disable</ClipboardRedirection>
  <AudioInput>Disable</AudioInput>
  <VideoInput>Disable</VideoInput>
  <MemoryInMB>$MemoryMB</MemoryInMB>
  <MappedFolders>
    <MappedFolder><HostFolder>$Disc</HostFolder><SandboxFolder>C:\disc</SandboxFolder><ReadOnly>true</ReadOnly></MappedFolder>
    <MappedFolder><HostFolder>$Repo\tools</HostFolder><SandboxFolder>C:\ft-tools</SandboxFolder><ReadOnly>true</ReadOnly></MappedFolder>
    <MappedFolder><HostFolder>$Out</HostFolder><SandboxFolder>C:\ft-test</SandboxFolder><ReadOnly>false</ReadOnly></MappedFolder>
  </MappedFolders>
  <LogonCommand><Command>powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\ft-tools\sandbox-runner.ps1 -Batch $batchNo</Command></LogonCommand>
</Configuration>
"@ | Set-Content $wsbPath -Encoding utf8NoBOM

    $left = (Get-Pending).Count
    Write-Host ("[{0:HH:mm}] batch {1}: {2} programs ({3:N1} GB), {4} left in total" -f (Get-Date), $batchNo, $ids.Count, ($bytes / 1GB), $left)
    Start-Process $wsbPath
    $started = Get-Date; $seen = $false; $outcome = ''
    while ($true) {
        Start-Sleep 15
        $procs = Get-SandboxProcs
        if ($procs) { $seen = $true }
        if (Test-Path (Join-Path $Out "batches\$batchNo.done")) { $outcome = 'done'; break }
        if ($seen -and -not $procs) { $outcome = 'closed'; break }
        if (-not $seen -and ((Get-Date) - $started).TotalMinutes -gt 5) { throw 'Windows Sandbox did not start within 5 minutes.' }
        $cur = Join-Path $Out 'live\current.txt'
        $last = if (Test-Path $cur) { (Get-Item $cur).LastWriteTime } else { $started }
        if (((Get-Date) - $last).TotalMinutes -gt $StallMinutes) { $outcome = 'stalled'; break }
    }
    # Give the sandbox time to shut itself down after a finished batch, then make sure it is gone.
    $deadline = (Get-Date).AddMinutes(2)
    while ((Get-SandboxProcs) -and (Get-Date) -lt $deadline) { Start-Sleep 5 }
    if (Get-SandboxProcs) { Stop-Sandbox }
    while (Get-SandboxProcs) { Start-Sleep 5 }
    Start-Sleep 10

    if ($outcome -ne 'done') {
        # Blame the program that was installing when the sandbox hung or vanished; the rest go to the next batch.
        $cur = Join-Path $Out 'live\current.txt'
        $curId = if (Test-Path $cur) { (Get-Content $cur -Raw).Split('|')[2] } else { $null }
        $p = $progs | Where-Object id -eq $curId | Select-Object -First 1
        if (-not $p) { $p = $progs | Where-Object { $ids -contains $_.id -and -not (Test-Path (Join-Path $Out "results\$($_.safeId).json")) } | Select-Object -First 1 }
        if ($p -and -not (Test-Path (Join-Path $Out "results\$($p.safeId).json"))) {
            $shot = Join-Path $Out 'live\screen.png'
            if (Test-Path $shot) { Copy-Item $shot (Join-Path $Out "hangs\$($p.safeId).png") -Force }
            $msg = if ($outcome -eq 'stalled') { "No progress for $StallMinutes minutes (installer hung or waited for input)" } else { 'The sandbox closed during this install (forced restart or crash)' }
            Write-Result $p ($outcome -eq 'stalled' ? 'hang' : 'crash') $msg $batchNo
            Write-Host "  $outcome while installing $($p.id)" -ForegroundColor Yellow
        }
    }
}

# ---------- report ----------
$res = @(Get-ChildItem (Join-Path $Out 'results') -Filter *.json | ForEach-Object { Get-Content $_.FullName -Raw | ConvertFrom-Json })
$res = @($res | Where-Object { $progs.id -contains $_.id -or -not $Only })
$good = @($res | Where-Object { $_.status -in 'ok', 'reboot', 'already' })
$asks = @($res | Where-Object { $_.status -in 'interactive', 'needsNet', 'untestable' })
$bad = @($res | Where-Object { $_.status -notin 'ok', 'reboot', 'already', 'interactive', 'needsNet', 'untestable' })
$undetected = @($good | Where-Object { -not $_.detected })
$launched = @($good | Where-Object { @($_.launchedApps).Count -gt 0 })
$slow = @($res | Sort-Object seconds -Descending | Select-Object -First 10)
$md = [System.Text.StringBuilder]::new()
[void]$md.AppendLine("# Sandbox silent-install test — $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
[void]$md.AppendLine('')
[void]$md.AppendLine("Disc: ``$Disc`` · networking off · one fresh sandbox per batch (runtimes tested in the first batch, not pre-installed in later ones)")
[void]$md.AppendLine('')
[void]$md.AppendLine("- Tested: **$($res.Count)** · installed OK: **$($good.Count)** · failed/hung: **$($bad.Count)**")
[void]$md.AppendLine("- Not tested unattended (asks the user / needs internet / cannot run in a sandbox): **$($asks.Count)**")
[void]$md.AppendLine("- Installed but not recognised as installed by the UI: **$($undetected.Count)**")
[void]$md.AppendLine("- Opened a window after a silent install: **$($launched.Count)**")
[void]$md.AppendLine("- Total install time: $([int](($res | Measure-Object seconds -Sum).Sum / 60)) min")
foreach ($sec in @(@{ t = 'Failed / hung'; l = $bad; f = { "| $($_.name) | $($_.type) ``$($_.args)`` | $($_.status) | $($_.message) |" }; h = '| Program | Installer | Status | Message |' },
        @{ t = 'Installed but not detected'; l = $undetected; f = { "| $($_.name) | $(@($_.newEntries) -join '<br>') |" }; h = '| Program | New uninstall entries |' },
        @{ t = 'Opened a window after install'; l = $launched; f = { "| $($_.name) | $(@($_.launchedApps) -join '<br>') |" }; h = '| Program | Window |' },
        @{ t = 'Slowest'; l = $slow; f = { "| $($_.name) | $($_.seconds) s |" }; h = '| Program | Time |' })) {
    if (-not $sec.l) { continue }
    [void]$md.AppendLine(''); [void]$md.AppendLine("## $($sec.t)"); [void]$md.AppendLine($sec.h)
    [void]$md.AppendLine(($sec.h -replace '[^|]', '-' -replace '-+', '---'))
    foreach ($x in $sec.l) { [void]$md.AppendLine((($x | ForEach-Object $sec.f) -replace '\s*[\r\n]+\s*', ' ')) }
}
Set-Content (Join-Path $Out 'sandbox-report.md') $md.ToString() -Encoding utf8NoBOM
Write-Host "Report: $(Join-Path $Out 'sandbox-report.md')  ($($good.Count) ok, $($bad.Count) failed, $($undetected.Count) not detected)"
