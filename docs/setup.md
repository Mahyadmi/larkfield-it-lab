# Set up the lab

You need a Windows 11 PC with 16 GB of memory or more and about 150 GB free. Everything runs in virtual machines on a private network, so it can't affect your home network.

When you download this project from GitHub with *Code > Download ZIP*, the unzipped folder is called `larkfield-it-lab-main`. Rename it to `larkfield-it-lab` and put it directly in `C:\`, so that `C:\larkfield-it-lab\setup` exists.

| Machine | Job | Address |
|---|---|---|
| DC01 | Windows Server: directory, DNS, DHCP, shared folders | 10.20.0.10 |
| PC01 | Windows 11: a staff computer | Given out by DC01 |

## 1. Get the discs

- [Windows Server 2025 evaluation](https://www.microsoft.com/evalcenter/download-windows-server-2025), English ISO, free for 180 days
- Windows 11 **Enterprise** evaluation ISO, from the same Microsoft site. Home can't join a domain.

## 2. Make the virtual machines

**Windows 11 Pro (Hyper-V).** Turn on Hyper-V in *Turn Windows features on or off* and restart. Download this project, unzip it to `C:\larkfield-it-lab`, then in PowerShell as administrator:

```powershell
Set-ExecutionPolicy Bypass -Scope Process
cd C:\larkfield-it-lab
.\setup\0-New-HyperVLab.ps1 -ServerIso C:\ISO\server.iso -ClientIso C:\ISO\win11.iso
```

**Windows 11 Home (VirtualBox).** Install VirtualBox, then run this once in PowerShell:

```powershell
& "$env:ProgramFiles\Oracle\VirtualBox\VBoxManage.exe" natnetwork add --netname LarkfieldLab --network "10.20.0.0/24" --enable --dhcp on
```

Create DC01 and PC01 with 4 GB of memory, 2 processors and a 60 GB disk each. Tick *Skip Unattended Installation*. Under *Network*, choose *NAT Network*, then *LarkfieldLab*.

## 3. Install Windows Server on DC01

1. Choose **Standard Evaluation (Desktop Experience)** and a custom install.
2. Set an Administrator password.
3. Put this project in `C:\larkfield-it-lab` on the server.

   **Hyper-V:** the server has no internet yet, so copy the project in from your PC. In PowerShell as administrator on the PC:

   ```powershell
   $server = New-PSSession -VMName DC01 -Credential Administrator
   Copy-Item C:\larkfield-it-lab C:\ -Recurse -ToSession $server
   ```

   **VirtualBox:** the server is already online. Open this page in Edge on the server, choose *Code > Download ZIP*, and unzip it.
4. On the server, open PowerShell as administrator and run these one at a time:

```powershell
Set-ExecutionPolicy RemoteSigned
Get-ChildItem C:\larkfield-it-lab -Recurse | Unblock-File
cd C:\larkfield-it-lab
.\setup\1-Set-ServerBasics.ps1      # restarts
.\setup\2-Install-Domain.ps1        # restarts
.\setup\3-Build-Company.ps1
```

After the first restart, run Windows Update and check that Windows is activated. An evaluation server that isn't activated within 10 days starts shutting itself down.

**VirtualBox only:** before the third script, turn off VirtualBox's own DHCP on your PC, because DC01 takes over that job:

```powershell
& "$env:ProgramFiles\Oracle\VirtualBox\VBoxManage.exe" natnetwork modify --netname LarkfieldLab --dhcp off
```

Take a checkpoint (Hyper-V) or snapshot (VirtualBox) after each step, with the machine turned off.

**Check it:** the last script ends with a table. Every line should say OK.

## 4. Join PC01

1. Start PC01 after DC01 is running. During setup choose *Domain join instead* and make a local account called `labadmin` with a password.
2. Copy the project in the same way as before (in Hyper-V, use `-VMName PC01 -Credential labadmin`). Then run `Set-ExecutionPolicy Bypass -Scope Process` and `.\setup\4-Join-Client.ps1` as administrator.
3. On DC01, run `Import-Module .\module\Larkfield; Reset-LabPassword tsingh`.
4. Sign in to PC01 as `LARKFIELD\tsingh` with the temporary password, and choose a new one. In Hyper-V, first untick *View > Enhanced session*, because ordinary staff aren't allowed to sign in that way.

**Check it:** `\\DC01\Sales` opens, and `\\DC01\Finance` doesn't.

## 5. Connect Patchbay

See [tickets.md](tickets.md).

## 6. Test the backup

Add a second virtual disk of 80 GB to DC01 and give it the letter E in *Disk Management*. Then:

```powershell
.\backup\Backup-Lab.ps1 -Target E:
.\backup\Test-AccountRestore.ps1
```
