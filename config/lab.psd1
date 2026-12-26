# Every setting for the lab lives here, so no script has a name or address typed into it.
@{
    Company     = 'Larkfield'
    Domain      = 'ad.larkfield.example'
    NetBios     = 'LARKFIELD'
    ServerName  = 'DC01'
    ClientName  = 'PC01'

    Network     = @{
        Prefix     = '10.20.0.0/24'
        Length     = 24
        ServerIP   = '10.20.0.10'
        Gateway    = '10.20.0.1'
        Mask       = '255.255.255.0'
        Forwarders = @('1.1.1.1', '9.9.9.9')
        ScopeStart = '10.20.0.100'
        ScopeEnd   = '10.20.0.199'
    }

    # Department name = the shared folder it can change
    Departments = @{
        'Finance'          = 'Finance'
        'Human Resources'  = 'HR'
        'IT'               = 'IT'
        'Marketing'        = 'Marketing'
        'Operations'       = 'Operations'
        'Sales'            = 'Sales'
    }

    SharesPath  = 'C:\Shares'
    LogPath     = 'C:\LabLogs'
    PatchbayUrl = 'http://localhost:5080'
}
