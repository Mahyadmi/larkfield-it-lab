# Everyday account tasks for the lab. Written for Windows PowerShell 5.1, which every Windows Server has.
$ErrorActionPreference = 'Stop'
$script:Lab = Import-PowerShellDataFile "$PSScriptRoot/../../config/lab.psd1"

# ---------- Helpers ----------

function Get-LabPath([string]$Folder) {
    $domain = ($script:Lab.Domain.Split('.') | ForEach-Object { "DC=$_" }) -join ','
    "$Folder,OU=$($script:Lab.Company),$domain"
}

function Write-LabLog([string]$Text) {
    New-Item $script:Lab.LogPath -ItemType Directory -Force | Out-Null
    $line = '{0:yyyy-MM-dd HH:mm:ss}  {1}  {2}' -f (Get-Date), [Environment]::UserName, $Text
    Add-Content (Join-Path $script:Lab.LogPath 'accounts.log') $line -Encoding UTF8
}

function Get-RandomIndex([int]$Max) {
    # Get-Random isn't meant for secrets, so this uses the system's secure generator.
    # Values that would make some results more likely than others are thrown away.
    $random = [Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $bytes = New-Object byte[] 4
        $limit = [uint32]::MaxValue - ([uint32]::MaxValue % $Max)
        do { $random.GetBytes($bytes); $value = [BitConverter]::ToUInt32($bytes, 0) } while ($value -ge $limit)
        [int]($value % $Max)
    }
    finally { $random.Dispose() }
}

function New-LabPassword([int]$Length = 16) {
    # No 0/O or 1/l/I, because someone may have to read this out over the phone.
    $sets = 'ABCDEFGHJKLMNPQRSTUVWXYZ', 'abcdefghijkmnopqrstuvwxyz', '23456789', '!#%+=?@'
    $all = -join $sets
    $chars = @($sets | ForEach-Object { $_[(Get-RandomIndex $_.Length)] })   # one of each kind
    while ($chars.Count -lt $Length) { $chars += $all[(Get-RandomIndex $all.Length)] }
    for ($i = $chars.Count - 1; $i -gt 0; $i--) {
        $j = Get-RandomIndex ($i + 1)
        $chars[$i], $chars[$j] = $chars[$j], $chars[$i]
    }
    -join $chars
}

function ConvertTo-PlainText([string]$Text) {
    # "O'Connor" becomes "oconnor", and accents are removed
    $split = $Text.Normalize([Text.NormalizationForm]::FormD).ToLowerInvariant()
    $split -replace '[^a-z]', ''
}

function Get-FreeUserName([string]$FirstName, [string]$LastName) {
    $first = ConvertTo-PlainText $FirstName
    $last = ConvertTo-PlainText $LastName
    if (-not $first -or -not $last) { throw "Can't make a username from '$FirstName $LastName'. Create this account by hand." }
    $base = $first.Substring(0, 1) + $last
    if ($base.Length -gt 17) { $base = $base.Substring(0, 17) }   # Windows allows 20, so this leaves room for a number
    for ($n = 1; $n -lt 100; $n++) {
        $name = if ($n -eq 1) { $base } else { "$base$n" }
        if (-not (Get-ADUser -LDAPFilter "(sAMAccountName=$name)")) { return $name }
    }
    throw "No free username for $FirstName $LastName."
}

function Get-LabStaffMember([string]$UserName, [switch]$AllowLeaver) {
    if ($UserName -notmatch '^[A-Za-z0-9]{2,20}$') { throw "'$UserName' isn't a valid username." }
    $user = Get-ADUser -LDAPFilter "(sAMAccountName=$UserName)" -Properties MemberOf, LockedOut, DisplayName
    if (-not $user) { throw "There is no account called '$UserName'." }
    # Keeps these tools away from administrators, service accounts and anything else outside the company's folder.
    $isStaff = $user.DistinguishedName -like "*,$(Get-LabPath 'OU=Staff')"
    $isLeaver = $user.DistinguishedName -like "*,$(Get-LabPath 'OU=Leavers')"
    if (-not ($isStaff -or ($AllowLeaver -and $isLeaver))) { throw "'$UserName' isn't a current staff account, so this tool won't change it." }
    $user
}

# ---------- Commands ----------

