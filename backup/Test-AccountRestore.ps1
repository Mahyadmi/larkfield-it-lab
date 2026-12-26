<#
.SYNOPSIS
    Proves that a deleted account can be brought back, using an account made for the test.
.DESCRIPTION
    Creates a test person, deletes them, restores them from the recycle bin and checks that their
    details and groups came back. A backup you have never restored is only a hope.
#>
#Requires -RunAsAdministrator
[CmdletBinding(SupportsShouldProcess)]
param()
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory
Import-Module "$PSScriptRoot/../module/Larkfield" -Force
if (-not $PSCmdlet.ShouldProcess('a temporary test account', 'Create, delete and restore')) { return }

$made = New-LabStarter -FirstName Restore -LastName Test -Department IT -JobTitle 'Restore test'
$guid = (Get-ADUser $made.UserName).ObjectGUID
try {
    $before = (Get-ADUser $guid -Properties MemberOf).MemberOf | Sort-Object
    $clock = [Diagnostics.Stopwatch]::StartNew()
    Remove-ADUser $guid -Confirm:$false
    Restore-ADObject $guid
    $clock.Stop()
    $user = Get-ADUser $guid -Properties MemberOf, Title
    $same = ($before -join '|') -eq (($user.MemberOf | Sort-Object) -join '|') -and $user.Title -eq 'Restore test'
    [pscustomobject]@{ Account = $made.UserName; Restored = $same; Groups = $before.Count; Seconds = [math]::Round($clock.Elapsed.TotalSeconds, 1) }
}
finally { Remove-ADUser $guid -Confirm:$false -ErrorAction SilentlyContinue }
