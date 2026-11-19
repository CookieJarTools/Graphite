# Run once, elevated, when the person first signs in to the Windows Graphite installed
# (autounattend.xml's FirstLogonCommands). It makes Windows a good neighbour to Linux:
#   - the Return to Linux button: a scheduled task that runs return-to-linux.ps1 elevated
#     without asking, and shortcuts to it on everyone's desktop and in the Start menu;
#   - no hibernation, so no Fast Startup: Windows really shuts down, and leaves its NTFS
#     drives (the games drive Linux shares) free for Linux to write to;
#   - the hardware clock in UTC, as Linux keeps it, so neither moves the other's time;
#   - Linux first in the firmware's start-up order again (Setup put Windows first), so the
#     computer starts Linux unless asked, as it did before Windows.
$ErrorActionPreference = 'Continue'
$here = 'C:\Graphite'
Start-Transcript -Path "$here\first-logon.log" -Append | Out-Null

$action = New-ScheduledTaskAction -Execute 'powershell.exe' `
    -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$here\return-to-linux.ps1`""
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Highest
Register-ScheduledTask -TaskPath '\Graphite\' -TaskName 'Return to Linux' -Action $action -Principal $principal `
    -Settings (New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries) -Force | Out-Null

$shell = New-Object -ComObject WScript.Shell
foreach ($folder in @([Environment]::GetFolderPath('CommonDesktopDirectory'), [Environment]::GetFolderPath('CommonPrograms'))) {
    $link = $shell.CreateShortcut((Join-Path $folder 'Return to Linux.lnk'))
    $link.TargetPath = "$env:SystemRoot\System32\schtasks.exe"
    $link.Arguments = '/run /tn "\Graphite\Return to Linux"'
    $link.WindowStyle = 7
    $link.IconLocation = "$env:SystemRoot\System32\shell32.dll,27"
    $link.Description = 'Restart into Linux (Graphite)'
    $link.Save()
}

powercfg.exe /hibernate off
reg.exe add 'HKLM\SYSTEM\CurrentControlSet\Control\TimeZoneInformation' /v RealTimeIsUniversal /t REG_DWORD /d 1 /f | Out-Null

$entry = & "$here\return-to-linux.ps1" -FindOnly
if ($entry) { bcdedit /set '{fwbootmgr}' displayorder $entry /addfirst | Out-Null }
else { Write-Output 'Graphite''s start-up entry not found; the start-up order was left as Setup made it.' }

Stop-Transcript | Out-Null
