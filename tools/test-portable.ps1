<#
  Tests "run without installing" for one program straight from the build cache, with the disc's own engine
  (Windows PowerShell 5.1, like on the disc). Run tools/build.ps1 -Only <id> -DownloadOnly first.

  powershell -File tools\test-portable.ps1 -Id OBSProject.OBSStudio            # unpack + find the main file
  powershell -File tools\test-portable.ps1 -Id OBSProject.OBSStudio -Launch    # ... and open it

  Prints one line: "OK <mode> <seconds>s <main file>" or "FAIL <reason>".
#>
param(
    [Parameter(Mandatory)][string]$Id,
    [switch]$Launch,
    [string]$BuildRoot = $(if ($env:FREETOOLKIT_BUILD) { $env:FREETOOLKIT_BUILD } else { 'C:\FreeToolkit-build' })
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path $PSScriptRoot -Parent
. (Join-Path $repo 'app\Engine.ps1')
try {
    Add-Type -AssemblyName System.Web.Extensions
    $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer; $ser.MaxJsonLength = [int]::MaxValue
    $cat = $ser.DeserializeObject([IO.File]::ReadAllText((Join-Path $repo 'catalog\catalog.json'), [Text.Encoding]::UTF8))
    $src = $cat['programs'] | Where-Object { $_['id'] -eq $Id } | Select-Object -First 1
    if (-not $src) { throw "'$Id' is not in the catalog" }
    $safe = $Id -replace '[^A-Za-z0-9._+-]', '_'
    $entryFile = Join-Path $BuildRoot "cache\$safe\entry.json"
    if (-not (Test-Path $entryFile)) { throw 'Not downloaded yet: run build.ps1 -Only <id> -DownloadOnly' }
    $e = $ser.DeserializeObject([IO.File]::ReadAllText($entryFile, [Text.Encoding]::UTF8))

    # The same program record build.ps1 writes to the disc catalog, with paths relative to the build folder.
    $p = @{ id = $Id; safeId = $safe; name = $src['name']; version = $e['version']; onDisc = $true
        file = "cache/$safe/$($e['file'])"; sha256 = $e['sha256']; signature = $e['signature']; install = $e['install'] }
    if ($src['install']) { foreach ($k in $src['install'].Keys) { $p.install[$k] = $src['install'][$k] } }
    $pp = $src['portable']
    if ($pp) {
        $run = @{ runFile = $pp['runFile']; runArgs = $pp['runArgs']; console = [bool]$pp['console']; makeDirs = $pp['makeDirs']; markerFiles = $pp['markerFiles'] }
        if ($pp['resolver'] -eq 'msiAdmin') {
            if ($e['install']['type'] -notin 'msi', 'wix') { throw "msiAdmin needs an MSI setup; this one is $($e['install']['type'])" }
            $run.kind = 'msiAdmin'
        } else {
            $pjFile = Join-Path $BuildRoot "cache\_portable\$safe\portable.json"
            if (-not (Test-Path $pjFile)) { throw 'Portable build not downloaded yet: run build.ps1 -Only <id> -DownloadOnly' }
            $pj = $ser.DeserializeObject([IO.File]::ReadAllText($pjFile, [Text.Encoding]::UTF8))
            $run.kind = $pp['kind']; $run.file = "cache/_portable/$safe/$($pj['file'])"; $run.sha256 = $pj['sha256']; $run.version = $pj['version']
            if ($pp['kind'] -eq '7z') {
                $x = Join-Path $BuildRoot 'cache\_tools\7zr\7zr.exe'
                if (-not (Test-Path $x)) { throw '7zr.exe not in the cache yet' }
                $run.extractor = @{ file = 'cache/_tools/7zr/7zr.exe'; sha256 = (Get-FtSha256 $x) }
            }
        }
        $p.portable = $run
    }
    if (-not (Test-FtCanRun $p)) { throw 'This program has no way to run without installing (no portable version set)' }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $log = Join-Path $env:TEMP "ft-test-portable-$safe.log"
    $r = Start-FtPortableRun $p $BuildRoot $log -NoLaunch:(-not $Launch)
    $main = @($r.targets)[0].Substring($r.dir.Length + 1)
    if (-not $Launch) { Clear-FtRunCache }
    'OK {0} {1:N0}s {2}' -f $r.mode, $sw.Elapsed.TotalSeconds, $main
} catch {
    "FAIL $($_.Exception.Message)"
    exit 1
}
