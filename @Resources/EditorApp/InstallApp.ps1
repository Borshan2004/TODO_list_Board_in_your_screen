# Installs Moodboard Editor into the current user's Start Menu and Windows Installed Apps.
# Runs entirely locally using signed Windows PowerShell (no unsigned .exe required).

$ErrorActionPreference = 'Stop'

$AppDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$SkinDir = Split-Path -Parent (Split-Path -Parent $AppDir)
$LaunchPs1 = Join-Path $AppDir 'LaunchEditor.ps1'
$UninstallPs1 = Join-Path $AppDir 'UninstallApp.ps1'
$IconPath = Join-Path $AppDir 'app.ico'
$PsExe = "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe"
$LaunchArgs = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$LaunchPs1`""

$StartMenuDir = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
$StartMenuLnk = Join-Path $StartMenuDir 'Moodboard Editor.lnk'
$SkinLnk = Join-Path $SkinDir 'Moodboard Editor.lnk'

$ws = New-Object -ComObject WScript.Shell
foreach ($lnkPath in @($StartMenuLnk, $SkinLnk)) {
    $sc = $ws.CreateShortcut($lnkPath)
    $sc.TargetPath = $PsExe
    $sc.Arguments = $LaunchArgs
    $sc.WorkingDirectory = $SkinDir
    $sc.WindowStyle = 7
    $sc.IconLocation = "$IconPath,0"
    $sc.Description = 'Edit your MyGlassDashboard desktop moodboard'
    $sc.Save()
}

# Register per-user Installed Apps entry (Settings -> Apps -> Installed Apps)
$RegPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\MoodboardEditor'
New-Item -Path $RegPath -Force | Out-Null
New-ItemProperty -Path $RegPath -Name 'DisplayName' -Value 'Moodboard Editor' -PropertyType String -Force | Out-Null
New-ItemProperty -Path $RegPath -Name 'DisplayIcon' -Value "$IconPath,0" -PropertyType String -Force | Out-Null
New-ItemProperty -Path $RegPath -Name 'DisplayVersion' -Value '1.0.0' -PropertyType String -Force | Out-Null
New-ItemProperty -Path $RegPath -Name 'Publisher' -Value 'Borshan2004 (Open Source)' -PropertyType String -Force | Out-Null
New-ItemProperty -Path $RegPath -Name 'URLInfoAbout' -Value 'https://github.com/Borshan2004/TODO_list_Board_in_your_screen' -PropertyType String -Force | Out-Null
New-ItemProperty -Path $RegPath -Name 'InstallLocation' -Value $SkinDir -PropertyType String -Force | Out-Null
New-ItemProperty -Path $RegPath -Name 'UninstallString' -Value "`"$PsExe`" -NoProfile -ExecutionPolicy Bypass -File `"$UninstallPs1`"" -PropertyType String -Force | Out-Null
New-ItemProperty -Path $RegPath -Name 'NoModify' -Value 1 -PropertyType DWord -Force | Out-Null
New-ItemProperty -Path $RegPath -Name 'NoRepair' -Value 1 -PropertyType DWord -Force | Out-Null

Write-Output "Installed Start Menu shortcut: $StartMenuLnk"
Write-Output "Updated skin folder shortcut:  $SkinLnk"
Write-Output "Registered Installed Apps key: $RegPath"
