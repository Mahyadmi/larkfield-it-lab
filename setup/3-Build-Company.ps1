<#
.SYNOPSIS
    Fills the empty domain with the company: folders (OUs), groups, 50 people, shares, DHCP and policies.
.DESCRIPTION
    Run in the server after 2-Install-Domain.ps1. Safe to run again: it only adds what is missing.
#>
#Requires -RunAsAdministrator
[CmdletBinding(SupportsShouldProcess)]
param()
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$lab = Import-PowerShellDataFile "$root\config\lab.psd1"
Import-Module ActiveDirectory, GroupPolicy
Import-Module "$root\module\Larkfield" -Force

# After a restart, the directory needs a few minutes before it answers.
$domain = $null
for ($try = 1; -not $domain; $try++) {
    try { $domain = Get-ADDomain; Get-GPO -All | Out-Null }
    catch {
        $domain = $null
        if ($try -ge 30) { throw "The directory isn't answering. Did 2-Install-Domain.ps1 finish? $($_.Exception.Message)" }
        Write-Host 'Waiting for the directory to start...'
        Start-Sleep 10
    }
}
$dn = $domain.DistinguishedName
$top = "OU=$($lab.Company),$dn"

function Add-OU([string]$Name, [string]$Path) {
    if (-not (Get-ADOrganizationalUnit -Filter "Name -eq '$Name'" -SearchBase $Path -SearchScope OneLevel)) {
        New-ADOrganizationalUnit -Name $Name -Path $Path -ProtectedFromAccidentalDeletion $true
    }
}
function Add-Group([string]$Name, [string]$Scope, [string]$About) {
    if (-not (Get-ADGroup -Filter "Name -eq '$Name'")) {
        New-ADGroup -Name $Name -SamAccountName $Name -GroupScope $Scope -Path "OU=Groups,$top" -Description $About
    }
}

Write-Host '1/7 Folders in the directory'
Add-OU $lab.Company $dn
'Staff', 'Leavers', 'Groups', 'Computers', 'Service Accounts' | ForEach-Object { Add-OU $_ $top }
$lab.Departments.Keys | Sort-Object | ForEach-Object { Add-OU $_ "OU=Staff,$top" }
redircmp "OU=Computers,$top" | Out-Null   # new PCs land where our policies apply

Write-Host '2/7 Groups and shared folders'
# People go in a role group (GG). The role group goes in a permission group (DL). Only the
# permission group appears on the folder, so access is changed in one place.
Add-Group 'GG-All-Staff' Global 'Everyone who works here'
foreach ($name in $lab.Departments.Keys) {
    $share = $lab.Departments[$name]
    Add-Group "GG-$share" Global "Everyone in $name"
    Add-Group "DL-$share-Modify" DomainLocal "Can change files in the $share folder"
    Add-ADGroupMember "DL-$share-Modify" -Members "GG-$share"
    $path = Join-Path $lab.SharesPath $share
    New-Item $path -ItemType Directory -Force | Out-Null
    # Remove what the folder inherits, then allow only administrators and this department.
    icacls $path /inheritance:r /grant '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-18:(OI)(CI)F' "$($lab.NetBios)\DL-$share-Modify:(OI)(CI)M" | Out-Null
    if ($LASTEXITCODE) { throw "Could not set permissions on $path" }
    if (-not (Get-SmbShare -Name $share -ErrorAction SilentlyContinue)) {
        # Hides the folder's contents from people who can't open them. The NTFS permissions above do the real work.
        New-SmbShare -Name $share -Path $path -FullAccess 'Authenticated Users' -FolderEnumerationMode AccessBased | Out-Null
    }
}

Write-Host '3/7 People'
foreach ($p in Import-Csv "$root\data\staff.csv") {
    if (Get-ADUser -Filter "EmployeeID -eq '$($p.EmployeeId)'") { continue }
    New-LabStarter -FirstName $p.FirstName -LastName $p.LastName -Department $p.Department -JobTitle $p.JobTitle -EmployeeId $p.EmployeeId | Out-Null
}

