# Return to Linux: Windows restarts once into Graphite (Linux), and the computer goes back to
# starting Windows only when asked. Run elevated by the "\Graphite\Return to Linux" scheduled
# task (first-logon.ps1 makes it, with the desktop and Start menu shortcuts that run it), so the
# button asks nothing. Graphite's start-up entry is found among the firmware's (bcdedit's list
# of them): the one starting systemd-boot, or the one named in linux-entry.txt, written by
# graphite-admin windows-usb from the computer's own list.
param([switch]$FindOnly)
$ErrorActionPreference = 'Stop'

function Find-LinuxEntry {
    $named = ''
    $note = Join-Path $PSScriptRoot 'linux-entry.txt'
    if (Test-Path $note) { $named = (Get-Content $note -Raw).Trim() }
    $blocks = ((bcdedit /enum firmware) -join "`n") -split "`n\s*`n"
    foreach ($block in $blocks) {
        $id = [regex]::Match($block, '(?m)^identifier\s+(\{[^}]+\})').Groups[1].Value
        $path = [regex]::Match($block, '(?m)^path\s+(.+)$').Groups[1].Value.Trim()
        $name = [regex]::Match($block, '(?m)^description\s+(.+)$').Groups[1].Value.Trim()
        if (-not $id) { continue }
        if ($path -match '\\EFI\\systemd\\' -or ($named -and $name -eq $named) -or $name -like 'Graphite*') {
            return $id
        }
    }
    return $null
}

$entry = Find-LinuxEntry
if ($FindOnly) { return $entry }
if (-not $entry) {
    Add-Type -AssemblyName System.Windows.Forms
    [System.Windows.Forms.MessageBox]::Show(
        "Windows couldn't find Graphite's start-up entry. Restart, press F12 as the computer starts, and choose the Linux drive.",
        'Return to Linux', 'OK', 'Warning') | Out-Null
    exit 1
}
# Linux first for every start, and this one start straight into it.
bcdedit /set '{fwbootmgr}' displayorder $entry /addfirst | Out-Null
bcdedit /set '{fwbootmgr}' bootsequence $entry | Out-Null
shutdown.exe /r /t 0
