<#
.SYNOPSIS
    Checks the ticket queue every 5 minutes. Use -Remove to stop.
.DESCRIPTION
    Try Invoke-TicketQueue.ps1 by hand first. The task runs as SYSTEM, which is more power than it
    needs. In a real company I would use a managed service account with rights to the staff folders only.
#>
#Requires -RunAsAdministrator
[CmdletBinding(SupportsShouldProcess)]
param([switch]$Remove)
$ErrorActionPreference = 'Stop'
$name = 'Larkfield ticket queue'
if ($Remove) {
    if ($PSCmdlet.ShouldProcess($name, 'Remove scheduled task')) { Unregister-ScheduledTask -TaskName $name -Confirm:$false }
    return
}
$script = "$PSScriptRoot\Invoke-TicketQueue.ps1"
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File `"$script`""
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 5)
$settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
if ($PSCmdlet.ShouldProcess($name, 'Create scheduled task')) {
    Register-ScheduledTask -TaskName $name -Action $action -Trigger $trigger -Settings $settings -User 'SYSTEM' -RunLevel Highest -Force | Out-Null
}
