<#
.SYNOPSIS
    Backs up the directory (system state), shared folders and Group Policies to a second disk.
.EXAMPLE
    .\backup\Backup-Lab.ps1 -Target E:
#>
#Requires -RunAsAdministrator
[CmdletBinding(SupportsShouldProcess)]
param([Parameter(Mandatory)][ValidatePattern('^[D-Zd-z]:$')][string]$Target)
$ErrorActionPreference = 'Stop'
$lab = Import-PowerShellDataFile "$PSScriptRoot\..\config\lab.psd1"
if (-not (Test-Path "$Target\")) { throw "There is no $Target drive. Add a second virtual disk first (see docs/setup.md)." }
if (-not $PSCmdlet.ShouldProcess($Target, 'Back up the server')) { return }

if (-not (Get-WindowsFeature Windows-Server-Backup).Installed) { Install-WindowsFeature Windows-Server-Backup | Out-Null }
$policies = Join-Path $Target ('Policies\{0:yyyy-MM-dd-HHmm}' -f (Get-Date))
New-Item $policies -ItemType Directory -Force | Out-Null
Backup-GPO -All -Path $policies | Out-Null
wbadmin start backup "-backupTarget:$Target" "-include:$($lab.SharesPath)" -systemState -vssFull -quiet
if ($LASTEXITCODE) { throw 'The backup failed. Read the messages above.' }
wbadmin get versions "-backupTarget:$Target"
