# Runs INSIDE Windows Sandbox (Windows PowerShell 5.1), started by tools/sandbox-test.ps1.
# Installs one batch of programs from the disc with the disc's own engine, records one JSON result per program,
# then shuts the sandbox down. Mapped folders: C:\disc (disc, read-only), C:\ft-test (results), C:\ft-tools (this folder).
param([int]$Batch)
$ErrorActionPreference = 'Continue'
$disc = 'C:\disc'; $out = 'C:\ft-test'
foreach ($d in 'results', 'logs', 'live', 'prereq-logs') { New-Item -ItemType Directory -Force (Join-Path $out $d) | Out-Null }
. (Join-Path $disc 'app\Engine.ps1')
$script:InstallTimeoutMinutes = 45   # same as the UI; MSI-heavy bundles (Python: 8 MSIs) need it in the sandbox

function Wait-MsiIdle {
    # A killed or slow installer can leave msiexec running; the next MSI would fail with 1618.
    for ($i = 0; $i -lt 120; $i++) {
        $m = $null
        if (-not [Threading.Mutex]::TryOpenExisting('Global\_MSIExecute', [ref]$m)) { return }
        $m.Dispose(); Start-Sleep -Seconds 5
    }
}

function Save-Json($Obj, [string]$Path) {
    [IO.File]::WriteAllText($Path, ($Obj | ConvertTo-Json -Depth 5), (New-Object Text.UTF8Encoding $false))
}

$plan = Get-Content "$out\batches\$Batch.json" -Raw | ConvertFrom-Json
if ($plan.debugLogs) {
    # Verbose Windows Installer logs (MSI*.log in %TEMP%), kept for every program.
    $k = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Installer'
    New-Item $k -Force | Out-Null
    Set-ItemProperty $k Logging 'voicewarmupx' -Type String
}
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
Write-FtLog "$out\live\runner.log" "batch $Batch started, admin=$admin, internet=$(Test-FtInternet), vbscript=$(Test-Path "$env:WINDIR\System32\vbscript.dll")"

# Screenshot of the sandbox desktop every 20 s, so a hung installer leaves evidence of what it is waiting for.
Start-Process powershell.exe -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File C:\ft-tools\sandbox-screens.ps1 -Path $out\live\screen.png"

$cat = Read-FtCatalog $disc
$byId = @{}; foreach ($p in $cat['programs']) { $byId[$p['id']] = $p }

# Runtimes the UI installs first; already tested in their own batch, here they only set the stage.
foreach ($id in @($plan.prereqs)) {
    if (-not $id) { continue }
    $p = $byId[$id]
    Set-Content "$out\live\current.txt" "$Batch|prereq|$id|$((Get-Date).ToString('o'))"
    $r = Install-FtProgram $p $disc "$out\prereq-logs\$($p['safeId'])-b$Batch.log"
    Write-FtLog "$out\live\runner.log" "prereq $id -> $($r.status) $($r.message)"
}

