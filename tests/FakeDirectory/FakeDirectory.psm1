# A small stand-in for Active Directory that lives in memory, so the account tools can be tested
# on any computer. It copies only the behaviour the tools depend on.
$script:Users = @{}
$script:Groups = @{}
$script:FailOn = $null
$script:Base = 'OU=Larkfield,DC=ad,DC=larkfield,DC=example'

function Reset-FakeDirectory {
    $script:Users = @{}; $script:FailOn = $null; $script:Groups = @{}
    'GG-All-Staff', 'GG-Finance', 'GG-HR', 'GG-IT', 'GG-Marketing', 'GG-Operations', 'GG-Sales' | ForEach-Object { $script:Groups[$_] = @() }
}
function Set-FakeFailure([string]$Command) { $script:FailOn = $Command }
function Assert-Works([string]$Command) { if ($script:FailOn -eq $Command) { throw "Simulated failure in $Command" } }
function Get-One([string]$Identity) {
    if (-not $script:Users.ContainsKey($Identity)) { throw "Cannot find an object with identity: '$Identity'" }
    $script:Users[$Identity]
}
function Get-ADUser {
    param([Parameter(Position = 0)]$Identity, [string]$LDAPFilter, $Properties)
    $found = if ($LDAPFilter) {
        if ($LDAPFilter -notmatch '^\((\w+)=([^()*\\]+)\)$') { throw "The search filter cannot be recognized: $LDAPFilter" }
        $field, $value = $Matches[1], $Matches[2]
        if ($field -eq 'cn') { $field = 'Name' }
        @($script:Users.Values | Where-Object { $_.$field -eq $value })
    } else { Get-One $Identity }
    foreach ($u in $found) {
        $copy = $u.PSObject.Copy()
        $copy.MemberOf = @($script:Groups.Keys | Where-Object { $script:Groups[$_] -contains $u.SamAccountName })
        $copy
    }
}
function New-ADUser {
    param($Name, $DisplayName, $GivenName, $Surname, $SamAccountName, $UserPrincipalName, $Department, $Title, $Company, $Path,
        [securestring]$AccountPassword, [bool]$ChangePasswordAtLogon, [bool]$Enabled, $EmployeeID, [hashtable]$OtherAttributes)
    Assert-Works New-ADUser
    if ($script:Users.ContainsKey($SamAccountName)) { throw 'The specified account already exists' }
    $dn = "CN=$Name,$Path"
    if ($script:Users.Values | Where-Object DistinguishedName -eq $dn) { throw 'An attempt was made to add an object with a name that is already in use' }
    $script:Users[$SamAccountName] = [pscustomobject]@{
        SamAccountName = $SamAccountName; Name = $Name; DisplayName = $DisplayName; DistinguishedName = $dn; Department = $Department; Title = $Title
        Enabled = $Enabled; LockedOut = $false; MustChange = $ChangePasswordAtLogon; EmployeeID = $EmployeeID; Description = ''
        Password = (New-Object Net.NetworkCredential '', $AccountPassword).Password
        info = $(if ($OtherAttributes) { $OtherAttributes.info }); MemberOf = @()
    }
}
function Add-ADGroupMember {
    param($Identity, $Members)
    Assert-Works Add-ADGroupMember
    if (-not $script:Groups.ContainsKey($Identity)) { throw "No group $Identity" }
    Get-One $Members | Out-Null
    $script:Groups[$Identity] = @($script:Groups[$Identity]) + $Members | Select-Object -Unique
}
function Remove-ADGroupMember { param($Identity, $Members, [switch]$Confirm) $null = $Confirm; $script:Groups[$Identity] = @($script:Groups[$Identity] | Where-Object { $_ -ne $Members }) }
function Enable-ADAccount { param($Identity) (Get-One $Identity).Enabled = $true }
function Disable-ADAccount { param($Identity) (Get-One $Identity).Enabled = $false }
function Unlock-ADAccount { param($Identity) (Get-One $Identity).LockedOut = $false }
function Set-ADAccountPassword { param($Identity, [switch]$Reset, [securestring]$NewPassword) $null = $Reset; (Get-One $Identity).Password = (New-Object Net.NetworkCredential '', $NewPassword).Password }
function Set-ADUser {
    param($Identity, $Description, $ChangePasswordAtLogon)
    $u = Get-One $Identity
    if ($Description) { $u.Description = $Description }
    if ($null -ne $ChangePasswordAtLogon) { $u.MustChange = $ChangePasswordAtLogon }
}
function Move-ADObject {
    param($Identity, $TargetPath)
    Assert-Works Move-ADObject
    $u = $script:Users.Values | Where-Object DistinguishedName -eq $Identity
    $u.DistinguishedName = "CN=$($u.Name),$TargetPath"
}
function Add-FakeOutsider([string]$SamAccountName) {
    New-ADUser -Name $SamAccountName -SamAccountName $SamAccountName -Path "OU=Service Accounts,$script:Base" -Enabled $true -AccountPassword (ConvertTo-SecureString 'x' -AsPlainText -Force)
}
function Lock-FakeUser([string]$SamAccountName) { (Get-One $SamAccountName).LockedOut = $true }
Reset-FakeDirectory
Export-ModuleMember -Function *-AD*, *-Fake*
