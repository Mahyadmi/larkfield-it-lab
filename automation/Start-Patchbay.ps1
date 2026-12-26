<#
.SYNOPSIS
    Starts Patchbay on this server with automation turned on.
.DESCRIPTION
    Makes the secret token the first time, in a file only administrators can read.
.EXAMPLE
    .\automation\Start-Patchbay.ps1 -Folder C:\patchbay
#>
#Requires -RunAsAdministrator
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][ValidateScript({ Test-Path "$_\src\Patchbay\Patchbay.csproj" })][string]$Folder,
    # An IT team account in Patchbay for the script to work as
    [string]$Account = 'robot@larkfield.example'
)
$ErrorActionPreference = 'Stop'
$folderPath = "$env:ProgramData\LarkfieldLab"
$tokenFile = "$folderPath\patchbay-token.txt"
if (-not $PSCmdlet.ShouldProcess($Folder, 'Start Patchbay with automation')) { return }

if (-not (Test-Path $tokenFile)) {
    New-Item $folderPath -ItemType Directory -Force | Out-Null
    icacls $folderPath /inheritance:r /grant '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-18:(OI)(CI)F' | Out-Null
    if ($LASTEXITCODE) { throw "Could not protect $folderPath" }
    $bytes = New-Object byte[] 32
    $random = [Security.Cryptography.RandomNumberGenerator]::Create()
    $random.GetBytes($bytes)
    $random.Dispose()
    Set-Content $tokenFile ([BitConverter]::ToString($bytes) -replace '-', '') -Encoding ASCII
}
$env:Automation__Token = (Get-Content $tokenFile -Raw).Trim()
$env:Automation__Email = $Account
dotnet run --project "$Folder\src\Patchbay"
