# One-click installer for TODO List Board on Your Screen (MyGlassDashboard)
# Supports BOTH:
#   1. Double-clicking Install.bat after downloading/extracting from GitHub
#   2. One-line PowerShell install:
#      irm https://raw.githubusercontent.com/Borshan2004/TODO_list_Board_in_your_screen/main/Setup.ps1 | iex

function Install-MyGlassDashboard {
    $ErrorActionPreference = 'Stop'
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

    $RepoZipUrl = 'https://github.com/Borshan2004/TODO_list_Board_in_your_screen/archive/refs/heads/main.zip'
    $SkinName   = 'MyGlassDashboard'
    $MainIni    = 'MyGlassDashboard.ini'
    $TempRoot   = $null

    function Find-RainmeterExe {
        try {
            $procs = Get-Process -Name 'Rainmeter' -ErrorAction SilentlyContinue
            if ($procs -and $procs.Count -gt 0 -and $procs[0].Path -and (Test-Path $procs[0].Path)) {
                return $procs[0].Path
            }
        } catch {}

        $candidates = @(
            'C:\Program Files\Rainmeter\Rainmeter.exe',
            'C:\Program Files (x86)\Rainmeter\Rainmeter.exe',
            (Join-Path $env:LOCALAPPDATA 'Rainmeter\Rainmeter.exe')
        )
        foreach ($regPath in @(
            'HKLM:\SOFTWARE\Rainmeter',
            'HKLM:\SOFTWARE\WOW6432Node\Rainmeter',
            'HKCU:\SOFTWARE\Rainmeter'
        )) {
            try {
                if (Test-Path $regPath) {
                    $regDir = (Get-ItemProperty -Path $regPath -ErrorAction SilentlyContinue).'(default)'
                    if (-not [string]::IsNullOrWhiteSpace($regDir)) {
                        $candidates += (Join-Path $regDir 'Rainmeter.exe')
                    }
                }
            } catch {}
        }

        foreach ($p in $candidates) {
            if ($p -and (Test-Path $p)) { return $p }
        }
        return $null
    }

    function Send-RainmeterBang([string]$exe, [string]$argLine, [int]$timeoutMs = 2000) {
        try {
            $psi = New-Object System.Diagnostics.ProcessStartInfo
            $psi.FileName = $exe
            $psi.Arguments = $argLine
            $psi.UseShellExecute = $false
            $psi.CreateNoWindow = $true
            $p = [System.Diagnostics.Process]::Start($psi)
            if ($null -ne $p) {
                [void]$p.WaitForExit($timeoutMs)
                $p.Dispose()
            }
        } catch {}
    }

    function Get-SkinsRoot {
        $rmIni = Join-Path $env:APPDATA 'Rainmeter\Rainmeter.ini'
        if (Test-Path $rmIni) {
            try {
                $lines = [System.IO.File]::ReadAllLines($rmIni)
                $inRm = $false
                foreach ($raw in $lines) {
                    $t = $raw.Trim()
                    if ($t -match '^\[.*\]$') {
                        $inRm = $t.Equals('[Rainmeter]', [System.StringComparison]::OrdinalIgnoreCase)
                        continue
                    }
                    if ($inRm -and $t -match '^SkinPath\s*=\s*(.+)$') {
                        $sp = $Matches[1].Trim().TrimEnd('\')
                        if ($sp.Length -gt 0) {
                            return $sp
                        }
                    }
                }
            } catch {}
        }
        $docs = [Environment]::GetFolderPath('MyDocuments')
        return (Join-Path $docs 'Rainmeter\Skins')
    }

    Write-Host ''
    Write-Host '============================================================' -ForegroundColor Cyan
    Write-Host '  MyGlassDashboard - Desktop To-Do & Moodboard Installer' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor Cyan
    Write-Host ''

    try {
        # 1. Locate source files (local folder OR download ZIP from GitHub)
        $SourceDir = $null
        if (-not [string]::IsNullOrWhiteSpace($PSScriptRoot)) {
            $candidateIni = Join-Path $PSScriptRoot $MainIni
            if (Test-Path $candidateIni) {
                $SourceDir = $PSScriptRoot
                Write-Host "[1/6] Using local files: $SourceDir" -ForegroundColor Green
            }
        }

        if (-not $SourceDir) {
            Write-Host '[1/6] Downloading latest version from GitHub...' -ForegroundColor Yellow
            $TempRoot = Join-Path $env:TEMP ("MyGlassDashboard_Setup_" + [Guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Path $TempRoot -Force | Out-Null
            $ZipPath = Join-Path $TempRoot 'repo.zip'
            $ExtractDir = Join-Path $TempRoot 'extracted'

            Invoke-WebRequest -Uri $RepoZipUrl -OutFile $ZipPath -UseBasicParsing
            Expand-Archive -Path $ZipPath -DestinationPath $ExtractDir -Force

            $foundIni = Get-ChildItem -Path $ExtractDir -Filter $MainIni -Recurse -File | Select-Object -First 1
            if (-not $foundIni) {
                throw "Downloaded package did not contain $MainIni."
            }
            $SourceDir = $foundIni.DirectoryName
            Write-Host "      Downloaded and extracted successfully." -ForegroundColor Green
        }

        # 2. Check / Auto-install Rainmeter
        $rmExe = Find-RainmeterExe
        $freshRainmeterInstall = $false

        if (-not $rmExe) {
            Write-Host '[2/6] Rainmeter not found. Installing Rainmeter automatically...' -ForegroundColor Yellow
            $wingetCmd = Get-Command 'winget' -ErrorAction SilentlyContinue
            if ($wingetCmd) {
                try {
                    & winget install --id Rainmeter.Rainmeter --exact --accept-package-agreements --accept-source-agreements --silent | Out-Host
                    Start-Sleep -Seconds 2
                    $rmExe = Find-RainmeterExe
                } catch {}
            }

            if (-not $rmExe) {
                Write-Host '      Downloading Rainmeter installer from official GitHub releases...' -ForegroundColor Yellow
                try {
                    $headers = @{ 'User-Agent' = 'MyGlassDashboard-Installer' }
                    $release = Invoke-RestMethod -Uri 'https://api.github.com/repos/rainmeter/rainmeter/releases/latest' -Headers $headers -UseBasicParsing
                    $asset = $release.assets | Where-Object { $_.name -match '^Rainmeter-.*\.exe$' } | Select-Object -First 1
                    if ($asset) {
                        $rmInstaller = Join-Path $env:TEMP $asset.name
                        Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $rmInstaller -UseBasicParsing
                        Write-Host '      Running Rainmeter silent installer (accept the Windows prompt if shown)...' -ForegroundColor Yellow
                        try {
                            Start-Process -FilePath $rmInstaller -ArgumentList '/S' -Wait
                        } catch {
                            Start-Process -FilePath $rmInstaller -ArgumentList '/S' -Verb RunAs -Wait
                        }
                        Remove-Item -Path $rmInstaller -Force -ErrorAction SilentlyContinue
                        Start-Sleep -Seconds 2
                        $rmExe = Find-RainmeterExe
                    }
                } catch {}
            }

            if (-not $rmExe) {
                Write-Host ''
                Write-Host 'ERROR: Could not install Rainmeter automatically.' -ForegroundColor Red
                Write-Host 'Please install Rainmeter manually from: https://www.rainmeter.net/' -ForegroundColor Yellow
                Write-Host 'Then run this installer again.' -ForegroundColor Yellow
                return
            }

            $freshRainmeterInstall = $true
            Write-Host "      Rainmeter installed at: $rmExe" -ForegroundColor Green
        } else {
            Write-Host "[2/6] Rainmeter found: $rmExe" -ForegroundColor Green
        }

        # 3. Initialize Rainmeter if needed and detect real Skins path
        $rmIni = Join-Path $env:APPDATA 'Rainmeter\Rainmeter.ini'
        if (-not (Test-Path $rmIni)) {
            Write-Host '[3/6] Initializing Rainmeter configuration...' -ForegroundColor Yellow
            Start-Process -FilePath $rmExe -WorkingDirectory (Split-Path -Parent $rmExe)
            for ($i = 0; $i -lt 16; $i++) {
                if (Test-Path $rmIni) { break }
                Start-Sleep -Milliseconds 500
            }
        } else {
            Write-Host '[3/6] Detected Rainmeter configuration.' -ForegroundColor Green
        }

        $SkinsRoot = Get-SkinsRoot
        $DestSkinDir = Join-Path $SkinsRoot $SkinName
        Write-Host "      Target skin folder: $DestSkinDir" -ForegroundColor Gray

        # 4. Copy skin files safely (NEVER overwrite existing UserData.inc)
        $isFreshSkin = -not (Test-Path (Join-Path $DestSkinDir $MainIni))

        New-Item -ItemType Directory -Path (Join-Path $DestSkinDir '@Resources\Images') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $DestSkinDir '@Resources\EditorApp') -Force | Out-Null

        $normSrc  = [System.IO.Path]::GetFullPath($SourceDir).TrimEnd('\')
        $normDest = [System.IO.Path]::GetFullPath($DestSkinDir).TrimEnd('\')

        if (-not $normSrc.Equals($normDest, [System.StringComparison]::OrdinalIgnoreCase)) {
            Write-Host '[4/6] Copying skin files...' -ForegroundColor Yellow

            foreach ($fileName in @($MainIni, 'Uninstall.bat')) {
                $srcFile = Join-Path $SourceDir $fileName
                if (Test-Path $srcFile) {
                    Copy-Item -Path $srcFile -Destination (Join-Path $DestSkinDir $fileName) -Force
                }
            }

            foreach ($relFile in @('@Resources\Layout.lua', '@Resources\UserData.default.inc')) {
                $srcFile = Join-Path $SourceDir $relFile
                if (Test-Path $srcFile) {
                    Copy-Item -Path $srcFile -Destination (Join-Path $DestSkinDir $relFile) -Force
                }
            }

            $srcImages = Join-Path $SourceDir '@Resources\Images'
            if (Test-Path $srcImages) {
                Copy-Item -Path (Join-Path $srcImages '*') -Destination (Join-Path $DestSkinDir '@Resources\Images') -Recurse -Force
            }

            $srcEditor = Join-Path $SourceDir '@Resources\EditorApp'
            if (Test-Path $srcEditor) {
                Copy-Item -Path (Join-Path $srcEditor '*') -Destination (Join-Path $DestSkinDir '@Resources\EditorApp') -Recurse -Force
            }

            Write-Host '      Skin files copied (existing personal notes preserved).' -ForegroundColor Green
        } else {
            Write-Host '[4/6] Already running inside Rainmeter Skins folder (in-place setup).' -ForegroundColor Green
        }

        $destUserData    = Join-Path $DestSkinDir '@Resources\UserData.inc'
        $destDefaultData = Join-Path $DestSkinDir '@Resources\UserData.default.inc'
        if (-not (Test-Path $destUserData) -and (Test-Path $destDefaultData)) {
            Copy-Item -Path $destDefaultData -Destination $destUserData -Force
            Write-Host '      Created default starter notes in @Resources\UserData.inc.' -ForegroundColor Green
        }

        Get-ChildItem -Path $DestSkinDir -Recurse -File -ErrorAction SilentlyContinue |
            Unblock-File -ErrorAction SilentlyContinue

        # 5. Register Moodboard Editor App (Start Menu + Windows Installed Apps)
        Write-Host '[5/6] Installing Moodboard Editor app shortcut...' -ForegroundColor Yellow
        $installAppScript = Join-Path $DestSkinDir '@Resources\EditorApp\InstallApp.ps1'
        if (Test-Path $installAppScript) {
            & $installAppScript | ForEach-Object { Write-Host "      $_" -ForegroundColor Gray }
        }

        # 6. Start Rainmeter, apply default settings & activate skin
        Write-Host '[6/6] Starting Rainmeter and applying board settings...' -ForegroundColor Yellow
        $rmRunning = [bool](Get-Process -Name 'Rainmeter' -ErrorAction SilentlyContinue)
        if (-not $rmRunning) {
            Start-Process -FilePath $rmExe -WorkingDirectory (Split-Path -Parent $rmExe)
            Start-Sleep -Milliseconds 1500
        }

        Send-RainmeterBang $rmExe '!RefreshApp' 2500
        Start-Sleep -Milliseconds 1500

        if ($freshRainmeterInstall) {
            Send-RainmeterBang $rmExe '!DeactivateConfig "illustro\Welcome"' 1500
        }

        Send-RainmeterBang $rmExe "!ActivateConfig `"$SkinName`" `"$MainIni`"" 2000
        Start-Sleep -Milliseconds 800

        Send-RainmeterBang $rmExe "!Draggable 1 `"$SkinName`"" 1500
        Send-RainmeterBang $rmExe "!KeepOnScreen 1 `"$SkinName`"" 1500
        Send-RainmeterBang $rmExe "!ClickThrough 0 `"$SkinName`"" 1500
        Send-RainmeterBang $rmExe "!ZPos 0 `"$SkinName`"" 1500

        if ($isFreshSkin) {
            try {
                Add-Type -AssemblyName System.Windows.Forms
                $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
                $posX = [Math]::Max(20, [int](($wa.Width - 942) / 2))
                $posY = [Math]::Max(20, [int](($wa.Height - 640) / 2))
                Send-RainmeterBang $rmExe "!Move $posX $posY `"$SkinName`"" 1500
            } catch {}
        }

        Write-Host ''
        Write-Host '============================================================' -ForegroundColor Green
        Write-Host '  Setup Complete! Your To-Do Board is now on your desktop!' -ForegroundColor Green
        Write-Host '============================================================' -ForegroundColor Green
        Write-Host ''
        Write-Host 'Quick tips:' -ForegroundColor Cyan
        Write-Host '  * Check/uncheck tasks:  Single-click any task on your desktop'
        Write-Host '  * Edit all cards:       Open "Moodboard Editor" from Start Menu'
        Write-Host '                          OR double-click any card heading on screen'
        Write-Host '  * Move the board:       Click and drag anywhere on the cards'
        Write-Host '  * More options:         Right-click the board for menu'
        Write-Host '  * Your saved notes:     @Resources\UserData.inc (safe on updates!)'
        Write-Host ''
    } catch {
        Write-Host ''
        Write-Host "Setup failed: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host 'If you need help, visit: https://github.com/Borshan2004/TODO_list_Board_in_your_screen' -ForegroundColor Yellow
    } finally {
        if ($TempRoot -and (Test-Path $TempRoot)) {
            Remove-Item -Path $TempRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
}

Install-MyGlassDashboard
