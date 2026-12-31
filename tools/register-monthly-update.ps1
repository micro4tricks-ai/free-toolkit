# Registers a Task Scheduler job (every 4 weeks) that runs build.ps1 -Update (new versions, changed programs only).
# Not run automatically: run it yourself once if you want the disc refreshed every month.
param([int]$Day = 1, [string]$At = '03:00', [string]$Profile = 'full')
$build = Join-Path (Split-Path $PSScriptRoot -Parent) 'build.ps1'
$action = New-ScheduledTaskAction -Execute 'pwsh.exe' -Argument "-NoProfile -File `"$build`" -Update -Profile $Profile"
$trigger = New-ScheduledTaskTrigger -Weekly -WeeksInterval 4 -DaysOfWeek Friday -At $At
Register-ScheduledTask -TaskName 'FreeToolkit monthly update' -Action $action -Trigger $trigger -Description 'Rebuilds the Free Toolkit ISO with the latest official versions' -Force
