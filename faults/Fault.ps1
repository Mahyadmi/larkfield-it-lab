<#
.SYNOPSIS
    Breaks one thing in the lab on purpose, so you can practise finding it.
.DESCRIPTION
    You only see what a user would report. Find the cause, fix it, then write it up.
    WARNING: this file contains the answers. Don't read it before you've practised.
.EXAMPLE
    .\faults\Fault.ps1 -Start        A random fault
.EXAMPLE
    .\faults\Fault.ps1 -Check        Is it fixed?
.EXAMPLE
    .\faults\Fault.ps1 -Undo         Shows the answer and puts everything back
#>
#Requires -RunAsAdministrator
[CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'Start')]
param(
    [Parameter(ParameterSetName = 'Start')][switch]$Start,
    [Parameter(ParameterSetName = 'Start')][ValidateRange(1, 8)][int]$Number,
    [Parameter(Mandatory, ParameterSetName = 'Check')][switch]$Check,
    [Parameter(Mandatory, ParameterSetName = 'Undo')][switch]$Undo
)
$ErrorActionPreference = 'Stop'
$lab = Import-PowerShellDataFile "$PSScriptRoot/../config/lab.psd1"
$stateFile = Join-Path $lab.LogPath 'fault.json'
$staff = "OU=Staff,OU=$($lab.Company),$(($lab.Domain.Split('.') | ForEach-Object { "DC=$_" }) -join ',')"
$policy = 'Staff - Lock screen after 10 minutes'
$sales = Join-Path $lab.SharesPath 'Sales'
$salesGroup = "$($lab.NetBios)\DL-Sales-Modify"

# Each fault has what the user says, how to break it, how to tell that it's fixed, how to put it back, and the answer.
$faults = @{
    1 = @{ Report = 'Nobody can open any websites. Shared folders still work.'
        Break = { Set-DnsServerForwarder -IPAddress '10.20.0.250' -UseRootHint $false; Clear-DnsServerCache -Force }
        Fixed = { [bool](Resolve-DnsName 'www.bbc.co.uk' -Type A -Server $lab.Network.ServerIP -DnsOnly -ErrorAction SilentlyContinue) }
        Undo = { Set-DnsServerForwarder -IPAddress $lab.Network.Forwarders -UseRootHint $true }
        Answer = 'The DNS server was sending internet lookups to an address where nothing answers (DNS > Forwarders).' }
    2 = @{ Report = 'PC01 has no network since it was restarted. It shows an address starting with 169.254. Run "ipconfig /release" then "ipconfig /renew" on it to see this.'
        Break = { Get-DhcpServerv4Scope | Set-DhcpServerv4Scope -State InActive }
        Fixed = { (Get-DhcpServerv4Scope | Where-Object Name -eq $lab.Company).State -eq 'Active' }
        Undo = { Get-DhcpServerv4Scope | Set-DhcpServerv4Scope -State Active }
        Answer = 'The DHCP scope was deactivated, so PCs could not get an address.' }
    3 = @{ Report = "Tara Singh (tsingh) says her password is right, but Windows won't let her in."
        Break = {
            Add-Type -AssemblyName System.DirectoryServices.AccountManagement
            $context = New-Object DirectoryServices.AccountManagement.PrincipalContext 'Domain'
            1..6 | ForEach-Object { $context.ValidateCredentials('tsingh', "wrong-$_") | Out-Null }
            $context.Dispose() }
        Fixed = { -not (Get-ADUser tsingh -Properties LockedOut).LockedOut }
        Undo = { Unlock-ADAccount tsingh }
        Answer = 'The account was locked after too many wrong passwords. It also unlocks by itself after 15 minutes.' }
    4 = @{ Report = "Dylan Hughes (dhughes) can't open the Sales folder. The rest of Sales can. Sign in as him to see it."
        Break = { Remove-ADGroupMember 'GG-Sales' -Members dhughes -Confirm:$false }
        Fixed = { (Get-ADGroupMember 'GG-Sales').SamAccountName -contains 'dhughes' }
        Undo = { Add-ADGroupMember 'GG-Sales' -Members dhughes }
        Answer = 'He was missing from the group GG-Sales. After you add him, he has to sign out and in again.' }
    5 = @{ Report = "Nobody can sign in to PC01 with a work account. Restart it first, then try someone who hasn't used it before."
        Break = { Disable-ADAccount (Get-ADComputer $lab.ClientName) }
        Fixed = { (Get-ADComputer $lab.ClientName).Enabled }
        Undo = { Enable-ADAccount (Get-ADComputer $lab.ClientName) }
        Answer = "The PC's own account in Active Directory was disabled." }
    6 = @{ Report = "Maja Horvat (mhorvat) can't sign in today. It worked yesterday, and unlocking the account doesn't help."
        Break = { Set-ADAccountExpiration mhorvat -DateTime (Get-Date).AddDays(-1) }
        Fixed = { $when = (Get-ADUser mhorvat -Properties AccountExpirationDate).AccountExpirationDate; (-not $when) -or $when -gt (Get-Date) }
        Undo = { Clear-ADAccountExpiration mhorvat }
        Answer = 'The account had an expiry date in the past (Account tab).' }
    7 = @{ Report = 'Everyone in Sales suddenly gets "access denied" on the Sales folder. Their groups look right.'
        Break = { icacls $sales /remove:g $salesGroup | Out-Null }
        Fixed = { [bool]((Get-Acl $sales).Access | Where-Object { $_.IdentityReference -eq $salesGroup -and $_.AccessControlType -eq 'Allow' -and "$($_.FileSystemRights)" -match 'Modify|FullControl' }) }
        Undo = { icacls $sales /grant "${salesGroup}:(OI)(CI)M" | Out-Null }
        Answer = 'The group DL-Sales-Modify was removed from the folder itself (Security tab), not from the people.' }
    8 = @{ Report = 'PCs stopped locking by themselves after 10 minutes. Run "gpupdate /force" on PC01, sign out and in, then check.'
        Break = { Set-GPLink -Name $policy -Target $staff -LinkEnabled No | Out-Null }
        Fixed = { [bool]((Get-GPInheritance -Target $staff).GpoLinks | Where-Object { $_.DisplayName -eq $policy -and $_.Enabled }) }
        Undo = { Set-GPLink -Name $policy -Target $staff -LinkEnabled Yes | Out-Null }
        Answer = 'The lock screen policy still existed, but its link to the Staff folder was turned off.' }
}

