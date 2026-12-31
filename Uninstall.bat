@echo off
title Desktop To-Do Moodboard - Uninstaller
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command ^
  "$ErrorActionPreference = 'Continue';" ^
  "$SkinName = 'MyGlassDashboard';" ^
  "$rmExe = $null;" ^
  "$p = Get-Process -Name 'Rainmeter' -ErrorAction SilentlyContinue | Select-Object -First 1;" ^
  "if ($p -and $p.Path) { $rmExe = $p.Path };" ^
  "if (-not $rmExe) { foreach ($c in @('C:\Program Files\Rainmeter\Rainmeter.exe','C:\Program Files (x86)\Rainmeter\Rainmeter.exe',(Join-Path $env:LOCALAPPDATA 'Rainmeter\Rainmeter.exe'))) { if (Test-Path $c) { $rmExe = $c; break } } };" ^
  "if ($rmExe) { Write-Host 'Deactivating desktop board...'; Start-Process -FilePath $rmExe -ArgumentList ('!DeactivateConfig \"' + $SkinName + '\"') -WindowStyle Hidden -Wait };" ^
  "$skinDir = Split-Path -Parent '%~dp0.';" ^
  "$rmIni = Join-Path $env:APPDATA 'Rainmeter\Rainmeter.ini';" ^
  "$skinsRoot = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Rainmeter\Skins';" ^
  "if (Test-Path $rmIni) { foreach ($l in [IO.File]::ReadAllLines($rmIni)) { if ($l.Trim() -match '^SkinPath\s*=\s*(.+)$') { $skinsRoot = $Matches[1].Trim().TrimEnd('\'); break } } };" ^
  "$installedDir = Join-Path $skinsRoot $SkinName;" ^
  "$uninstallApp = Join-Path $installedDir '@Resources\EditorApp\UninstallApp.ps1';" ^
  "if (-not (Test-Path $uninstallApp)) { $uninstallApp = Join-Path '%~dp0' '@Resources\EditorApp\UninstallApp.ps1' };" ^
  "if (Test-Path $uninstallApp) { & $uninstallApp };" ^
  "if (Test-Path $installedDir) {" ^
  "  Write-Host '';" ^
  "  Write-Host ('Skin folder: ' + $installedDir) -ForegroundColor Yellow;" ^
  "  Write-Host 'WARNING: Deleting this folder will also delete your saved notes (@Resources\UserData.inc)!' -ForegroundColor Yellow;" ^
  "  $ans = Read-Host 'Do you also want to delete the skin folder? (y/N)';" ^
  "  if ($ans -match '^[Yy]') { Remove-Item -Path $installedDir -Recurse -Force; Write-Host 'Skin folder deleted.' -ForegroundColor Green }" ^
  "  else { Write-Host 'Kept skin folder and your saved notes safely.' -ForegroundColor Cyan }" ^
  "};" ^
  "Write-Host ''; Write-Host 'Done! (Rainmeter itself was left installed.)' -ForegroundColor Green;"
echo.
pause
