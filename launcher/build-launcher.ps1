# Compiles Start.exe with the C# compiler that ships inside .NET Framework 4 (no SDK needed).
$ErrorActionPreference = 'Stop'
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
New-Item -ItemType Directory -Force "$PSScriptRoot\bin" | Out-Null
& $csc /nologo /target:winexe /platform:anycpu /optimize+ /codepage:65001 `
    "/out:$PSScriptRoot\bin\Start.exe" "/win32icon:$PSScriptRoot\..\app\icon.ico" "/win32manifest:$PSScriptRoot\app.manifest" `
    /reference:System.Windows.Forms.dll "$PSScriptRoot\Start.cs"
if ($LASTEXITCODE -ne 0) { throw 'csc failed' }
Write-Host "Built $PSScriptRoot\bin\Start.exe"
