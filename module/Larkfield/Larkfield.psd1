@{
    RootModule        = 'Larkfield.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '5b0f6a53-0b61-4e0e-9f0b-3c6b0c0f7d21'
    Author            = 'Mahyad Mirzabagheri'
    Description       = 'Everyday account tasks for the Larkfield lab domain.'
    PowerShellVersion = '5.1'
    FunctionsToExport = 'New-LabStarter', 'Disable-LabLeaver', 'Reset-LabPassword', 'Unlock-LabAccount', 'Get-LabFailedSignIn', 'Test-LabHealth'
    CmdletsToExport   = @()
    AliasesToExport   = @()
}