$baseProcs = @(Get-Process | ForEach-Object { $_.Id })
foreach ($id in @($plan.ids)) {
    $p = $byId[$id]
    if ($p['install'] -and $p['install']['sandboxUntestable']) {
        Save-Json ([ordered]@{ id = $id; safeId = $p['safeId']; name = $p['name']; batch = $Batch; type = $p['install']['type']; args = $p['install']['args']
                status = 'untestable'; code = 0; message = [string]$p['install']['sandboxUntestable']; seconds = 0
                detected = $false; detectedAs = ''; detectedVersion = ''; catalogVersion = $p['version']; newEntries = @(); launchedApps = @() }) "$out\results\$($p['safeId']).json"
        continue
    }
    if ($p['install'] -and $p['install']['interactive']) {
        # Asks the user something by design (e.g. a device picker): nothing to test unattended.
        Save-Json ([ordered]@{ id = $id; safeId = $p['safeId']; name = $p['name']; batch = $Batch; type = $p['install']['type']; args = $p['install']['args']
                status = 'interactive'; code = 0; message = 'Asks the user during setup by design; not tested unattended'; seconds = 0
                detected = $false; detectedAs = ''; detectedVersion = ''; catalogVersion = $p['version']; newEntries = @(); launchedApps = @() }) "$out\results\$($p['safeId']).json"
        continue
    }
    # Like the UI: install what this program requires first (discs built before requirements existed skip this).
    if (Get-Command Resolve-FtQueue -ErrorAction SilentlyContinue) {
        foreach ($dep in @(Resolve-FtQueue @($p) $cat['programs'] (Get-FtInstalledApps) | Where-Object { $_['id'] -ne $id })) {
            Set-Content "$out\live\current.txt" "$Batch|prereq|$($dep['id'])|$((Get-Date).ToString('o'))"
            $r = Install-FtProgram $dep $disc "$out\prereq-logs\$($dep['safeId'])-b$Batch.log"
            Write-FtLog "$out\live\runner.log" "requirement of $id`: $($dep['id']) -> $($r.status) $($r.message)"
        }
    }
    Set-Content "$out\live\current.txt" "$Batch|test|$id|$((Get-Date).ToString('o'))"
    Wait-MsiIdle
    $before = @(Get-FtInstalledApps | ForEach-Object { $_.Name })
    $t0 = Get-Date
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $r = Install-FtProgram $p $disc "$out\logs\$($p['safeId']).log"
    $sw.Stop()
    # Keep the installer's own logs (burn/MSI/NSIS write them to %TEMP%) for slow or failed installs.
    $tl = @(@(Get-ChildItem $env:TEMP -Filter *.log -File -ErrorAction SilentlyContinue) + @(Get-ChildItem "$env:ProgramData\DockerDesktop" -Filter install-log*.txt -File -ErrorAction SilentlyContinue) | Where-Object { $_.LastWriteTime -ge $t0 })
    if ($tl -and ($plan.debugLogs -or $r.status -notin 'ok', 'already' -or $sw.Elapsed.TotalMinutes -gt 3)) {
        $dst = "$out\logs\$($p['safeId']).installer-logs"; New-Item -ItemType Directory -Force $dst | Out-Null
        $tl | Copy-Item -Destination $dst -ErrorAction SilentlyContinue
    }
    Start-Sleep -Seconds 3
    $apps = Get-FtInstalledApps
    $det = Find-FtInstalled $p $apps
    $new = @($apps | Where-Object { $before -notcontains $_.Name } | ForEach-Object { "$($_.Name) | $($_.Version) | $($_.Key)" })
    # Apps an installer launched after a "silent" install: note them and close them to keep the sandbox clean.
    $launched = @(Get-Process | Where-Object { $baseProcs -notcontains $_.Id -and $_.MainWindowHandle -ne 0 -and $_.ProcessName -notmatch '^(powershell|conhost)$' })
    $launchedNames = @($launched | ForEach-Object { "$($_.ProcessName): $($_.MainWindowTitle)" })
    $launched | ForEach-Object { try { $_.Kill() } catch {} }
    Save-Json ([ordered]@{
            id = $id; safeId = $p['safeId']; name = $p['name']; batch = $Batch
            type = $p['install']['type']; args = $p['install']['args']
            status = $r.status; code = $r.code; message = $r.message; seconds = [int]$sw.Elapsed.TotalSeconds
            detected = [bool]$det; detectedAs = $(if ($det) { $det.Name } else { '' }); detectedVersion = $(if ($det) { $det.Version } else { '' })
            catalogVersion = $p['version']; newEntries = $new; launchedApps = $launchedNames
        }) "$out\results\$($p['safeId']).json"
    $baseProcs = @(Get-Process | ForEach-Object { $_.Id })
}

Set-Content "$out\batches\$Batch.done" (Get-Date).ToString('o')
Write-FtLog "$out\live\runner.log" "batch $Batch finished"
Stop-Computer -Force
