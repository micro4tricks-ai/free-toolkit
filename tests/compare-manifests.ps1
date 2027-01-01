#requires -Version 7
<#
  Reads every WinGet manifest under a folder twice: with the powershell-yaml module (as the disc build does) and with the small
  reader in app\Recipe.ps1 under Windows PowerShell 5.1 (as the window does when it saves to a USB stick). Both must give the
  same recipe. Usage: ./tests/compare-manifests.ps1 C:\FreeToolkit-build\cache
#>
param([Parameter(Mandatory)][string]$Folder)
$ErrorActionPreference = 'Stop'
$recipe = Join-Path (Split-Path $PSScriptRoot -Parent) 'app\Recipe.ps1'
. $recipe
Import-Module powershell-yaml
. (Join-Path (Split-Path $PSScriptRoot -Parent) 'lib\Build.Helpers.ps1')
$work = Join-Path $env:TEMP ('ft-manifests-' + $PID); New-Item -ItemType Directory $work | Out-Null
$files = @(Get-ChildItem -LiteralPath $Folder -Recurse -Filter *.yaml -File)
Set-Content "$work\list.txt" $files.FullName -Encoding utf8BOM
$one = @'
. '__RECIPE__'
$n = 0
foreach ($f in Get-Content '__WORK__\list.txt' -Encoding UTF8) {
    $r = try { $m = Read-FtManifest $f
        [ordered]@{ version = [string]$m.PackageVersion; name = [string]$m.PackageName; url = [string]$m.PackageUrl; hash = [string]@($m.Installers)[0].InstallerSha256; about = [string]$m.ShortDescription
            install = Get-InstallSpec $m $f; detect = Get-DetectSpec $m 'x'; deps = @(Get-DependencyIds $m) }
    } catch { @{ error = $_.Exception.Message } }
    ConvertTo-Json $r -Depth 8 | Set-Content "__WORK__\$n.json" -Encoding UTF8; $n++
}
'@ -replace '__RECIPE__', $recipe -replace '__WORK__', $work
Set-Content "$work\read.ps1" $one -Encoding utf8BOM
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$work\read.ps1"
function Flat($v) { $v | ConvertTo-Json -Depth 8 -Compress | ConvertFrom-Json -AsHashtable | ForEach-Object { Sort-Keys $_ } | ConvertTo-Json -Depth 8 -Compress }
function Sort-Keys($v) {
    if ($v -is [Collections.IDictionary]) { $o = [ordered]@{}; foreach ($k in $v.Keys | Sort-Object) { $o[$k] = Sort-Keys $v[$k] }; return $o }
    if ($v -is [array]) { return , @($v | ForEach-Object { Sort-Keys $_ }) }
    return $(if ($null -eq $v) { $null } elseif ($v -is [datetime]) { $v.ToString('yyyy-MM-dd') } else { ([string]$v) -replace "`r`n", "`n" })
}
$bad = 0; $types = @{}
for ($i = 0; $i -lt $files.Count; $i++) {
    $m = [IO.File]::ReadAllText($files[$i].FullName) | ConvertFrom-Yaml
    $want = [ordered]@{ version = Get-ManifestVersion $files[$i].FullName; name = [string]$m.PackageName; url = [string]$m.PackageUrl; hash = [string]@($m.Installers)[0].InstallerSha256; about = [string]$m.ShortDescription
        install = Get-InstallSpec $m 'x'; detect = Get-DetectSpec $m 'x'; deps = @(Get-DependencyIds $m) }
    $a = Flat $want; $b = Flat (Get-Content -Raw "$work\$i.json" | ConvertFrom-Json -AsHashtable)
    $types["$($want.install.type)$(if ($want.install.nestedType) { '/' + $want.install.nestedType })"]++
    if ($a -ne $b) { $bad++; Write-Host "DIFFERENT $($files[$i].FullName)`n  build:  $a`n  window: $b" -ForegroundColor Red }
}
Remove-Item $work -Recurse -Force
Write-Host "$($files.Count) manifests, $bad different. Types: $(($types.GetEnumerator() | Sort-Object Name | ForEach-Object { "$($_.Name) $($_.Value)" }) -join ', ')"
exit [int]($bad -gt 0 -or -not $files)
