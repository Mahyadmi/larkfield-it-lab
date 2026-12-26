<#
.SYNOPSIS
    Gives the server its name and fixed address, then restarts it.
.DESCRIPTION
    Run in the server. A domain controller needs an address that never changes, because every
    computer in the company uses it to find the domain.
#>
#Requires -RunAsAdministrator
[CmdletBinding(SupportsShouldProcess)]
param()
$ErrorActionPreference = 'Stop'
$lab = Import-PowerShellDataFile "$PSScriptRoot\..\config\lab.psd1"
$net = $lab.Network

$cards = @(Get-NetAdapter | Where-Object Status -eq 'Up')
if ($cards.Count -ne 1) { throw "Expected one connected network card but found $($cards.Count)." }
$card = $cards[0].ifIndex

if ($PSCmdlet.ShouldProcess($net.ServerIP, 'Set fixed address')) {
    if (-not (Get-NetIPAddress -InterfaceIndex $card -IPAddress $net.ServerIP -ErrorAction SilentlyContinue)) {
        Set-NetIPInterface -InterfaceIndex $card -AddressFamily IPv4 -Dhcp Disabled
        Get-NetIPAddress -InterfaceIndex $card -AddressFamily IPv4 -ErrorAction SilentlyContinue | Remove-NetIPAddress -Confirm:$false
        Get-NetRoute -InterfaceIndex $card -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Remove-NetRoute -Confirm:$false
        New-NetIPAddress -InterfaceIndex $card -IPAddress $net.ServerIP -PrefixLength $net.Length -DefaultGateway $net.Gateway | Out-Null
    }
    # Public DNS for now. The next script makes this server its own DNS server.
    Set-DnsClientServerAddress -InterfaceIndex $card -ServerAddresses $net.Forwarders
}
Set-TimeZone -Id 'GMT Standard Time'

if ($env:COMPUTERNAME -ne $lab.ServerName -and $PSCmdlet.ShouldProcess($lab.ServerName, 'Rename and restart')) {
    Rename-Computer -NewName $lab.ServerName -Force
    Write-Host 'Restarting to finish the rename. Run 2-Install-Domain.ps1 next.'
    Restart-Computer -Force
}
