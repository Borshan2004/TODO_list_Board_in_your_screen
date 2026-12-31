# Uninstalls Moodboard Editor from Start Menu and Windows Installed Apps.
# Your Rainmeter skin and saved notes in MyGlassDashboard.ini are NOT deleted.

$ErrorActionPreference = 'Stop'

$StartMenuLnk = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Moodboard Editor.lnk'
$RegPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\MoodboardEditor'

if (Test-Path $StartMenuLnk) {
    Remove-Item $StartMenuLnk -Force
    Write-Output "Removed Start Menu shortcut: $StartMenuLnk"
}
if (Test-Path $RegPath) {
    Remove-Item $RegPath -Recurse -Force
    Write-Output "Removed Installed Apps entry: $RegPath"
}

Write-Output "Moodboard Editor uninstalled. Your Rainmeter skin and notes were kept safe."