function New-LabStarter {
    <#
    .SYNOPSIS
        Creates an account for a new starter, with the right folder, groups and details.
    .DESCRIPTION
        The account gets a random password that nobody is shown. Run Reset-LabPassword when you
        hand the account over, so no password is ever written in a ticket or a log.
    .EXAMPLE
        New-LabStarter -FirstName Sam -LastName Lee -Department Sales -JobTitle 'Sales Executive'
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][ValidatePattern("^\p{L}[\p{L} '\-]{0,39}$")][string]$FirstName,
        [Parameter(Mandatory)][ValidatePattern("^\p{L}[\p{L} '\-]{0,39}$")][string]$LastName,
        [Parameter(Mandatory)][string]$Department,
        [Parameter(Mandatory)][ValidateLength(2, 64)][string]$JobTitle,
        [ValidatePattern('^\d{1,10}$')][string]$EmployeeId,
        # Where the request came from, such as "Patchbay T-12". The same request never makes two accounts.
        [ValidatePattern('^[A-Za-z0-9 \-]{1,60}$')][string]$Reference
    )
    $known = $script:Lab.Departments.Keys | Where-Object { $_ -eq $Department }
    if (-not $known) { throw "'$Department' isn't a department. Choose from: $(($script:Lab.Departments.Keys | Sort-Object) -join ', ')." }

    $groups = 'GG-All-Staff', "GG-$($script:Lab.Departments[$known])"

    if ($Reference) {
        $existing = Get-ADUser -LDAPFilter "(info=$Reference)" -Properties DisplayName
        if ($existing) {
            # An earlier try may have stopped halfway, so finish what it started.
            if (-not $existing.Enabled -and $PSCmdlet.ShouldProcess($existing.SamAccountName, 'Finish setting up account')) {
                foreach ($group in $groups) { Add-ADGroupMember -Identity $group -Members $existing.SamAccountName }
                Enable-ADAccount -Identity $existing.SamAccountName
                Write-LabLog "Finished setting up $($existing.SamAccountName). $Reference"
            }
            return [pscustomobject]@{ UserName = $existing.SamAccountName; Name = $existing.DisplayName; Department = $known; Created = $false }
        }
    }

    $userName = Get-FreeUserName $FirstName $LastName
    $display = "$FirstName $LastName"
    $path = Get-LabPath "OU=$known,OU=Staff"
    # Two people in one folder can't share a name, so the second one gets their username added.
    $name = $display
    if (Get-ADUser -LDAPFilter "(cn=$($display -replace "[^\p{L} '\-]", ''))") { $name = "$display ($userName)" }
    if (-not $PSCmdlet.ShouldProcess($userName, "Create account for $display")) { return }

    $details = @{
        Name = $name; DisplayName = $display; GivenName = $FirstName; Surname = $LastName
        SamAccountName = $userName; UserPrincipalName = "$userName@$($script:Lab.Domain)"
        Department = $known; Title = $JobTitle; Company = $script:Lab.Company; Path = $path
        AccountPassword = (ConvertTo-SecureString (New-LabPassword 24) -AsPlainText -Force)
        ChangePasswordAtLogon = $true; Enabled = $false
    }
    if ($EmployeeId) { $details.EmployeeID = $EmployeeId }
    if ($Reference) { $details.OtherAttributes = @{ info = $Reference } }
    New-ADUser @details
    # Switched on last, so a half-finished account can't be used.
    foreach ($group in $groups) { Add-ADGroupMember -Identity $group -Members $userName }
    Enable-ADAccount -Identity $userName

    Write-LabLog "Created $userName for $display in $known. $Reference".TrimEnd()
    [pscustomobject]@{ UserName = $userName; Name = $display; Department = $known; Created = $true }
}

function Disable-LabLeaver {
    <#
    .SYNOPSIS
        Shuts down a leaver's account without deleting it.
    .DESCRIPTION
        Disables the account, changes the password, removes every group and moves it to Leavers.
        The old groups are written to the log in case the person comes back or it was a mistake.
    .EXAMPLE
        Disable-LabLeaver -UserName slee
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param([Parameter(Mandatory)][string]$UserName)

    $user = Get-LabStaffMember $UserName -AllowLeaver
    if ($user.DistinguishedName -like "*,$(Get-LabPath 'OU=Leavers')") {
        return [pscustomobject]@{ UserName = $user.SamAccountName; Name = $user.DisplayName; GroupsRemoved = 0 }   # already done
    }
    if (-not $PSCmdlet.ShouldProcess($user.DisplayName, 'Disable account and remove access')) { return }

    Disable-ADAccount -Identity $user.SamAccountName
    Set-ADAccountPassword -Identity $user.SamAccountName -Reset -NewPassword (ConvertTo-SecureString (New-LabPassword 24) -AsPlainText -Force)
    $groups = @($user.MemberOf)
    Write-LabLog "Disabled $($user.SamAccountName). Groups were: $(($groups | Sort-Object) -join ' | ')"
    foreach ($group in $groups) { Remove-ADGroupMember -Identity $group -Members $user.SamAccountName -Confirm:$false }
    Set-ADUser -Identity $user.SamAccountName -Description ('Left on {0:yyyy-MM-dd}' -f (Get-Date))
    Move-ADObject -Identity $user.DistinguishedName -TargetPath (Get-LabPath 'OU=Leavers')
    [pscustomobject]@{ UserName = $user.SamAccountName; Name = $user.DisplayName; GroupsRemoved = $groups.Count }
}

function Reset-LabPassword {
    <#
    .SYNOPSIS
        Sets a temporary password, unlocks the account and makes the person choose a new one.
    .DESCRIPTION
        Shows the temporary password once. Check who you're talking to before you give it to them.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$UserName)

    $user = Get-LabStaffMember $UserName
    if (-not $PSCmdlet.ShouldProcess($user.DisplayName, 'Reset password')) { return }
    $password = New-LabPassword
    Set-ADAccountPassword -Identity $user.SamAccountName -Reset -NewPassword (ConvertTo-SecureString $password -AsPlainText -Force)
    Set-ADUser -Identity $user.SamAccountName -ChangePasswordAtLogon $true
    Unlock-ADAccount -Identity $user.SamAccountName
    Write-LabLog "Reset the password for $($user.SamAccountName)"
    [pscustomobject]@{ UserName = $user.SamAccountName; Name = $user.DisplayName; TemporaryPassword = $password }
}

function Unlock-LabAccount {
    <#
    .SYNOPSIS
        Unlocks an account after too many wrong passwords. The password stays the same.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)][string]$UserName)

    $user = Get-LabStaffMember $UserName
    if (-not $user.LockedOut) { Write-Warning "$($user.SamAccountName) isn't locked. Check that it's enabled and hasn't expired."; return }
    if (-not $PSCmdlet.ShouldProcess($user.DisplayName, 'Unlock account')) { return }
    Unlock-ADAccount -Identity $user.SamAccountName
    Write-LabLog "Unlocked $($user.SamAccountName)"
}

