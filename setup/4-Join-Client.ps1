<#
.SYNOPSIS
    Joins the Windows 11 virtual machine to the domain and restarts it.
.DESCRIPTION
    Run in PC01. The PC must be Windows 11 Pro or Enterprise, because Home can't join a domain.
#>
#Requires -RunAsAdministrator
[CmdletBinding(SupportsShouldProcess)]
param()
$ErrorActionPreference = 'Stop'
$lab = Import-PowerShellDataFile "$PSScriptRoot\..\config\lab.psd1"

if (-not (Resolve-DnsName "_ldap._tcp.dc._msdcs.$($lab.Domain)" -Type SRV -ErrorAction SilentlyContinue)) {
    throw "This PC can't find the domain. Run 'ipconfig /all' and check that the DNS server is $($lab.Network.ServerIP)."
}
if ($PSCmdlet.ShouldProcess($lab.ClientName, "Join $($lab.Domain) and restart")) {
    $joinArgs = @{ DomainName = $lab.Domain; Credential = (Get-Credential "$($lab.NetBios)\Administrator"); Restart = $true; Force = $true }
    if ($env:COMPUTERNAME -ne $lab.ClientName) { $joinArgs.NewName = $lab.ClientName }
    Add-Computer @joinArgs
}
