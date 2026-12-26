# Checklist

Work down the list and stop at the first thing that doesn't match. The full steps are in [setup.md](setup.md).

## The night before
- [ ] `winver` says Pro (use Hyper-V) or Home (use VirtualBox)
- [ ] Task Manager > Performance > CPU says Virtualisation: Enabled
- [ ] Both ISO files have downloaded

## Part 1: the server
- [ ] DC01 starts and shows the Windows Server desktop
- [ ] `1-Set-ServerBasics.ps1` ran, and after the restart `ipconfig` shows 10.20.0.10
- [ ] A website opens on the server, and Windows is activated
- [ ] Checkpoint: `Before domain`
- [ ] `2-Install-Domain.ps1` ran, and the sign-in screen now says LARKFIELD\Administrator
- [ ] `3-Build-Company.ps1` ran, and every line of the table says OK
- [ ] **Screenshot:** *Active Directory Users and Computers*, showing the departments and some people
- [ ] Checkpoint: `Company built`

## Part 2: the staff PC
- [ ] On PC01, `ipconfig /all` shows an address from 10.20.0.100 and the DNS server 10.20.0.10
- [ ] `4-Join-Client.ps1` ran
- [ ] Tara Singh (`tsingh`) can sign in and choose a new password
- [ ] `\\DC01\Sales` opens and `\\DC01\Finance` is refused. **Screenshot both.**
- [ ] Control Panel is blocked for her
- [ ] Checkpoint of both machines: `Working lab`

## Part 3: everyday jobs
- [ ] `New-LabStarter` makes an account, and you can find it in the directory
- [ ] Type a wrong password for `dhughes` 5 times on PC01. `Get-LabFailedSignIn` shows it, and `Unlock-LabAccount dhughes` fixes it
- [ ] `Disable-LabLeaver` disables the starter you made and moves them to Leavers

## Part 4: tickets
- [ ] Patchbay runs on DC01 and has the Lab Robot account
- [ ] An approved starter ticket creates the account and resolves itself. **Screenshot the ticket and the account.**
- [ ] A ticket with a department that doesn't exist goes back to IT with the reason

## Part 5: faults and backup
- [ ] Three faults found, fixed and written up from [the template](faults/template.md)
- [ ] `Backup-Lab.ps1` finishes, and `Test-AccountRestore.ps1` says Restored: True

## If something goes wrong

| Problem | Try this |
|---|---|
| "Running scripts is disabled" | `Set-ExecutionPolicy Bypass -Scope Process` |
| "Must be run as administrator" | Close PowerShell, right-click it and choose *Run as administrator* |
| The virtual machine doesn't start from the ISO | Restart it and press a key as soon as "Press any key" appears |
| PC01 can't find the domain | Is DC01 on? Then run `ipconfig /renew` on PC01 |
| "The sign-in method isn't allowed" on PC01 | In Hyper-V, untick *View > Enhanced session* |
| `3-Build-Company.ps1` stops halfway | Fix the cause and run it again. It only adds what's missing |
| Anything else | Copy the red text. If you can't fix it, go back to the last checkpoint |