function Get-LabFailedSignIn {
    <#
    .SYNOPSIS
        Lists failed sign-ins and lockouts from the domain controller's security log.
    .EXAMPLE
        Get-LabFailedSignIn -Hours 24 | Group-Object UserName | Sort-Object Count -Descending
    #>
    [CmdletBinding()]
    param([ValidateRange(1, 720)][int]$Hours = 24)

    # 4625 = failed sign-in on this server, 4771 = failed Kerberos sign-in from another PC, 4740 = account locked
    $kinds = @{ 4625 = 'Failed sign-in'; 4771 = 'Failed sign-in'; 4740 = 'Account locked' }
    $filter = @{ LogName = 'Security'; Id = @(4625, 4771, 4740); StartTime = (Get-Date).AddHours(-$Hours) }
    try { $events = Get-WinEvent -FilterHashtable $filter }
    catch {
        if ($_.FullyQualifiedErrorId -like 'NoMatchingEventsFound*') { return }
        throw
    }
    foreach ($e in $events) {
        $data = @{}
        foreach ($item in ([xml]$e.ToXml()).Event.EventData.Data) { $data[$item.Name] = $item.'#text' }
        # A lockout event keeps the name of the PC in TargetDomainName.
        $from = if ($e.Id -eq 4740) { $data.TargetDomainName } else { "$($data.IpAddress)" -replace '^::ffff:', '' }
        [pscustomobject]@{ Time = $e.TimeCreated; UserName = $data.TargetUserName; Event = $kinds[[int]$e.Id]; From = $from }
    }
}

function Test-LabHealth {
    <#
    .SYNOPSIS
        Checks the services and settings that the lab depends on.
    #>
    [CmdletBinding()]
    param()
    $lab = $script:Lab
    $checks = [ordered]@{
        'Directory service is running'  = { (Get-Service NTDS).Status -eq 'Running' }
        'DNS service is running'        = { (Get-Service DNS).Status -eq 'Running' }
        'DHCP service is running'       = { (Get-Service DHCPServer).Status -eq 'Running' }
        'PCs can find the domain'       = { [bool](Resolve-DnsName "_ldap._tcp.dc._msdcs.$($lab.Domain)" -Type SRV -Server $lab.Network.ServerIP) }
        'Internet names work'           = { [bool](Resolve-DnsName 'www.microsoft.com' -Type A -Server $lab.Network.ServerIP -DnsOnly) }
        'DHCP is giving out addresses'  = { (Get-DhcpServerv4Scope | Where-Object Name -eq $lab.Company).State -eq 'Active' }
        'Every department has a share'  = { @($lab.Departments.Values | Where-Object { -not (Get-SmbShare -Name $_ -ErrorAction SilentlyContinue) }).Count -eq 0 }
        'More than 5 GB of disk free'   = { (Get-PSDrive C).Free -gt 5GB }
    }
    foreach ($name in $checks.Keys) {
        $detail = ''
        try { $ok = [bool](& $checks[$name]) } catch { $ok = $false; $detail = $_.Exception.Message }
        [pscustomobject]@{ Check = $name; Result = $(if ($ok) { 'OK' } else { 'PROBLEM' }); Detail = $detail }
    }
}

Export-ModuleMember -Function New-LabStarter, Disable-LabLeaver, Reset-LabPassword, Unlock-LabAccount, Get-LabFailedSignIn, Test-LabHealth
