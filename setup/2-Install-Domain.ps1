<#
.SYNOPSIS
    Installs Active Directory and DNS, and makes this server the first domain controller.
.DESCRIPTION
    Run in the server. It asks for a recovery (DSRM) password, which you need if the directory
    ever has to be restored. The server restarts by itself at the end.
#>
#Requires -RunAsAdministrator
[CmdletBinding(SupportsShouldProcess)]
param()
$ErrorActionPreference = 'Stop'
$lab = Import-PowerShellDataFile "$PSScriptRoot\..\config\lab.psd1"

if ($env:COMPUTERNAME -ne $lab.ServerName) { throw 'Run 1-Set-ServerBasics.ps1 first. The name is hard to change later.' }
if ((Get-CimInstance Win32_ComputerSystem).DomainRole -ge 4) { Write-Host 'This is already a domain controller.'; return }

if ($PSCmdlet.ShouldProcess($lab.Domain, 'Create a new Active Directory forest')) {
    Install-WindowsFeature AD-Domain-Services, DNS -IncludeManagementTools | Out-Null
    Install-ADDSForest -DomainName $lab.Domain -DomainNetbiosName $lab.NetBios -InstallDns -Force `
        -SafeModeAdministratorPassword (Read-Host 'Choose a recovery (DSRM) password' -AsSecureString)
}
