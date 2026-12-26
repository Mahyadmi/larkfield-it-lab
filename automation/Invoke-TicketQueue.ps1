<#
.SYNOPSIS
    Does the approved starter and leaver tickets in Patchbay.
.DESCRIPTION
    1. A member of staff raises a ticket with the details, one on each line (see docs/tickets.md).
    2. Someone in IT checks it and adds two tags: "approved", and "starter" or "leaver".
    3. This script makes the change in Active Directory and resolves the ticket.
    If anything is wrong, the ticket goes back to a person with a private note that says why.
.EXAMPLE
    .\automation\Invoke-TicketQueue.ps1 -WhatIf
    Shows what would happen without changing anything.
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [string]$Url,
    [string]$TokenFile = "$env:ProgramData\LarkfieldLab\patchbay-token.txt"
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
if (-not $Url) { $Url = (Import-PowerShellDataFile "$root/config/lab.psd1").PatchbayUrl }
# The token must not cross a network in plain text.
if ($Url -notmatch '^(https://|http://(localhost|127\.0\.0\.1)(:|/|$))') { throw 'Use https, or run Patchbay on this server.' }
Import-Module "$root/module/Larkfield" -Force
$token = (Get-Content $TokenFile -Raw).Trim()

function Send-Patchbay([string]$Method, [string]$Path, [string]$Text) {
    $call = @{ Method = $Method; Uri = "$Url/api/automation$Path"; Headers = @{ Authorization = "Bearer $token" }; UseBasicParsing = $true }
    if ($Text) {
        $call.ContentType = 'application/json; charset=utf-8'
        $call.Body = [Text.Encoding]::UTF8.GetBytes((@{ text = $Text } | ConvertTo-Json))
    }
    Invoke-RestMethod @call
}

function Read-Field([string]$Description) {
    $fields = @{}
    foreach ($line in $Description -split '\r?\n') {
        if ($line -match '^\s*([A-Za-z ]+?)\s*:\s*(.+?)\s*$') {
            $name = $Matches[1].ToLowerInvariant()
            if ($fields.ContainsKey($name)) { throw "The request gives '$name' twice." }
            $fields[$name] = $Matches[2]
        }
    }
    $fields
}

function Get-Field([hashtable]$Fields, [string]$Name) {
    if (-not $Fields[$Name]) { throw "The request is missing the line '$($Name.Substring(0,1).ToUpper() + $Name.Substring(1)): ...'." }
    $Fields[$Name]
}

function Complete-Request($Ticket) {
    $kinds = @($Ticket.tags | Where-Object { $_ -in 'starter', 'leaver' })
    if ($kinds.Count -ne 1) { throw 'Add exactly one of these tags: starter, leaver.' }
    $fields = Read-Field $Ticket.description
    if ($kinds[0] -eq 'starter') {
        $made = New-LabStarter -FirstName (Get-Field $fields 'first name') -LastName (Get-Field $fields 'last name') `
            -Department (Get-Field $fields 'department') -JobTitle (Get-Field $fields 'job title') -Reference "Patchbay $($Ticket.ref)"
        "The account for $($made.Name) is ready. Username: $($made.UserName). IT will give them a temporary password in person on their first day."
    }
    else {
        $left = Disable-LabLeaver -UserName (Get-Field $fields 'username') -Confirm:$false
        "The account $($left.UserName) is disabled and its access is removed. The account is kept, not deleted."
    }
}

$tickets = @(Send-Patchbay GET '/queue' | ForEach-Object { $_ })
Write-Verbose "$($tickets.Count) approved tickets"
foreach ($ticket in $tickets) {
    if (-not $PSCmdlet.ShouldProcess("$($ticket.ref) $($ticket.title)", "Do the approved request ($($ticket.tags -join ', '))")) { continue }
    try {
        Send-Patchbay POST "/tickets/$($ticket.id)/start" | Out-Null
        $answer = Complete-Request $ticket
    }
    catch {
        $reason = $_.Exception.Message
        Send-Patchbay POST "/tickets/$($ticket.id)/fail" "Automation stopped: $reason Fix the request, then add the approved tag again." | Out-Null
        [pscustomobject]@{ Ticket = $ticket.ref; Result = 'Handed back'; Detail = $reason }
        continue
    }
    # Outside the try: the change is made, so a network error here must not report it as failed.
    # The next run finds the same ticket and finishes it without making a second account.
    Send-Patchbay POST "/tickets/$($ticket.id)/finish" $answer | Out-Null
    [pscustomobject]@{ Ticket = $ticket.ref; Result = 'Done'; Detail = $answer }
}
