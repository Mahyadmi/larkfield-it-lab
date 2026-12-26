<#
.SYNOPSIS
    Makes the private lab network and two empty virtual machines in Hyper-V.
.DESCRIPTION
    Run this on the Windows 11 Pro PC, not in the server. With VirtualBox, follow docs/setup.md instead.
.EXAMPLE
    .\setup\0-New-HyperVLab.ps1 -ServerIso D:\ISO\server2025.iso -ClientIso D:\ISO\win11.iso
#>
#Requires -RunAsAdministrator
#Requires -Modules Hyper-V
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][ValidateScript({ Test-Path $_ -PathType Leaf })][string]$ServerIso,
    [ValidateScript({ Test-Path $_ -PathType Leaf })][string]$ClientIso,
    [string]$Folder = 'C:\Lab'
)
$ErrorActionPreference = 'Stop'
$lab = Import-PowerShellDataFile "$PSScriptRoot\..\config\lab.psd1"
$network = 'LarkfieldLab'

if (-not (Get-VMSwitch -Name $network -ErrorAction SilentlyContinue)) {
    if ($PSCmdlet.ShouldProcess($network, 'Create private network with internet access')) {
        New-VMSwitch -Name $network -SwitchType Internal | Out-Null
        $card = Get-NetAdapter -Name "vEthernet ($network)"
        New-NetIPAddress -IPAddress $lab.Network.Gateway -PrefixLength $lab.Network.Length -InterfaceIndex $card.ifIndex | Out-Null
        New-NetNat -Name $network -InternalIPInterfaceAddressPrefix $lab.Network.Prefix | Out-Null
    }
}

function New-LabVM {
    [CmdletBinding(SupportsShouldProcess)]
    param([string]$Name, [string]$Iso, [long]$Memory, [string]$Folder, [switch]$Tpm)
    if (Get-VM -Name $Name -ErrorAction SilentlyContinue) { Write-Host "$Name already exists. Left alone."; return }
    if (-not $PSCmdlet.ShouldProcess($Name, 'Create virtual machine')) { return }
    New-Item "$Folder\$Name" -ItemType Directory -Force | Out-Null
    New-VM -Name $Name -Generation 2 -MemoryStartupBytes $Memory -SwitchName $network -Path $Folder `
        -NewVHDPath "$Folder\$Name\$Name.vhdx" -NewVHDSizeBytes 60GB | Out-Null
    Set-VM -Name $Name -ProcessorCount 2 -AutomaticCheckpointsEnabled $false
    Set-VMMemory -VMName $Name -DynamicMemoryEnabled $false
    if ($Tpm) {
        # Windows 11 refuses to install without a TPM.
        Set-VMKeyProtector -VMName $Name -NewLocalKeyProtector
        Enable-VMTPM -VMName $Name
    }
    $dvd = Add-VMDvdDrive -VMName $Name -Path $Iso -Passthru
    Set-VMFirmware -VMName $Name -FirstBootDevice $dvd
    Write-Host "$Name is ready. Open it in Hyper-V Manager, start it, and press a key to boot from the disc."
}

New-LabVM -Name $lab.ServerName -Iso $ServerIso -Memory 4GB -Folder $Folder
if ($ClientIso) { New-LabVM -Name $lab.ClientName -Iso $ClientIso -Memory 4GB -Folder $Folder -Tpm }
