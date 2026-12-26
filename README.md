# Larkfield IT lab

A small company's Windows network, built with scripts: Active Directory, DNS, DHCP, shared folders, Group Policy and 50 invented staff. Approved tickets in [my helpdesk app](https://github.com/Mahyadmi/patchbay) create and disable the accounts automatically.

> **Status:** the scripts are written. After each push, GitHub checks every command on Windows Server 2025 and runs the DNS, DHCP and shared folder parts for real. The account tools are tested against a stand-in for Active Directory. Building the whole domain on my own server is the next step, and this note will change when that's done.

```mermaid
flowchart LR
    A[Staff raise a ticket] --> B[IT checks and approves it]
    B --> C[Script reads the queue]
    C --> D[Account is made or disabled in Active Directory]
    D --> E[Ticket is resolved]
    C -- something is wrong --> F[Ticket goes back to IT with the reason]
```

## What's in it

| Folder | What it does |
|---|---|
| `setup/` | Builds the network, the domain and the company in five steps |
| `module/Larkfield/` | Commands for starters, leavers, passwords, lockouts, failed sign-ins and a health check |
| `automation/` | Does approved Patchbay tickets |
| `faults/` | Breaks one of 8 things at random, for troubleshooting practice |
| `backup/` | Backs up the server, and proves a deleted account can be restored |
| `tests/` | Runs on Windows PowerShell 5.1, PowerShell 7 and Windows Server 2025 after each push |

## Start here

1. [Set up the lab](docs/setup.md), with a [checklist](docs/checklist.md) to tick off
2. [Connect the helpdesk](docs/tickets.md)
3. [Practise faults](docs/faults/README.md)

## Everyday commands

```powershell
Import-Module .\module\Larkfield
New-LabStarter -FirstName Sam -LastName Lee -Department Sales -JobTitle 'Sales Executive'
Reset-LabPassword slee
Unlock-LabAccount slee
Disable-LabLeaver slee
Get-LabFailedSignIn -Hours 24 | Group-Object UserName | Sort-Object Count -Descending
Test-LabHealth
```

Commands that change something accept `-WhatIf`, which shows what would happen without doing it.

## Decisions worth knowing about

- **Access goes through two groups.** People join a role group such as `GG-Sales`. That group belongs to `DL-Sales-Modify`, which has the folder permission. Changing someone's job means changing one group.
- **Leavers are disabled, not deleted.** Their old groups are logged, so a mistake can be put right.
- **Passwords don't expire on a timer.** They need 12 characters, and accounts lock for 15 minutes after 5 wrong tries.
- **New accounts are switched on last**, so a half-finished one can't be used.

## Known limits

- One server does everything. A real company would have at least two domain controllers and would keep files elsewhere.
- The scheduled task runs as SYSTEM. A managed service account with fewer rights would be better.
- Larkfield and everyone in it are made up.