Write-Host '4/7 Password and lockout rules'
Set-ADDefaultDomainPasswordPolicy -Identity $lab.Domain -MinPasswordLength 12 -PasswordHistoryCount 24 -ComplexityEnabled $true `
    -MaxPasswordAge '0' -LockoutThreshold 5 -LockoutDuration '00:15:00' -LockoutObservationWindow '00:15:00'
auditpol /set /subcategory:'{0CCE9215-69AE-11D9-BED3-505054503030}' /success:enable /failure:enable | Out-Null   # Logon
auditpol /set /subcategory:'{0CCE923F-69AE-11D9-BED3-505054503030}' /success:enable /failure:enable | Out-Null   # Credential validation
auditpol /set /subcategory:'{0CCE9235-69AE-11D9-BED3-505054503030}' /success:enable /failure:enable | Out-Null   # User account management
auditpol /set /subcategory:'{0CCE9242-69AE-11D9-BED3-505054503030}' /success:enable /failure:enable | Out-Null   # Kerberos sign-in

Write-Host '5/7 Group Policies'
function Add-Policy([string]$Name, [string]$Target, [object[]]$Settings) {
    if (-not (Get-GPO -Name $Name -ErrorAction SilentlyContinue)) { New-GPO -Name $Name | New-GPLink -Target $Target | Out-Null }
    foreach ($s in $Settings) { Set-GPRegistryValue -Name $Name -Key $s.Key -ValueName $s.Name -Type $s.Type -Value $s.Value | Out-Null }
}
Add-Policy 'Staff - Lock screen after 10 minutes' "OU=Staff,$top" @(
    @{ Key = 'HKCU\Software\Policies\Microsoft\Windows\Control Panel\Desktop'; Name = 'ScreenSaveActive'; Type = 'String'; Value = '1' }
    @{ Key = 'HKCU\Software\Policies\Microsoft\Windows\Control Panel\Desktop'; Name = 'ScreenSaverIsSecure'; Type = 'String'; Value = '1' }
    @{ Key = 'HKCU\Software\Policies\Microsoft\Windows\Control Panel\Desktop'; Name = 'ScreenSaveTimeOut'; Type = 'String'; Value = '600' }
)
Add-Policy 'Staff - No Control Panel' "OU=Staff,$top" @(
    @{ Key = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer'; Name = 'NoControlPanel'; Type = 'DWord'; Value = 1 }
)
Add-Policy 'Computers - Sign-in notice' "OU=Computers,$top" @(
    @{ Key = 'HKLM\Software\Microsoft\Windows\CurrentVersion\Policies\System'; Name = 'legalnoticecaption'; Type = 'String'; Value = "$($lab.Company) computer" }
    @{ Key = 'HKLM\Software\Microsoft\Windows\CurrentVersion\Policies\System'; Name = 'legalnoticetext'; Type = 'String'; Value = 'For staff use only. Activity may be recorded.' }
)

Write-Host '6/7 DNS and DHCP'
$net = $lab.Network
Get-NetAdapter | Where-Object Status -eq 'Up' | Set-DnsClientServerAddress -ServerAddresses $net.ServerIP, '127.0.0.1'
Set-DnsServerForwarder -IPAddress $net.Forwarders
if (-not (Get-WindowsFeature DHCP).Installed) { Install-WindowsFeature DHCP -IncludeManagementTools | Out-Null }
$server = "$($lab.ServerName).$($lab.Domain)"
if (-not (Get-DhcpServerInDC | Where-Object DnsName -eq $server)) { Add-DhcpServerInDC -DnsName $server -IPAddress $net.ServerIP }
if (-not (Get-DhcpServerv4Scope | Where-Object Name -eq $lab.Company)) {
    Add-DhcpServerv4Scope -Name $lab.Company -StartRange $net.ScopeStart -EndRange $net.ScopeEnd -SubnetMask $net.Mask
}
Set-DhcpServerv4OptionValue -DnsServer $net.ServerIP -DnsDomain $lab.Domain -Router $net.Gateway

Write-Host '7/7 Recycle bin for deleted accounts'
$bin = Get-ADOptionalFeature -Filter "Name -eq 'Recycle Bin Feature'"
if (-not $bin.EnabledScopes) { Enable-ADOptionalFeature $bin -Scope ForestOrConfigurationSet -Target $lab.Domain -Confirm:$false }

Write-Host "`nDone. Checking the result:`n"
Test-LabHealth | Format-Table -AutoSize
