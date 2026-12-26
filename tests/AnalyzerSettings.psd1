@{
    ExcludeRules = @(
        'PSAvoidUsingWriteHost'                             # these scripts talk to the person running them
        'PSAvoidUsingConvertToSecureStringWithPlainText'    # passwords are generated in memory, never typed in
        'PSUseShouldProcessForStateChangingFunctions'       # only for private helpers; the public commands have it
        'PSAvoidUsingPositionalParameters'                  # short private helpers read better this way
        'PSUseBOMForUnicodeEncodedFile'
    )
    Rules        = @{ PSUseCompatibleSyntax = @{ Enable = $true; TargetVersions = @('5.1', '7.4') } }
}