$active = if (Test-Path $stateFile) { Get-Content $stateFile -Raw | ConvertFrom-Json }

if ($Check -or $Undo) {
    if (-not $active) { Write-Host 'Nothing is broken right now.'; return }
    $fault = $faults[[int]$active.Number]
    $fixed = [bool](& $fault.Fixed)
    if ($Check) {
        if (-not $fixed) { Write-Host "Not fixed yet. The report was: $($fault.Report)" -ForegroundColor Yellow; return }
        $minutes = [math]::Round(((Get-Date) - [datetime]$active.Started).TotalMinutes)
        Write-Host "Fixed in about $minutes minutes. Now write it up: copy docs/faults/template.md." -ForegroundColor Green
        Write-Host "Cause: $($fault.Answer)"
        Remove-Item $stateFile
        return
    }
    if ($PSCmdlet.ShouldProcess("fault $($active.Number)", 'Put back')) {
        if (-not $fixed) { & $fault.Undo }
        Remove-Item $stateFile
        Write-Host "Put back. The cause was: $($fault.Answer)"
    }
    return
}

if (-not $Start) { Write-Host 'Use -Start to break something, -Check to see if you fixed it, or -Undo to give up.'; return }
if ($active) { throw 'A fault is already running. Fix it and run -Check, or run -Undo.' }
if (-not $Number) { $Number = Get-Random -Minimum 1 -Maximum 9 }
if ($PSCmdlet.ShouldProcess('the lab', 'Break something')) {
    New-Item $lab.LogPath -ItemType Directory -Force | Out-Null
    # Saved first, so a fault that only half works can still be undone.
    @{ Number = $Number; Started = (Get-Date).ToString('o') } | ConvertTo-Json | Set-Content $stateFile
    & $faults[$Number].Break
    Write-Host "`nNew ticket: $($faults[$Number].Report)`n" -ForegroundColor Cyan
}
