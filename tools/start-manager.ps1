<#
  Opens the program manager (tools/add-program.ps1) from wherever this folder is: this PC, another PC,
  or the kit on a USB stick. Started by "Free Toolkit Manager.cmd"; runs on the Windows PowerShell 5.1
  that every Windows has, so it can offer to install PowerShell 7 when it is missing.
  The build folder (downloads cache) is the "FreeToolkit-build" folder next to this one when present
  (the kit layout), otherwise C:\FreeToolkit-build.
#>
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework
$repo = Split-Path $PSScriptRoot -Parent
function Show-Msg([string]$Text, [string]$Buttons = 'OK', [string]$Icon = 'Information') {
    [Windows.MessageBox]::Show($Text, 'إدارة برامج الحقيبة', $Buttons, $Icon, 'None', 'RtlReading')
}

$beside = Join-Path (Split-Path $repo -Parent) 'FreeToolkit-build'
$env:FREETOOLKIT_BUILD = if (Test-Path (Join-Path $beside 'cache')) { $beside } else { 'C:\FreeToolkit-build' }

$pwsh = (Get-Command pwsh -ErrorAction SilentlyContinue).Source
if (-not $pwsh -and (Test-Path "$env:ProgramFiles\PowerShell\7\pwsh.exe")) { $pwsh = "$env:ProgramFiles\PowerShell\7\pwsh.exe" }
if (-not $pwsh) {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
        Show-Msg "تحتاج الأداة إلى PowerShell 7، وهو غير مثبَّت على هذا الجهاز، ولا توجد أداة WinGet لتثبيته.`n`nثبّت «App Installer» من Microsoft Store، أو PowerShell 7 من موقع مايكروسوفت، ثم افتح الأداة مرة أخرى." 'OK' 'Warning' | Out-Null
        return
    }
    if ((Show-Msg "تحتاج الأداة إلى PowerShell 7 (مجاني من مايكروسوفت)، وهو غير مثبَّت على هذا الجهاز.`n`nهل تريد تثبيته الآن؟ (يحتاج إلى الإنترنت، ويستغرق دقيقة أو دقيقتين)" 'YesNo' 'Question') -ne 'Yes') { return }
    $p = Start-Process winget -ArgumentList 'install', '--id', 'Microsoft.PowerShell', '-e', '--source', 'winget', '--accept-package-agreements', '--accept-source-agreements' -Wait -PassThru
    $pwsh = "$env:ProgramFiles\PowerShell\7\pwsh.exe"
    if (-not (Test-Path $pwsh)) { Show-Msg "لم يكتمل تثبيت PowerShell 7 (الرمز $($p.ExitCode)). حاول مرة أخرى أو ثبّته يدويًا." 'OK' 'Error' | Out-Null; return }
}
if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    Show-Msg "أداة WinGet غير موجودة على هذا الجهاز، لذا لن يعمل تبويب «من WinGet»، أما بقية التبويبات فتعمل.`n`nإن أردتها: ثبّت «App Installer» من Microsoft Store." 'OK' 'Warning' | Out-Null
}
Start-Process $pwsh -WindowStyle Hidden -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$(Join-Path $repo 'tools\add-program.ps1')`""
