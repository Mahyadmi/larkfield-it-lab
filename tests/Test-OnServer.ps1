<#
.SYNOPSIS
    Checks the scripts against a real Windows Server, on a throwaway machine at GitHub.
.DESCRIPTION
    A domain controller has to restart, which GitHub's machines can't do. So this installs the real
    tools, checks that every command and option in the scripts exists, and runs the parts that work
    without a domain: DNS, DHCP, shared folders, and two practice faults.
    It changes the machine it runs on, so never run it on a computer you care about.
#>
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true') { throw 'This is only for the throwaway test machine at GitHub.' }
$root = Split-Path $PSScriptRoot
$lab = Import-PowerShellDataFile "$root\config\lab.psd1"
$script:bad = 0
function Assert-That([string]$What, [scriptblock]$Test) {
    try { $ok = [bool](& $Test); $why = '' } catch { $ok = $false; $why = $_.Exception.Message }
    Write-Host "$(if ($ok) { '  ok  ' } else { ' FAIL ' }) $What $why"
    if (-not $ok) { $script:bad++ }
}

Write-Host (Get-CimInstance Win32_OperatingSystem).Caption
$features = 'AD-Domain-Services', 'DNS', 'DHCP', 'GPMC', 'RSAT-AD-PowerShell', 'Windows-Server-Backup', 'Hyper-V-PowerShell'
Install-WindowsFeature $features -IncludeManagementTools | Format-Table Success, RestartNeeded | Out-Host

Write-Host 'Every command and option'
Import-Module "$root\module\Larkfield" -Force
$files = Get-ChildItem $root -Recurse -Include *.ps1, *.psm1 | Where-Object FullName -notmatch '\\tests\\'
$count = 0
foreach ($file in $files) {
    $tree = [Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$null)
    $own = $tree.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $true).Name
    foreach ($call in $tree.FindAll({ $args[0] -is [Management.Automation.Language.CommandAst] }, $true)) {
        $name = $call.GetCommandName()
        if (-not $name -or $name -in $own -or $name -eq 'dotnet') { continue }
        $count++
        $command = Get-Command $name -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($command.CommandType -eq 'Alias') { $command = $command.ResolvedCommand }
        $where = "$($file.Name):$($call.Extent.StartLineNumber) $name"
        if (-not $command) { Assert-That "$where is missing" { $false }; continue }
        if ($command.CommandType -eq 'Application') { continue }
        foreach ($option in $call.CommandElements | Where-Object { $_ -is [Management.Automation.Language.CommandParameterAst] }) {
            try { $command.ResolveParameter($option.ParameterName) | Out-Null }
            catch { Assert-That "$where has no option -$($option.ParameterName)" { $false } }
        }
    }
}
Assert-That "checked $count commands" { $count -gt 100 }

Write-Host 'Domain'
Assert-That 'Windows accepts the domain settings' {
    $check = Test-ADDSForestInstallation -DomainName $lab.Domain -DomainNetbiosName $lab.NetBios -InstallDns `
        -SafeModeAdministratorPassword (ConvertTo-SecureString "Tst-$([guid]::NewGuid())" -AsPlainText -Force) -WarningAction SilentlyContinue
    $check | Format-List | Out-Host
    # The only complaint allowed is about this machine's own Administrator password, which GitHub controls.
    -not ($check | Where-Object { $_.Status -eq 'Error' -and $_.Message -notmatch 'Administrator' })
}

Write-Host 'Sign-in recording'
$setup = Get-Content "$root\setup\3-Build-Company.ps1" -Raw
foreach ($id in [regex]::Matches($setup, '\{0CCE[0-9A-F-]+\}').Value) {
    auditpol /set /subcategory:"$id" /success:enable /failure:enable | Out-Null
    Assert-That "auditpol accepts $id" { $LASTEXITCODE -eq 0 }
}

Write-Host 'Shared folder'
New-LocalGroup 'DL-Sales-Modify' | Out-Null
$path = Join-Path $lab.SharesPath 'Sales'
New-Item $path -ItemType Directory -Force | Out-Null
icacls $path /inheritance:r /grant '*S-1-5-32-544:(OI)(CI)F' '*S-1-5-18:(OI)(CI)F' "$env:COMPUTERNAME\DL-Sales-Modify:(OI)(CI)M" | Out-Null
Assert-That 'icacls sets the permissions' { $LASTEXITCODE -eq 0 -and @((Get-Acl $path).Access).Count -eq 3 }
New-SmbShare -Name Sales -Path $path -FullAccess 'Authenticated Users' -FolderEnumerationMode AccessBased | Out-Null
Assert-That 'the share exists' { Get-SmbShare Sales }

Write-Host 'DNS and DHCP, broken and fixed by the practice faults'
# Point the scripts at this machine instead of DC01.
(Get-Content "$root\config\lab.psd1" -Raw) -replace "ServerIP   = '[^']+'", "ServerIP   = '127.0.0.1'" | Set-Content "$root\config\lab.psd1"
$lab = Import-PowerShellDataFile "$root\config\lab.psd1"
Start-Service DNS, DHCPServer
Set-DnsServerForwarder -IPAddress $lab.Network.Forwarders
Add-DhcpServerv4Scope -Name $lab.Company -StartRange $lab.Network.ScopeStart -EndRange $lab.Network.ScopeEnd -SubnetMask $lab.Network.Mask
Set-DhcpServerv4OptionValue -DnsDomain $lab.Domain -Router $lab.Network.Gateway
$fault = "$root\faults\Fault.ps1"
$state = Join-Path $lab.LogPath 'fault.json'
foreach ($n in 1, 2) {
    & $fault -Start -Number $n
    & $fault -Check
    Assert-That "fault $n really breaks something" { Test-Path $state }
    & $fault -Undo
    & $fault -Start -Number $n
    if ($n -eq 1) { Set-DnsServerForwarder -IPAddress $lab.Network.Forwarders -UseRootHint $true; Clear-DnsServerCache -Force }
    else { Get-DhcpServerv4Scope | Set-DhcpServerv4Scope -State Active }
    & $fault -Check
    Assert-That "fault $n is seen as fixed" { -not (Test-Path $state) }
    if (Test-Path $state) { & $fault -Undo }
}
Import-Module "$root\module\Larkfield" -Force
$health = @(Test-LabHealth)
$health | Format-Table -AutoSize | Out-String -Width 200 | Write-Host
foreach ($name in 'DNS service is running', 'DHCP service is running', 'Internet names work', 'DHCP is giving out addresses') {
    Assert-That "health check: $name" { ($health | Where-Object Check -eq $name).Result -eq 'OK' }
}

Write-Host 'Failed sign-in report'
Add-Type -AssemblyName System.DirectoryServices.AccountManagement
$context = New-Object DirectoryServices.AccountManagement.PrincipalContext 'Machine'
$context.ValidateCredentials('nobody-here', 'wrong') | Out-Null
Start-Sleep 3
Assert-That 'finds a failed sign-in in the real log' { Get-LabFailedSignIn -Hours 1 | Where-Object UserName -eq 'nobody-here' }

Write-Host "`n$script:bad problems"
if ($script:bad) { exit 1 }
