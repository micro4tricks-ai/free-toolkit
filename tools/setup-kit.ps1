<#
  Sets up the program manager on this PC from the kit (a USB stick or a copy of this folder):
    1. copies this folder to %USERPROFILE%\free-programs-disc and the downloads cache (FreeToolkit-build
       next to it) to C:\FreeToolkit-build. Building the disc needs both on an NTFS drive; a USB stick
       is usually exFAT, so the kit is carried there and set up here.
    2. puts a "إدارة برامج الحقيبة" shortcut on the desktop.
  Started by "Setup on this PC.cmd". Runs on Windows PowerShell 5.1. Copying is resumable (robocopy):
  running it again only copies what is missing.
#>
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework
$repo = Split-Path $PSScriptRoot -Parent
function Show-Msg([string]$Text, [string]$Buttons = 'OK', [string]$Icon = 'Information') {
    [Windows.MessageBox]::Show($Text, 'تجهيز أداة إدارة البرامج', $Buttons, $Icon, 'None', 'RtlReading')
}
function Copy-Folder([string]$From, [string]$To) {
    # robocopy: exit codes below 8 mean success. /E all subfolders; skips files already copied.
    $p = Start-Process robocopy -ArgumentList "`"$From`"", "`"$To`"", '/E', '/R:1', '/W:1', '/NDL', '/NFL' -Wait -PassThru
    if ($p.ExitCode -ge 8) { throw "Copying $From failed (robocopy $($p.ExitCode))" }
}

$destRepo = Join-Path $env:USERPROFILE 'free-programs-disc'
$destBuild = 'C:\FreeToolkit-build'
$srcBuild = Join-Path (Split-Path $repo -Parent) 'FreeToolkit-build'
$hasCache = Test-Path (Join-Path $srcBuild 'cache')
$inPlace = $repo.TrimEnd('\') -eq $destRepo.TrimEnd('\')

$needGB = 0
if ($hasCache -and $srcBuild -ne $destBuild) {
    $needGB = [math]::Ceiling((Get-ChildItem $srcBuild -Recurse -File -Force | Measure-Object Length -Sum).Sum / 1GB)
}
$freeGB = [math]::Floor((Get-PSDrive C).Free / 1GB)
$plan = @()
if (-not $inPlace) { $plan += "• نسخ الأداة إلى $destRepo" }
if ($needGB) { $plan += "• نسخ البرامج المنزَّلة ($needGB GB) إلى $destBuild" }
elseif (-not $hasCache) { $plan += '• لا توجد برامج منزَّلة مع الأداة: ستُنزَّل من الإنترنت عند بناء الأسطوانة (نحو 50 GB)' }
$plan += '• اختصار «إدارة برامج الحقيبة» على سطح المكتب'
$text = "سأقوم بما يلي:`n`n$($plan -join "`n")`n`nالمساحة الفارغة على C: ‏$freeGB GB."
if ($needGB -and $freeGB -lt $needGB + 55) { $text += "`n`n⚠ يحتاج بناء الأسطوانة لاحقًا إلى نحو $($needGB + 55) GB فارغة (البرامج + ملف ISO). يمكنك بناء ملف ISO على قرص آخر." }
if ((Show-Msg "$text`n`nهل تريد المتابعة؟" 'YesNo' 'Question') -ne 'Yes') { return }
if ($needGB -and $freeGB -lt $needGB + 2) { Show-Msg "المساحة على C: لا تكفي للبرامج ($needGB GB). أفرغ بعض المساحة وشغّل التجهيز مرة أخرى." 'OK' 'Error' | Out-Null; return }

try {
    if (-not $inPlace) { Copy-Folder $repo $destRepo }
    if ($needGB) { Copy-Folder $srcBuild $destBuild }
    $desk = [Environment]::GetFolderPath('Desktop')
    $sh = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path $desk 'إدارة برامج الحقيبة.lnk'))
    $sh.TargetPath = Join-Path $destRepo 'Free Toolkit Manager.cmd'
    $sh.WorkingDirectory = $destRepo
    $sh.IconLocation = (Join-Path $destRepo 'app\icon.ico') + ',0'
    $sh.WindowStyle = 7   # minimized: the small launcher window does not flash up
    $sh.Description = 'Free Toolkit program manager'
    $sh.Save()
} catch { Show-Msg "توقف التجهيز: $($_.Exception.Message)`n`nشغّله مرة أخرى، وسيكمل من حيث توقف." 'OK' 'Error' | Out-Null; return }

if ((Show-Msg "اكتمل التجهيز ✓`n`nالأداة في $destRepo، والاختصار على سطح المكتب.`n`nهل تريد فتحها الآن؟" 'YesNo' 'Information') -eq 'Yes') {
    Start-Process (Join-Path $destRepo 'Free Toolkit Manager.cmd') -WindowStyle Minimized
}
