# Tickets that do the work

[Patchbay](https://github.com/Mahyadmi/patchbay) is my helpdesk app. Here it runs on DC01, so its secret token never crosses the network.

## Turn it on

1. On DC01, install the [.NET 10 SDK](https://dotnet.microsoft.com/download/dotnet/10.0) and put Patchbay in `C:\patchbay`.
2. Run `.\automation\Start-Patchbay.ps1 -Folder C:\patchbay` as administrator and leave it open.
3. Sign in as an admin and add an **IT agent** called Lab Robot, with the email `robot@larkfield.example`.

## Send a request

A member of staff raises a ticket. The details go in the description, one on each line.

**New starter**
```
First name: Sam
Last name: Lee
Department: Sales
Job title: Sales Executive
```

**Leaver**
```
Username: slee
```

Someone in IT checks it, then adds the tags `approved` and either `starter` or `leaver`.

## Run it

In a second PowerShell window, as administrator:

```powershell
.\automation\Invoke-TicketQueue.ps1 -WhatIf   # look first
.\automation\Invoke-TicketQueue.ps1
```

When you trust it, `.\automation\Register-Schedule.ps1` runs it every 5 minutes.

On the starter's first day, run `Reset-LabPassword` and give them the temporary password in person.

## What stops it going wrong

| Risk | What happens |
|---|---|
| Staff approve their own request | Only the IT team can add tags |
| Someone asks to disable an administrator | The tools only change accounts in the Staff folder |
| A department or name is wrong | The ticket goes back to IT with a private note |
| It stops halfway | The next run finishes the same account and never makes a second one |
| A password leaks through a ticket or log | None is ever written there |
