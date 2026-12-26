Describe 'Account tools' {
    BeforeAll {
        $script:root = Split-Path $PSScriptRoot
        Import-Module "$PSScriptRoot/FakeDirectory/FakeDirectory.psm1" -Force -Global
        Import-Module "$root/module/Larkfield/Larkfield.psd1" -Force -Global
        $script:logs = Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid())
        & (Get-Module Larkfield) { param($p) $script:Lab.LogPath = $p } $logs
        function script:Add-Sam { New-LabStarter -FirstName Sam -LastName Lee -Department Sales -JobTitle 'Sales Executive' }
    }
    AfterAll { Remove-Item $logs -Recurse -Force -ErrorAction SilentlyContinue; Remove-Module Larkfield, FakeDirectory }
    BeforeEach { Reset-FakeDirectory }

    It 'creates a starter in the right folder and groups' {
        (Add-Sam).UserName | Should -Be 'slee'
        $u = Get-ADUser slee
        $u.DistinguishedName | Should -Be 'CN=Sam Lee,OU=Sales,OU=Staff,OU=Larkfield,DC=ad,DC=larkfield,DC=example'
        ($u.MemberOf | Sort-Object) -join ',' | Should -Be 'GG-All-Staff,GG-Sales'
        $u.Enabled | Should -Be $true
        $u.MustChange | Should -Be $true
    }
    It 'gives two people with the same name different accounts' {
        Add-Sam | Out-Null
        (Add-Sam).UserName | Should -Be 'slee2'
        (Get-ADUser slee2).Name | Should -Be 'Sam Lee (slee2)'
    }
    It 'handles apostrophes, accents and long names' {
        $e = [char]0xE9
        (New-LabStarter -FirstName "Ren$e" -LastName "O'Connor-Smythe-Fitzwilliam" -Department IT -JobTitle Tester).UserName | Should -Be 'roconnorsmythefit'
    }
    It 'refuses names that could change a directory search' {
        { New-LabStarter -FirstName 'Sam)(cn=*' -LastName Lee -Department Sales -JobTitle Tester } | Should -Throw
    }
    It 'refuses a department that does not exist' {
        { New-LabStarter -FirstName Sam -LastName Lee -Department 'Domain Admins' -JobTitle Tester } | Should -Throw "isn't a department"
    }
    It 'never shows or logs a starter password' {
        $made = Add-Sam
        $made.PSObject.Properties.Name -contains 'Password' | Should -Be $false
        (Get-Content "$logs/accounts.log" -Raw).Contains((Get-ADUser slee).Password) | Should -Be $false
    }
    It 'makes one account for one request, however often it runs' {
        $p = @{ FirstName = 'Sam'; LastName = 'Lee'; Department = 'Sales'; JobTitle = 'Tester'; Reference = 'Patchbay T-9' }
        New-LabStarter @p | Out-Null
        $again = New-LabStarter @p
        $again.Created | Should -Be $false
        $again.UserName | Should -Be 'slee'
    }
    It 'finishes an account that stopped halfway' {
        $p = @{ FirstName = 'Sam'; LastName = 'Lee'; Department = 'Sales'; JobTitle = 'Tester'; Reference = 'Patchbay T-9' }
        Set-FakeFailure Add-ADGroupMember
        { New-LabStarter @p } | Should -Throw
        (Get-ADUser slee).Enabled | Should -Be $false
        Set-FakeFailure ''
        New-LabStarter @p | Out-Null
        (Get-ADUser slee).Enabled | Should -Be $true
        @((Get-ADUser slee).MemberOf).Count | Should -Be 2
    }
    It 'shuts down a leaver but keeps the account' {
        Add-Sam | Out-Null
        $old = (Get-ADUser slee).Password
        (Disable-LabLeaver slee -Confirm:$false).GroupsRemoved | Should -Be 2
        $u = Get-ADUser slee
        $u.Enabled | Should -Be $false
        $u.Password | Should -Not -Be $old
        @($u.MemberOf).Count | Should -Be 0
        $u.DistinguishedName | Should -BeLike '*,OU=Leavers,OU=Larkfield,*'
        Get-Content "$logs/accounts.log" -Raw | Should -Match 'GG-Sales'
    }
    It 'can run a leaver twice, or again after it stopped halfway' {
        Add-Sam | Out-Null
        Set-FakeFailure Move-ADObject
        { Disable-LabLeaver slee -Confirm:$false } | Should -Throw
        Set-FakeFailure ''
        Disable-LabLeaver slee -Confirm:$false | Out-Null
        { Disable-LabLeaver slee -Confirm:$false } | Should -Not -Throw
    }
    It 'will not touch accounts outside the staff folder' {
        Add-FakeOutsider Administrator
        { Disable-LabLeaver Administrator -Confirm:$false } | Should -Throw "isn't a current staff account"
        { Reset-LabPassword Administrator } | Should -Throw "isn't a current staff account"
        (Get-ADUser Administrator).Enabled | Should -Be $true
    }
    It 'resets a password, unlocks the account and asks for a new one' {
        Add-Sam | Out-Null
        Lock-FakeUser slee
        $result = Reset-LabPassword slee
        $u = Get-ADUser slee
        $u.Password | Should -Be $result.TemporaryPassword
        $u.LockedOut | Should -Be $false
        $u.MustChange | Should -Be $true
        (Get-Content "$logs/accounts.log" -Raw).Contains($result.TemporaryPassword) | Should -Be $false
    }
    It 'makes passwords that always meet the rules' {
        $all = 1..200 | ForEach-Object { & (Get-Module Larkfield) { New-LabPassword } }
        @($all | Where-Object { $_.Length -ne 16 -or $_ -cnotmatch '[A-Z]' -or $_ -cnotmatch '[a-z]' -or $_ -notmatch '\d' -or $_ -notmatch '[!#%+=?@]' }).Count | Should -Be 0
        @($all | Select-Object -Unique).Count | Should -Be 200
    }
    It 'changes nothing with -WhatIf' {
        New-LabStarter -FirstName Sam -LastName Lee -Department Sales -JobTitle Tester -WhatIf
        Get-ADUser -LDAPFilter '(sAMAccountName=slee)' | Should -Be $null
    }
    It 'loads all 50 invented people' {
        $people = @(Import-Csv "$root/data/staff.csv")
        foreach ($p in $people) { New-LabStarter -FirstName $p.FirstName -LastName $p.LastName -Department $p.Department -JobTitle $p.JobTitle -EmployeeId $p.EmployeeId | Out-Null }
        $people.Count | Should -Be 50
        'tsingh', 'dhughes', 'mhorvat' | ForEach-Object { (Get-ADUser $_).Department | Should -Be 'Sales' }   # the fault scripts need these
        (Get-ADUser emorton2).Name | Should -Be 'Ella Morton (emorton2)'
    }
}
