param(
    [string]$Tab = 'todo',
    [string]$SelfTest = '',
    [string]$UiTest = ''
)

$ErrorActionPreference = 'Stop'

# Pure signed .NET assemblies ONLY - zero csc.exe compilation, instant startup!
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, Microsoft.VisualBasic

$script:AppDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$script:SkinDir = Split-Path -Parent (Split-Path -Parent $script:AppDir)
$script:DefaultDataPath = Join-Path $script:SkinDir '@Resources\UserData.default.inc'
$script:IniPath = Join-Path $script:SkinDir '@Resources\UserData.inc'
$script:IconPath = Join-Path $script:AppDir 'app.ico'
$script:SkipRainmeterRefresh = $false

$script:MaxClassLines = 8
$script:MaxTodos = 8
$script:MaxProjects = 8
$script:MaxQuoteLines = 4
$script:MaxWipLines = 6

$script:EmDash = [string][char]0x2014
$script:BulletChar = [string][char]0x2022
$script:StarChar = [string][char]0x2605
$script:UpChar = [string][char]0x2191
$script:DownChar = [string][char]0x2193
$script:DelChar = [string][char]0x2715

# =========================================================
# INI STORAGE (UTF-16 LE BOM + CRLF preserved safely)
# =========================================================

function Read-IniVariables([string]$path) {
    $vars = @{}
    if (-not (Test-Path $path)) { return $vars }
    $lines = [System.IO.File]::ReadAllLines($path)
    $inVars = $false
    foreach ($raw in $lines) {
        $trimmed = $raw.Trim()
        if ($trimmed.StartsWith('[') -and $trimmed.EndsWith(']')) {
            $inVars = $trimmed.Equals('[Variables]', [System.StringComparison]::OrdinalIgnoreCase)
            continue
        }
        if (-not $inVars -or $trimmed.Length -eq 0 -or $trimmed.StartsWith(';')) { continue }
        $eq = $raw.IndexOf('=')
        if ($eq -le 0) { continue }
        $k = $raw.Substring(0, $eq).Trim().ToLowerInvariant()
        $v = $raw.Substring($eq + 1)
        if ($k.Length -gt 0) { $vars[$k] = $v }
    }
    return $vars
}

function Get-Var([hashtable]$vars, [string]$key) {
    $lk = $key.ToLowerInvariant()
    if ($vars.ContainsKey($lk)) { return [string]$vars[$lk] }
    return ''
}

function Load-MoodboardData([string]$path) {
    $v = Read-IniVariables $path
    $d = [ordered]@{
        ClassHeading   = Get-Var $v 'ClassHeadingText'
        ClassTag       = Get-Var $v 'ClassTagText'
        ClassLines     = New-Object System.Collections.Generic.List[string]
        TodoHeading    = Get-Var $v 'TodoHeadingText'
        TodoSub        = Get-Var $v 'TodoSubText'
        Todos          = New-Object System.Collections.ArrayList
        ProjectHeading = Get-Var $v 'ProjectHeadingText'
        ProjectSub     = Get-Var $v 'ProjectSubText'
        Projects       = New-Object System.Collections.Generic.List[string]
        QuoteLines     = New-Object System.Collections.Generic.List[string]
        WipHeading     = Get-Var $v 'WipHeadingText'
        WipSub         = Get-Var $v 'WipSubText'
        WipLines       = New-Object System.Collections.Generic.List[string]
        PhotoTitle1    = Get-Var $v 'PhotoTitle1'
        PhotoTitle2    = Get-Var $v 'PhotoTitle2'
        PhotoCaption   = Get-Var $v 'PhotoCaption'
    }

    for ($i = 1; $i -le $script:MaxClassLines; $i++) {
        $s = (Get-Var $v "ClassLine$i").Trim()
        if ($s.Length -gt 0) { [void]$d.ClassLines.Add($s) }
    }
    for ($i = 1; $i -le $script:MaxTodos; $i++) {
        $s = (Get-Var $v "Todo$i").Trim()
        $done = ((Get-Var $v "Todo${i}Done").Trim() -eq '1')
        if ($s.Length -gt 0) { [void]$d.Todos.Add([ordered]@{ Text = $s; Done = $done }) }
    }
    for ($i = 1; $i -le $script:MaxProjects; $i++) {
        $s = (Get-Var $v "Project$i").Trim()
        if ($s.Length -gt 0) { [void]$d.Projects.Add($s) }
    }
    for ($i = 1; $i -le $script:MaxQuoteLines; $i++) {
        $s = (Get-Var $v "QuoteLine$i").Trim()
        if ($s.Length -gt 0) { [void]$d.QuoteLines.Add($s) }
    }
    for ($i = 1; $i -le $script:MaxWipLines; $i++) {
        $s = (Get-Var $v "WipLine$i").Trim()
        if ($s.Length -gt 0) { [void]$d.WipLines.Add($s) }
    }
    return $d
}

function Clean-Line([string]$s) {
    if ($null -eq $s) { return '' }
    return ($s -replace "`r`n", ' ' -replace "`n", ' ' -replace "`r", ' ').Trim()
}

function Save-MoodboardData([string]$path, $d) {
    if (-not (Test-Path $path)) {
        throw "Could not find moodboard data file at: $path"
    }

    $updates = New-Object 'System.Collections.Generic.Dictionary[string,string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $updates['ClassHeadingText'] = Clean-Line $d.ClassHeading
    $updates['ClassTagText'] = Clean-Line $d.ClassTag
    for ($i = 1; $i -le $script:MaxClassLines; $i++) {
        $updates["ClassLine$i"] = if ($i -le $d.ClassLines.Count) { Clean-Line $d.ClassLines[$i - 1] } else { '' }
    }
    $updates['TodoHeadingText'] = Clean-Line $d.TodoHeading
    $updates['TodoSubText'] = Clean-Line $d.TodoSub
    for ($i = 1; $i -le $script:MaxTodos; $i++) {
        if ($i -le $d.Todos.Count) {
            $updates["Todo$i"] = Clean-Line $d.Todos[$i - 1].Text
            $updates["Todo${i}Done"] = if ($d.Todos[$i - 1].Done) { '1' } else { '0' }
        } else {
            $updates["Todo$i"] = ''
            $updates["Todo${i}Done"] = '0'
        }
    }
    $updates['ProjectHeadingText'] = Clean-Line $d.ProjectHeading
    $updates['ProjectSubText'] = Clean-Line $d.ProjectSub
    for ($i = 1; $i -le $script:MaxProjects; $i++) {
        $updates["Project$i"] = if ($i -le $d.Projects.Count) { Clean-Line $d.Projects[$i - 1] } else { '' }
    }
    for ($i = 1; $i -le $script:MaxQuoteLines; $i++) {
        $updates["QuoteLine$i"] = if ($i -le $d.QuoteLines.Count) { Clean-Line $d.QuoteLines[$i - 1] } else { '' }
    }
    $updates['WipHeadingText'] = Clean-Line $d.WipHeading
    $updates['WipSubText'] = Clean-Line $d.WipSub
    for ($i = 1; $i -le $script:MaxWipLines; $i++) {
        $updates["WipLine$i"] = if ($i -le $d.WipLines.Count) { Clean-Line $d.WipLines[$i - 1] } else { '' }
    }
    $updates['PhotoTitle1'] = Clean-Line $d.PhotoTitle1
    $updates['PhotoTitle2'] = Clean-Line $d.PhotoTitle2
    $updates['PhotoCaption'] = Clean-Line $d.PhotoCaption

    $applied = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $lines = [System.IO.File]::ReadAllLines($path)
    $out = New-Object System.Collections.Generic.List[string]
    $inVars = $false

    foreach ($raw in $lines) {
        $trimmed = $raw.Trim()
        if ($trimmed.StartsWith('[') -and $trimmed.EndsWith(']')) {
            if ($inVars) {
                foreach ($kv in $updates.GetEnumerator()) {
                    if (-not $applied.Contains($kv.Key)) {
                        [void]$out.Add("$($kv.Key)=$($kv.Value)")
                        [void]$applied.Add($kv.Key)
                    }
                }
            }
            $inVars = $trimmed.Equals('[Variables]', [System.StringComparison]::OrdinalIgnoreCase)
            [void]$out.Add($raw)
            continue
        }
        if ($inVars -and $trimmed.Length -gt 0 -and -not $trimmed.StartsWith(';')) {
            $eq = $raw.IndexOf('=')
            if ($eq -gt 0) {
                $key = $raw.Substring(0, $eq).Trim()
                if ($updates.ContainsKey($key)) {
                    [void]$out.Add("$key=$($updates[$key])")
                    [void]$applied.Add($key)
                    continue
                }
            }
        }
        [void]$out.Add($raw)
    }

    if ($inVars) {
        foreach ($kv in $updates.GetEnumerator()) {
            if (-not $applied.Contains($kv.Key)) {
                [void]$out.Add("$($kv.Key)=$($kv.Value)")
            }
        }
    }

    $content = [string]::Join("`r`n", $out)
    $tmp = "$path.tmp"
    $utf16LeBom = New-Object System.Text.UnicodeEncoding($false, $true)
    [System.IO.File]::WriteAllText($tmp, $content, $utf16LeBom)
    Copy-Item -Path $tmp -Destination $path -Force
    Remove-Item -Path $tmp -Force -ErrorAction SilentlyContinue
}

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

function Start-RainmeterIfNeeded {
    if ($script:SkipRainmeterRefresh) { return $false }
    $running = Get-Process -Name 'Rainmeter' -ErrorAction SilentlyContinue
    if ($running) { return $false }

    $exe = Find-RainmeterExe
    if ([string]::IsNullOrEmpty($exe)) { return $false }
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $exe
        $psi.WorkingDirectory = (Split-Path -Parent $exe)
        $psi.UseShellExecute = $true
        [void][System.Diagnostics.Process]::Start($psi)
        return $true
    } catch {
        return $false
    }
}

function Invoke-RainmeterBang([string]$exe, [string]$argLine, [int]$timeoutMs = 1500) {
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
}

function Invoke-RainmeterRefresh {
    if ($script:SkipRainmeterRefresh) { return $true }
    $exe = Find-RainmeterExe
    if ([string]::IsNullOrEmpty($exe)) { return $false }
    try {
        $justStarted = Start-RainmeterIfNeeded
        if ($justStarted) {
            Start-Sleep -Milliseconds 1200
            Invoke-RainmeterBang $exe '!ActivateConfig "MyGlassDashboard" "MyGlassDashboard.ini"' 1500
            return $true
        }
        # Deactivate + Activate reloads cleanly at full dynamic size in Rainmeter 5.0
        Invoke-RainmeterBang $exe '!DeactivateConfig "MyGlassDashboard"' 1500
        Start-Sleep -Milliseconds 120
        Invoke-RainmeterBang $exe '!ActivateConfig "MyGlassDashboard" "MyGlassDashboard.ini"' 1500
        return $true
    } catch {
        return $false
    }
}

# =========================================================
# SELF-TEST MODE (automated INI round-trip verification)
# =========================================================

if ($SelfTest.Length -gt 0) {
    try {
        $d = Load-MoodboardData $SelfTest
        $origTodos = $d.Todos.Count
        $origClass = $d.ClassLines.Count
        if ($origTodos -eq 0 -or $origClass -eq 0) { throw 'Expected populated sections.' }

        [void]$d.Todos.Add([ordered]@{ Text = 'SelfTest Task'; Done = $true })
        if ($d.Todos.Count -ge 2) {
            $tmp = $d.Todos[0]; $d.Todos[0] = $d.Todos[1]; $d.Todos[1] = $tmp
        }
        [void]$d.ClassLines.Add('SelfTest Class Line')
        if ($d.Projects.Count -gt 0) { $d.Projects.RemoveAt(0) }
        $d.PhotoCaption = 'Carpe Test'

        Save-MoodboardData $SelfTest $d

        $bytes = [System.IO.File]::ReadAllBytes($SelfTest)
        if ($bytes.Length -lt 2 -or $bytes[0] -ne 0xFF -or $bytes[1] -ne 0xFE) { throw 'Missing UTF-16 LE BOM.' }
        $raw = [System.IO.File]::ReadAllText($SelfTest, [System.Text.Encoding]::Unicode)
        if (-not $raw.Contains("`r`n") -or [regex]::IsMatch($raw, "(?<!`r)`n")) { throw 'CRLF check failed.' }
        if (-not $raw.Contains('[Variables]') -or -not $raw.Contains('ClassHeadingText=') -or -not $raw.Contains('Todo1=')) { throw 'UserData keys missing.' }

        $r = Load-MoodboardData $SelfTest
        if ($r.Todos.Count -ne ($origTodos + 1)) { throw 'Todo add failed.' }
        if ($r.Todos[$r.Todos.Count - 1].Text -ne 'SelfTest Task' -or -not $r.Todos[$r.Todos.Count - 1].Done) { throw 'Todo text/done failed.' }
        if ($r.ClassLines[$r.ClassLines.Count - 1] -ne 'SelfTest Class Line') { throw 'ClassLine add failed.' }
        if ($r.PhotoCaption -ne 'Carpe Test') { throw 'PhotoCaption update failed.' }

        Write-Output 'SELFTEST PASS'
        exit 0
    } catch {
        Write-Output "SELFTEST FAIL: $($_.Exception.Message)"
        exit 1
    }
}

# =========================================================
# SINGLE-INSTANCE CHECK (skipped in -UiTest mode)
# =========================================================

$script:mutex = $null
if ($UiTest.Length -eq 0) {
    $createdNew = $false
    $script:mutex = New-Object System.Threading.Mutex($true, 'Local\MyGlassDashboard_MoodboardEditor_Single', [ref]$createdNew)
    if (-not $createdNew) {
        try { [Microsoft.VisualBasic.Interaction]::AppActivate('Moodboard Editor') } catch {}
        exit 0
    }
} else {
    $script:IniPath = $UiTest
    $script:SkipRainmeterRefresh = $true
}

try {
    if ($UiTest.Length -eq 0 -and -not (Test-Path $script:IniPath) -and (Test-Path $script:DefaultDataPath)) {
        Copy-Item -Path $script:DefaultDataPath -Destination $script:IniPath -Force
    }
    if (-not (Test-Path $script:IniPath)) {
        if ($UiTest.Length -gt 0) { throw "Missing test INI: $($script:IniPath)" }
        [System.Windows.MessageBox]::Show("Could not find UserData.inc at:`n`n$($script:IniPath)", 'Moodboard Editor', 'OK', 'Error') | Out-Null
        exit 1
    }

    # Boot Rainmeter in parallel with WPF loading so there is zero extra startup delay!
    $script:rainmeterJustStarted = $false
    if ($UiTest.Length -eq 0) {
        $script:rainmeterJustStarted = Start-RainmeterIfNeeded
    }

    # =========================================================
    # THEME & XAML SHELL (loads in ~250ms, zero compilation!)
    # =========================================================

    $xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Moodboard Editor"
        Width="870" Height="650"
        MinWidth="720" MinHeight="500"
        WindowStartupLocation="CenterScreen"
        Background="#F3EDE3"
        FontFamily="Segoe UI">
    <Window.Resources>
        <Style x:Key="PrimaryBtn" TargetType="Button">
            <Setter Property="Background" Value="#443A32"/>
            <Setter Property="Foreground" Value="White"/>
            <Setter Property="BorderBrush" Value="#443A32"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="FontSize" Value="12.5"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="Padding" Value="18,9"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="7" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#5A4D43"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter Property="Opacity" Value="0.42"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="SecondaryBtn" TargetType="Button">
            <Setter Property="Background" Value="#E7DDD0"/>
            <Setter Property="Foreground" Value="#3F352E"/>
            <Setter Property="BorderBrush" Value="#DFD5C5"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="FontWeight" Value="Medium"/>
            <Setter Property="Padding" Value="13,7"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="6" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#DCD0C0"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter Property="Opacity" Value="0.42"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="IconBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#7F7062"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="FontSize" Value="11.5"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="MinWidth" Value="28"/>
            <Setter Property="MinHeight" Value="28"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="5" Padding="6,4">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#DCD0C0"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter Property="Opacity" Value="0.35"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="DeleteBtn" TargetType="Button" BasedOn="{StaticResource IconBtn}">
            <Setter Property="Foreground" Value="#B85A4B"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="5" Padding="6,4">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#F9EAE7"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="TabBtn" TargetType="Button">
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="BorderBrush" Value="Transparent"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="11,9,10,9"/>
            <Setter Property="Margin" Value="0,0,0,5"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="8" Padding="{TemplateBinding Padding}">
                            <ContentPresenter/>
                        </Border>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="InputBox" TargetType="TextBox">
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="Foreground" Value="#3F352E"/>
            <Setter Property="Background" Value="White"/>
            <Setter Property="BorderBrush" Value="#D6CBB8"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="10,7"/>
            <Setter Property="VerticalContentAlignment" Value="Center"/>
            <Setter Property="TextWrapping" Value="Wrap"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="TextBox">
                        <Border x:Name="bd" Background="{TemplateBinding Background}"
                                BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}"
                                CornerRadius="6">
                            <ScrollViewer x:Name="PART_ContentHost" Padding="{TemplateBinding Padding}"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsKeyboardFocused" Value="True">
                                <Setter TargetName="bd" Property="BorderBrush" Value="#8E745E"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Grid>
        <Grid.ColumnDefinitions>
            <ColumnDefinition Width="206"/>
            <ColumnDefinition Width="*"/>
        </Grid.ColumnDefinitions>

        <!-- Sidebar -->
        <Border Grid.Column="0" Background="#EAE1D3" BorderBrush="#DFD5C5" BorderThickness="0,0,1,0" Padding="16,22,16,18">
            <DockPanel LastChildFill="True">
                <StackPanel DockPanel.Dock="Top" Margin="8,0,8,22">
                    <TextBlock Text="Moodboard" FontSize="20" FontWeight="Bold" Foreground="#3F352E"/>
                    <TextBlock Text="Local Desktop Editor" FontSize="11.5" Foreground="#7F7062" Margin="0,2,0,0"/>
                </StackPanel>

                <StackPanel DockPanel.Dock="Bottom" Margin="0,14,0,0">
                    <Button x:Name="ReloadBtn" Content="Reload from Skin" Style="{StaticResource SecondaryBtn}" Margin="0,0,0,8"/>
                    <Button x:Name="RefreshBtn" Content="Refresh Desktop" Style="{StaticResource SecondaryBtn}"/>
                </StackPanel>

                <StackPanel x:Name="NavPanel">
                    <Button x:Name="TabClass" Tag="class" Style="{StaticResource TabBtn}">
                        <DockPanel><Ellipse Width="10" Height="10" Fill="#B9967F" Stroke="#46443A32" StrokeThickness="1" Margin="0,0,10,0" DockPanel.Dock="Left"/><TextBlock Text="Class Notes" FontSize="13" FontWeight="Medium" Foreground="#3F352E" VerticalAlignment="Center"/></DockPanel>
                    </Button>
                    <Button x:Name="TabTodo" Tag="todo" Style="{StaticResource TabBtn}">
                        <DockPanel>
                            <Ellipse Width="10" Height="10" Fill="#F5EFE2" Stroke="#46443A32" StrokeThickness="1" Margin="0,0,10,0" DockPanel.Dock="Left"/>
                            <Border x:Name="TodoBadgeBorder" Background="#443A32" CornerRadius="9" Padding="7,1" DockPanel.Dock="Right" VerticalAlignment="Center">
                                <TextBlock x:Name="TodoBadgeText" Text="0" FontSize="10.5" FontWeight="SemiBold" Foreground="White"/>
                            </Border>
                            <TextBlock Text="To Do" FontSize="13" FontWeight="Medium" Foreground="#3F352E" VerticalAlignment="Center"/>
                        </DockPanel>
                    </Button>
                    <Button x:Name="TabProjects" Tag="projects" Style="{StaticResource TabBtn}">
                        <DockPanel><Ellipse Width="10" Height="10" Fill="#D4C4AE" Stroke="#46443A32" StrokeThickness="1" Margin="0,0,10,0" DockPanel.Dock="Left"/><TextBlock Text="Projects" FontSize="13" FontWeight="Medium" Foreground="#3F352E" VerticalAlignment="Center"/></DockPanel>
                    </Button>
                    <Button x:Name="TabQuote" Tag="quote" Style="{StaticResource TabBtn}">
                        <DockPanel><Ellipse Width="10" Height="10" Fill="#E4C7B5" Stroke="#46443A32" StrokeThickness="1" Margin="0,0,10,0" DockPanel.Dock="Left"/><TextBlock Text="Motivation" FontSize="13" FontWeight="Medium" Foreground="#3F352E" VerticalAlignment="Center"/></DockPanel>
                    </Button>
                    <Button x:Name="TabWip" Tag="wip" Style="{StaticResource TabBtn}">
                        <DockPanel><Ellipse Width="10" Height="10" Fill="#888C80" Stroke="#46443A32" StrokeThickness="1" Margin="0,0,10,0" DockPanel.Dock="Left"/><TextBlock Text="W I P" FontSize="13" FontWeight="Medium" Foreground="#3F352E" VerticalAlignment="Center"/></DockPanel>
                    </Button>
                    <Button x:Name="TabPhoto" Tag="photo" Style="{StaticResource TabBtn}">
                        <DockPanel><Ellipse Width="10" Height="10" Fill="#DACFC0" Stroke="#46443A32" StrokeThickness="1" Margin="0,0,10,0" DockPanel.Dock="Left"/><TextBlock Text="Polaroid" FontSize="13" FontWeight="Medium" Foreground="#3F352E" VerticalAlignment="Center"/></DockPanel>
                    </Button>
                </StackPanel>
            </DockPanel>
        </Border>

        <!-- Main content + bottom action bar -->
        <Grid Grid.Column="1">
            <Grid.RowDefinitions>
                <RowDefinition Height="*"/>
                <RowDefinition Height="Auto"/>
            </Grid.RowDefinitions>

            <ScrollViewer Grid.Row="0" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Padding="24,18,24,14">
                <Border Background="#FCF9F3" BorderBrush="#DFD5C5" BorderThickness="1" CornerRadius="12" Padding="22,20,22,22" VerticalAlignment="Top">
                    <StackPanel x:Name="ContentStack"/>
                </Border>
            </ScrollViewer>

            <Border Grid.Row="1" MinHeight="58" Background="#FCF9F3" BorderBrush="#DFD5C5" BorderThickness="0,1,0,0" Padding="24,11">
                <DockPanel LastChildFill="False">
                    <Border x:Name="StatusPill" CornerRadius="12" Padding="11,5,12,5" VerticalAlignment="Center" DockPanel.Dock="Left" Background="#E5EEE3">
                        <StackPanel Orientation="Horizontal">
                            <Ellipse x:Name="StatusDot" Width="7" Height="7" Fill="#557153" Margin="0,0,7,0" VerticalAlignment="Center"/>
                            <TextBlock x:Name="StatusText" Text="Live on desktop" FontSize="11.5" FontWeight="SemiBold" Foreground="#557153" VerticalAlignment="Center"/>
                        </StackPanel>
                    </Border>

                    <StackPanel Orientation="Horizontal" VerticalAlignment="Center" DockPanel.Dock="Right">
                        <CheckBox x:Name="AutoSaveBox" Content="Auto-save &amp; update desktop" IsChecked="True" FontSize="12" Foreground="#7F7062" VerticalAlignment="Center" Margin="0,0,16,0"/>
                        <Button x:Name="SaveBtn" Content="Save &amp; Apply  (Ctrl+S)" Style="{StaticResource PrimaryBtn}"/>
                    </StackPanel>
                </DockPanel>
            </Border>
        </Grid>
    </Grid>
</Window>
'@

    $reader = New-Object System.Xml.XmlNodeReader ([xml]$xaml)
    $script:win = [Windows.Markup.XamlReader]::Load($reader)

    if (Test-Path $script:IconPath) {
        try {
            $script:win.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create((New-Object System.Uri($script:IconPath, [System.UriKind]::Absolute)))
        } catch {}
    }

    $script:ContentStack = $script:win.FindName('ContentStack')
    $script:TodoBadgeBorder = $script:win.FindName('TodoBadgeBorder')
    $script:TodoBadgeText = $script:win.FindName('TodoBadgeText')
    $script:StatusPill = $script:win.FindName('StatusPill')
    $script:StatusDot = $script:win.FindName('StatusDot')
    $script:StatusText = $script:win.FindName('StatusText')
    $script:AutoSaveBox = $script:win.FindName('AutoSaveBox')
    $script:SaveBtn = $script:win.FindName('SaveBtn')
    $script:ReloadBtn = $script:win.FindName('ReloadBtn')
    $script:RefreshBtn = $script:win.FindName('RefreshBtn')

    $script:tabMap = [ordered]@{
        class    = $script:win.FindName('TabClass')
        todo     = $script:win.FindName('TabTodo')
        projects = $script:win.FindName('TabProjects')
        quote    = $script:win.FindName('TabQuote')
        wip      = $script:win.FindName('TabWip')
        photo    = $script:win.FindName('TabPhoto')
    }

    # Shared UI refs (NO closure capturing anywhere - 100% reliable in PowerShell 5.1!)
    $script:photoT1 = $null
    $script:photoT2 = $null
    $script:photoCap = $null
    $script:qaInput = $null
    $script:qaPlaceholder = $null
    $script:qaListKey = ''
    $script:qaMax = 0
    $script:qaIsTodo = $false
    $script:qaEnabled = $false

    $script:data = Load-MoodboardData $script:IniPath
    $script:activeTab = if ($script:tabMap.Contains($Tab.ToLowerInvariant())) { $Tab.ToLowerInvariant() } else { 'todo' }
    $script:isDirty = $false
    $script:suppress = $false

    $script:bc = New-Object System.Windows.Media.BrushConverter
    function Brush([string]$hex) { return $script:bc.ConvertFromString($hex) }

    $script:autoSaveTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:autoSaveTimer.Interval = [TimeSpan]::FromMilliseconds(650)
    $script:autoSaveTimer.Add_Tick({
        $script:autoSaveTimer.Stop()
        if ($script:isDirty -and $script:AutoSaveBox.IsChecked) {
            Save-AndApply
        }
    })

    function Set-Status([string]$text, [bool]$dirty, [bool]$isErr = $false) {
        if ($isErr) {
            $script:StatusPill.Background = Brush '#F9EAE7'
            $script:StatusDot.Fill = Brush '#B85A4B'
            $script:StatusText.Foreground = Brush '#B85A4B'
        } elseif ($dirty) {
            $script:StatusPill.Background = Brush '#F7EBDD'
            $script:StatusDot.Fill = Brush '#B06C35'
            $script:StatusText.Foreground = Brush '#B06C35'
        } else {
            $script:StatusPill.Background = Brush '#E5EEE3'
            $script:StatusDot.Fill = Brush '#557153'
            $script:StatusText.Foreground = Brush '#557153'
        }
        $script:StatusText.Text = $text
    }

    function Update-TodoBadge {
        $pending = 0
        foreach ($t in $script:data.Todos) { if (-not $t.Done) { $pending++ } }
        $script:TodoBadgeText.Text = "$pending"
        $script:TodoBadgeBorder.Visibility = if ($pending -gt 0) { 'Visible' } else { 'Collapsed' }
    }

    function Save-AndApply {
        try {
            $script:autoSaveTimer.Stop()
            Save-MoodboardData $script:IniPath $script:data
            $script:isDirty = $false
            Update-TodoBadge
            if ($script:AutoSaveBox.IsChecked) {
                $ok = Invoke-RainmeterRefresh
                Set-Status $(if ($ok) { 'Saved & live on desktop' } else { 'Saved (Rainmeter not running)' }) $false $false
            } else {
                Set-Status 'Saved to file' $false $false
            }
        } catch {
            Set-Status 'Save failed' $false $true
            if ($UiTest.Length -eq 0) {
                [System.Windows.MessageBox]::Show("Could not save changes:`n`n$($_.Exception.Message)", 'Save Error', 'OK', 'Error') | Out-Null
            } else {
                throw
            }
        }
    }

    function Mark-Dirty {
        if ($script:suppress) { return }
        $script:isDirty = $true
        Update-TodoBadge
        if ($script:AutoSaveBox.IsChecked) {
            Set-Status 'Saving...' $true $false
            $script:autoSaveTimer.Stop()
            $script:autoSaveTimer.Start()
        } else {
            Set-Status 'Unsaved changes' $true $false
        }
    }

    function Commit-Immediate {
        if ($script:suppress) { return }
        $script:isDirty = $true
        Update-TodoBadge
        if ($script:AutoSaveBox.IsChecked) {
            $script:autoSaveTimer.Stop()
            Save-AndApply
        } else {
            Set-Status 'Unsaved changes' $true $false
        }
    }

    function Update-PolaroidPreview {
        if ($null -eq $script:photoT1) { return }
        $script:photoT1.Text = $script:data.PhotoTitle1
        $script:photoT2.Text = $script:data.PhotoTitle2
        $script:photoT1.Visibility = if ([string]::IsNullOrWhiteSpace($script:data.PhotoTitle1)) { 'Collapsed' } else { 'Visible' }
        $script:photoT2.Visibility = if ([string]::IsNullOrWhiteSpace($script:data.PhotoTitle2)) { 'Collapsed' } else { 'Visible' }
        $script:photoCap.Text = $script:data.PhotoCaption
    }

    function Invoke-RowAction($meta) {
        $list = $script:data[$meta.ListKey]
        $idx = [int]$meta.Index
        $act = [string]$meta.Action

        if ($act -eq 'up' -and $idx -gt 0 -and $idx -lt $list.Count) {
            $tmp = $list[$idx]
            $list[$idx] = $list[$idx - 1]
            $list[$idx - 1] = $tmp
            Commit-Immediate
            Render-ActiveTab
        } elseif ($act -eq 'down' -and $idx -ge 0 -and $idx -lt ($list.Count - 1)) {
            $tmp = $list[$idx]
            $list[$idx] = $list[$idx + 1]
            $list[$idx + 1] = $tmp
            Commit-Immediate
            Render-ActiveTab
        } elseif ($act -eq 'del' -and $idx -ge 0 -and $idx -lt $list.Count) {
            $list.RemoveAt($idx)
            Commit-Immediate
            Render-ActiveTab
        }
    }

    function Invoke-QuickAdd {
        if (-not $script:qaEnabled -or $null -eq $script:qaInput) { return }
        $val = $script:qaInput.Text.Trim()
        if ($val.Length -eq 0) { return }
        $list = $script:data[$script:qaListKey]
        if ($list.Count -ge $script:qaMax) { return }
        if ($script:qaIsTodo) {
            [void]$list.Add([ordered]@{ Text = $val; Done = $false })
        } else {
            [void]$list.Add($val)
        }
        Commit-Immediate
        Render-ActiveTab
        if ($null -ne $script:qaInput -and $script:qaInput.IsEnabled) {
            [void]$script:qaInput.Focus()
        }
    }

    function New-FieldLabel([string]$text) {
        $lbl = New-Object System.Windows.Controls.TextBlock
        $lbl.Text = $text
        $lbl.FontSize = 11.5
        $lbl.FontWeight = 'SemiBold'
        $lbl.Foreground = Brush '#7F7062'
        $lbl.Margin = New-Object System.Windows.Thickness(0, 0, 0, 5)
        return $lbl
    }

    function New-InputBox([string]$text, [double]$fontSize = 13) {
        $tb = New-Object System.Windows.Controls.TextBox
        $tb.Style = $script:win.FindResource('InputBox')
        $tb.Text = if ($null -eq $text) { '' } else { $text }
        $tb.FontSize = $fontSize
        return $tb
    }

    function Add-CardHeader([string]$title, [string]$subtitle, [string]$accentHex, $rightEl = $null) {
        $g = New-Object System.Windows.Controls.Grid
        $g.Margin = New-Object System.Windows.Thickness(0, 0, 0, 16)
        $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = New-Object System.Windows.GridLength(1, 'Star')
        $c2 = New-Object System.Windows.Controls.ColumnDefinition; $c2.Width = [System.Windows.GridLength]::Auto
        [void]$g.ColumnDefinitions.Add($c1); [void]$g.ColumnDefinitions.Add($c2)

        if ($null -ne $rightEl) {
            $rightEl.VerticalAlignment = 'Center'
            $rightEl.Margin = New-Object System.Windows.Thickness(12, 0, 0, 0)
            [System.Windows.Controls.Grid]::SetColumn($rightEl, 1)
            [void]$g.Children.Add($rightEl)
        }

        $left = New-Object System.Windows.Controls.Grid
        $lc1 = New-Object System.Windows.Controls.ColumnDefinition; $lc1.Width = [System.Windows.GridLength]::Auto
        $lc2 = New-Object System.Windows.Controls.ColumnDefinition; $lc2.Width = New-Object System.Windows.GridLength(1, 'Star')
        [void]$left.ColumnDefinitions.Add($lc1); [void]$left.ColumnDefinitions.Add($lc2)

        $sw = New-Object System.Windows.Controls.Border
        $sw.Width = 6; $sw.Height = 32; $sw.CornerRadius = New-Object System.Windows.CornerRadius(3)
        $sw.Background = Brush $accentHex
        $sw.Margin = New-Object System.Windows.Thickness(0, 2, 12, 0)
        $sw.VerticalAlignment = 'Center'
        [System.Windows.Controls.Grid]::SetColumn($sw, 0)
        [void]$left.Children.Add($sw)

        $sp = New-Object System.Windows.Controls.StackPanel
        $t = New-Object System.Windows.Controls.TextBlock
        $t.Text = $title; $t.FontSize = 18; $t.FontWeight = 'Bold'; $t.Foreground = Brush '#3F352E'
        [void]$sp.Children.Add($t)

        $s = New-Object System.Windows.Controls.TextBlock
        $s.Text = $subtitle; $s.FontSize = 12; $s.Foreground = Brush '#7F7062'
        $s.TextWrapping = 'Wrap'; $s.Margin = New-Object System.Windows.Thickness(0, 1, 0, 0)
        [void]$sp.Children.Add($s)

        [System.Windows.Controls.Grid]::SetColumn($sp, 1)
        [void]$left.Children.Add($sp)
        [System.Windows.Controls.Grid]::SetColumn($left, 0)
        [void]$g.Children.Add($left)
        [void]$script:ContentStack.Children.Add($g)
    }

    function Add-TwoFields([string]$l1, [string]$field1, [string]$l2, [string]$field2, [bool]$isPhoto = $false) {
        $g = New-Object System.Windows.Controls.Grid
        $g.Margin = New-Object System.Windows.Thickness(0, 0, 0, 18)
        $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = New-Object System.Windows.GridLength(1, 'Star')
        $cg = New-Object System.Windows.Controls.ColumnDefinition; $cg.Width = New-Object System.Windows.GridLength(14)
        $c2 = New-Object System.Windows.Controls.ColumnDefinition; $c2.Width = New-Object System.Windows.GridLength(1.2, 'Star')
        [void]$g.ColumnDefinitions.Add($c1); [void]$g.ColumnDefinitions.Add($cg); [void]$g.ColumnDefinitions.Add($c2)

        $p1 = New-Object System.Windows.Controls.StackPanel
        [void]$p1.Children.Add((New-FieldLabel $l1))
        $tb1 = New-InputBox ([string]$script:data[$field1]) 13
        $tb1.Tag = @{ Field = $field1; IsPhoto = $isPhoto }
        $tb1.Add_TextChanged({
            param($s, $e)
            if ($script:suppress) { return }
            $script:data[$s.Tag.Field] = $s.Text
            if ($s.Tag.IsPhoto) { Update-PolaroidPreview }
            Mark-Dirty
        })
        [void]$p1.Children.Add($tb1)
        [System.Windows.Controls.Grid]::SetColumn($p1, 0)
        [void]$g.Children.Add($p1)

        $p2 = New-Object System.Windows.Controls.StackPanel
        [void]$p2.Children.Add((New-FieldLabel $l2))
        $tb2 = New-InputBox ([string]$script:data[$field2]) 13
        $tb2.Tag = @{ Field = $field2; IsPhoto = $isPhoto }
        $tb2.Add_TextChanged({
            param($s, $e)
            if ($script:suppress) { return }
            $script:data[$s.Tag.Field] = $s.Text
            if ($s.Tag.IsPhoto) { Update-PolaroidPreview }
            Mark-Dirty
        })
        [void]$p2.Children.Add($tb2)
        [System.Windows.Controls.Grid]::SetColumn($p2, 2)
        [void]$g.Children.Add($p2)

        [void]$script:ContentStack.Children.Add($g)
    }

    function Add-EmptyHint([string]$text) {
        $b = New-Object System.Windows.Controls.Border
        $b.Background = Brush '#F8F4ED'; $b.BorderBrush = Brush '#E8DFD1'; $b.BorderThickness = New-Object System.Windows.Thickness(1)
        $b.CornerRadius = New-Object System.Windows.CornerRadius(8); $b.Padding = New-Object System.Windows.Thickness(14, 12, 14, 12)
        $b.Margin = New-Object System.Windows.Thickness(0, 0, 0, 10)
        $tb = New-Object System.Windows.Controls.TextBlock
        $tb.Text = $text; $tb.FontSize = 12.5; $tb.Foreground = Brush '#7F7062'; $tb.FontStyle = 'Italic'
        $b.Child = $tb
        [void]$script:ContentStack.Children.Add($b)
    }

    function New-ItemRow([string]$listKey, [int]$idx, [int]$total, [string]$badge, [string]$text, [bool]$isTodo, [bool]$done) {
        $row = New-Object System.Windows.Controls.Border
        $row.Background = Brush '#F8F4ED'; $row.BorderBrush = Brush '#E8DFD1'; $row.BorderThickness = New-Object System.Windows.Thickness(1)
        $row.CornerRadius = New-Object System.Windows.CornerRadius(8); $row.Padding = New-Object System.Windows.Thickness(10, 7, 8, 7)
        $row.Margin = New-Object System.Windows.Thickness(0, 0, 0, 8)

        $dock = New-Object System.Windows.Controls.DockPanel
        $dock.LastChildFill = $true

        if ($isTodo) {
            $cb = New-Object System.Windows.Controls.CheckBox
            $cb.IsChecked = $done
            $cb.Tag = $idx
            $cb.VerticalAlignment = 'Center'
            $cb.Margin = New-Object System.Windows.Thickness(2, 0, 10, 0)
            $cb.Add_Checked({
                param($s, $e)
                if ($script:suppress) { return }
                $script:data.Todos[[int]$s.Tag].Done = $true
                Commit-Immediate
                Render-ActiveTab
            })
            $cb.Add_Unchecked({
                param($s, $e)
                if ($script:suppress) { return }
                $script:data.Todos[[int]$s.Tag].Done = $false
                Commit-Immediate
                Render-ActiveTab
            })
            [System.Windows.Controls.DockPanel]::SetDock($cb, 'Left')
            [void]$dock.Children.Add($cb)
        } else {
            $bd = New-Object System.Windows.Controls.Border
            $bd.MinWidth = 26; $bd.Height = 24; $bd.CornerRadius = New-Object System.Windows.CornerRadius(5)
            $bd.Background = Brush '#E7DDD0'; $bd.Margin = New-Object System.Windows.Thickness(0, 0, 10, 0); $bd.VerticalAlignment = 'Center'
            $bt = New-Object System.Windows.Controls.TextBlock
            $bt.Text = $badge; $bt.FontSize = 11.5; $bt.FontWeight = 'SemiBold'; $bt.Foreground = Brush '#3F352E'
            $bt.HorizontalAlignment = 'Center'; $bt.VerticalAlignment = 'Center'
            $bd.Child = $bt
            [System.Windows.Controls.DockPanel]::SetDock($bd, 'Left')
            [void]$dock.Children.Add($bd)
        }

        $actions = New-Object System.Windows.Controls.StackPanel
        $actions.Orientation = 'Horizontal'; $actions.VerticalAlignment = 'Center'; $actions.Margin = New-Object System.Windows.Thickness(8, 0, 0, 0)

        $up = New-Object System.Windows.Controls.Button
        $up.Style = $script:win.FindResource('IconBtn'); $up.Content = $script:UpChar; $up.ToolTip = 'Move up'
        $up.IsEnabled = ($idx -gt 0)
        $up.Tag = @{ ListKey = $listKey; Index = $idx; Action = 'up' }
        $up.Add_Click({ param($s, $e) Invoke-RowAction $s.Tag })
        [void]$actions.Children.Add($up)

        $dn = New-Object System.Windows.Controls.Button
        $dn.Style = $script:win.FindResource('IconBtn'); $dn.Content = $script:DownChar; $dn.ToolTip = 'Move down'
        $dn.IsEnabled = ($idx -lt ($total - 1))
        $dn.Tag = @{ ListKey = $listKey; Index = $idx; Action = 'down' }
        $dn.Add_Click({ param($s, $e) Invoke-RowAction $s.Tag })
        [void]$actions.Children.Add($dn)

        $del = New-Object System.Windows.Controls.Button
        $del.Style = $script:win.FindResource('DeleteBtn'); $del.Content = $script:DelChar; $del.ToolTip = 'Delete line'
        $del.Tag = @{ ListKey = $listKey; Index = $idx; Action = 'del' }
        $del.Add_Click({ param($s, $e) Invoke-RowAction $s.Tag })
        [void]$actions.Children.Add($del)

        [System.Windows.Controls.DockPanel]::SetDock($actions, 'Right')
        [void]$dock.Children.Add($actions)

        $tb = New-InputBox $text 13
        if ($done) { $tb.Foreground = Brush '#7F7062' }
        $tb.Tag = @{ ListKey = $listKey; Index = $idx; IsTodo = $isTodo }
        $tb.Add_TextChanged({
            param($s, $e)
            if ($script:suppress) { return }
            $meta = $s.Tag
            if ($meta.IsTodo) {
                $script:data.Todos[[int]$meta.Index].Text = $s.Text
            } else {
                $script:data[$meta.ListKey][[int]$meta.Index] = $s.Text
            }
            Mark-Dirty
        })
        [void]$dock.Children.Add($tb)

        $row.Child = $dock
        return $row
    }

    function Add-QuickAddBar([string]$listKey, [int]$max, [bool]$isTodo, [string]$placeholder) {
        $list = $script:data[$listKey]
        $enabled = ($list.Count -lt $max)
        $script:qaListKey = $listKey
        $script:qaMax = $max
        $script:qaIsTodo = $isTodo
        $script:qaEnabled = $enabled

        $bar = New-Object System.Windows.Controls.Border
        $bar.Margin = New-Object System.Windows.Thickness(0, 8, 0, 0)
        $bar.Padding = New-Object System.Windows.Thickness(10, 9, 10, 9)
        $bar.Background = Brush '#FCF9F3'; $bar.BorderBrush = Brush '#D6CBB8'; $bar.BorderThickness = New-Object System.Windows.Thickness(1)
        $bar.CornerRadius = New-Object System.Windows.CornerRadius(8)

        $dock = New-Object System.Windows.Controls.DockPanel
        $dock.LastChildFill = $true

        $btn = New-Object System.Windows.Controls.Button
        $btn.Style = $script:win.FindResource('PrimaryBtn')
        $btn.Content = '+ Add'; $btn.Padding = New-Object System.Windows.Thickness(15, 7, 15, 7)
        $btn.Margin = New-Object System.Windows.Thickness(10, 0, 0, 0); $btn.IsEnabled = $enabled
        $btn.Add_Click({ param($s, $e) Invoke-QuickAdd })
        [System.Windows.Controls.DockPanel]::SetDock($btn, 'Right')
        [void]$dock.Children.Add($btn)

        $hostGrid = New-Object System.Windows.Controls.Grid
        $inp = New-InputBox '' 13
        $inp.IsEnabled = $enabled

        $ph = New-Object System.Windows.Controls.TextBlock
        $ph.Text = if ($enabled) { $placeholder } else { "Maximum items reached $script:EmDash delete a line to add another." }
        $ph.FontSize = 12.5; $ph.Foreground = Brush '#7F7062'; $ph.IsHitTestVisible = $false
        $ph.VerticalAlignment = 'Center'; $ph.Margin = New-Object System.Windows.Thickness(12, 0, 8, 0)

        $script:qaInput = $inp
        $script:qaPlaceholder = $ph

        $inp.Add_TextChanged({
            param($s, $e)
            if ($null -ne $script:qaPlaceholder) {
                $script:qaPlaceholder.Visibility = if ($s.Text.Length -eq 0) { 'Visible' } else { 'Collapsed' }
            }
        })
        $inp.Add_KeyDown({
            param($s, $e)
            if ($e.Key -eq 'Enter') {
                $e.Handled = $true
                Invoke-QuickAdd
            }
        })

        [void]$hostGrid.Children.Add($inp)
        [void]$hostGrid.Children.Add($ph)
        [void]$dock.Children.Add($hostGrid)
        $bar.Child = $dock
        [void]$script:ContentStack.Children.Add($bar)
    }

    function Add-SectionCount([string]$label, [int]$count, [int]$max) {
        $dp = New-Object System.Windows.Controls.DockPanel
        $dp.Margin = New-Object System.Windows.Thickness(0, 0, 0, 8)
        $ct = New-Object System.Windows.Controls.TextBlock
        $ct.Text = "$count / $max"; $ct.FontSize = 11.5; $ct.Foreground = Brush '#7F7062'
        [System.Windows.Controls.DockPanel]::SetDock($ct, 'Right')
        [void]$dp.Children.Add($ct)
        [void]$dp.Children.Add((New-FieldLabel $label))
        [void]$script:ContentStack.Children.Add($dp)
    }

    function Render-StringList([string]$label, [string]$listKey, [int]$max, [string]$placeholder, [string]$badgeMode) {
        $list = $script:data[$listKey]
        Add-SectionCount $label $list.Count $max
        if ($list.Count -eq 0) {
            Add-EmptyHint "No lines yet $script:EmDash add one below."
        } else {
            for ($i = 0; $i -lt $list.Count; $i++) {
                $badge = switch ($badgeMode) {
                    'bullet' { $script:BulletChar }
                    'num2'   { '{0:00}' -f ($i + 1) }
                    'num1'   { [string]($i + 1) }
                    'wip'    { if ($i -eq 0) { $script:StarChar } else { $script:BulletChar } }
                    default  { $script:BulletChar }
                }
                [void]$script:ContentStack.Children.Add((New-ItemRow $listKey $i $list.Count $badge $list[$i] $false $false))
            }
        }
        Add-QuickAddBar $listKey $max $false $placeholder
    }

    function Render-ActiveTab {
        $script:suppress = $true
        $script:photoT1 = $null
        $script:photoT2 = $null
        $script:photoCap = $null
        $script:qaInput = $null
        $script:qaPlaceholder = $null
        $script:ContentStack.Children.Clear()

        switch ($script:activeTab) {
            'class' {
                Add-CardHeader 'Class Notes' "Terracotta kraft card $script:EmDash bullets are added automatically on your desktop." '#B9967F' $null
                Add-TwoFields 'CARD TITLE' 'ClassHeading' 'SUBTITLE / TAG' 'ClassTag' $false
                Render-StringList 'NOTE LINES' 'ClassLines' $script:MaxClassLines 'Type a new note and press Enter...' 'bullet'
            }
            'todo' {
                $doneCount = 0
                foreach ($t in $script:data.Todos) { if ($t.Done) { $doneCount++ } }
                $clrBtn = New-Object System.Windows.Controls.Button
                $clrBtn.Name = 'ClearCheckedBtn'
                $clrBtn.Style = $script:win.FindResource('SecondaryBtn')
                $clrBtn.Content = 'Clear Checked'
                $clrBtn.IsEnabled = ($doneCount -gt 0)
                $clrBtn.Add_Click({
                    param($s, $e)
                    for ($k = $script:data.Todos.Count - 1; $k -ge 0; $k--) {
                        if ($script:data.Todos[$k].Done) { $script:data.Todos.RemoveAt($k) }
                    }
                    Commit-Immediate
                    Render-ActiveTab
                })
                Add-CardHeader 'To Do' "Ivory cotton card $script:EmDash click tasks here or directly on your desktop to check them off." '#E8DFCC' $clrBtn
                Add-TwoFields 'CARD TITLE' 'TodoHeading' 'SUBTITLE' 'TodoSub' $false
                Add-SectionCount 'TASKS' $script:data.Todos.Count $script:MaxTodos

                if ($script:data.Todos.Count -eq 0) {
                    Add-EmptyHint "No tasks right now $script:EmDash add one below."
                } else {
                    for ($i = 0; $i -lt $script:data.Todos.Count; $i++) {
                        $item = $script:data.Todos[$i]
                        [void]$script:ContentStack.Children.Add((New-ItemRow 'Todos' $i $script:data.Todos.Count '' $item.Text $true $item.Done))
                    }
                }
                Add-QuickAddBar 'Todos' $script:MaxTodos $true 'Type a new task and press Enter...'
            }
            'projects' {
                Add-CardHeader 'Projects' "Sand linen card $script:EmDash numbers (01, 02, 03...) update automatically when you add or remove items." '#D4C4AE' $null
                Add-TwoFields 'CARD TITLE' 'ProjectHeading' 'SUBTITLE' 'ProjectSub' $false
                Render-StringList 'PROJECT ITEMS' 'Projects' $script:MaxProjects 'Type a new project and press Enter...' 'num2'
            }
            'quote' {
                Add-CardHeader 'Motivation Quote' "Blush stationery card $script:EmDash displayed in handwritten Segoe Script." '#E4C7B5' $null
                Render-StringList 'QUOTE LINES' 'QuoteLines' $script:MaxQuoteLines 'Type a quote line and press Enter...' 'num1'
            }
            'wip' {
                Add-CardHeader 'W I P' "Muted sage card $script:EmDash the first line automatically appears as your bold headline." '#888C80' $null
                Add-TwoFields 'CARD TITLE' 'WipHeading' 'SUBTITLE' 'WipSub' $false
                Render-StringList 'LINES' 'WipLines' $script:MaxWipLines 'Type a line and press Enter...' 'wip'
            }
            'photo' {
                Add-CardHeader 'Polaroid Card' "Instant-film photo card $script:EmDash customize the inner photo text and handwritten caption." '#DACFC0' $null
                Add-TwoFields 'PHOTO LINE 1' 'PhotoTitle1' 'PHOTO LINE 2' 'PhotoTitle2' $true

                [void]$script:ContentStack.Children.Add((New-FieldLabel 'HANDWRITTEN CAPTION'))
                $capBox = New-InputBox ([string]$script:data.PhotoCaption) 14
                $capBox.Margin = New-Object System.Windows.Thickness(0, 0, 0, 22)
                $capBox.Tag = @{ Field = 'PhotoCaption'; IsPhoto = $true }
                $capBox.Add_TextChanged({
                    param($s, $e)
                    if ($script:suppress) { return }
                    $script:data.PhotoCaption = $s.Text
                    Update-PolaroidPreview
                    Mark-Dirty
                })
                [void]$script:ContentStack.Children.Add($capBox)

                $pl = New-FieldLabel 'LIVE PREVIEW'; $pl.HorizontalAlignment = 'Center'
                [void]$script:ContentStack.Children.Add($pl)

                $frame = New-Object System.Windows.Controls.Border
                $frame.Width = 250; $frame.Background = Brush '#FBF8F1'; $frame.BorderBrush = Brush '#DFD5C5'
                $frame.BorderThickness = New-Object System.Windows.Thickness(1); $frame.Padding = New-Object System.Windows.Thickness(13, 13, 13, 14)
                $frame.HorizontalAlignment = 'Center'; $frame.CornerRadius = New-Object System.Windows.CornerRadius(2)

                $pf = New-Object System.Windows.Controls.StackPanel
                $well = New-Object System.Windows.Controls.Border
                $well.Height = 136; $well.Background = Brush '#D7CBBA'; $well.BorderBrush = Brush '#BAAD9B'; $well.BorderThickness = New-Object System.Windows.Thickness(1)
                $wt = New-Object System.Windows.Controls.StackPanel; $wt.VerticalAlignment = 'Center'; $wt.HorizontalAlignment = 'Center'

                $script:photoT1 = New-Object System.Windows.Controls.TextBlock
                $script:photoT1.FontSize = 14; $script:photoT1.Foreground = Brush '#736658'; $script:photoT1.HorizontalAlignment = 'Center'
                $script:photoT2 = New-Object System.Windows.Controls.TextBlock
                $script:photoT2.FontSize = 14; $script:photoT2.Foreground = Brush '#736658'; $script:photoT2.HorizontalAlignment = 'Center'; $script:photoT2.Margin = New-Object System.Windows.Thickness(0, 2, 0, 0)
                [void]$wt.Children.Add($script:photoT1); [void]$wt.Children.Add($script:photoT2)
                $well.Child = $wt
                [void]$pf.Children.Add($well)

                $script:photoCap = New-Object System.Windows.Controls.TextBlock
                $script:photoCap.FontFamily = New-Object System.Windows.Media.FontFamily('Segoe Script')
                $script:photoCap.FontSize = 20; $script:photoCap.Foreground = Brush '#3F352E'; $script:photoCap.HorizontalAlignment = 'Center'
                $script:photoCap.TextAlignment = 'Center'; $script:photoCap.TextWrapping = 'Wrap'; $script:photoCap.Margin = New-Object System.Windows.Thickness(4, 14, 4, 4)
                [void]$pf.Children.Add($script:photoCap)
                $frame.Child = $pf
                [void]$script:ContentStack.Children.Add($frame)
                Update-PolaroidPreview
            }
        }
        $script:suppress = $false
    }

    function Select-Tab([string]$key) {
        $script:activeTab = $key
        foreach ($entry in $script:tabMap.GetEnumerator()) {
            $active = ($entry.Key -eq $key)
            $entry.Value.Background = if ($active) { Brush '#FCF9F3' } else { [System.Windows.Media.Brushes]::Transparent }
            $entry.Value.BorderBrush = if ($active) { Brush '#DFD5C5' } else { [System.Windows.Media.Brushes]::Transparent }
        }
        Render-ActiveTab
    }

    foreach ($entry in $script:tabMap.GetEnumerator()) {
        $entry.Value.Add_Click({
            param($s, $e)
            Select-Tab ([string]$s.Tag)
        })
    }

    $script:SaveBtn.Add_Click({ Save-AndApply })
    $script:AutoSaveBox.Add_Checked({ if ($script:isDirty) { Save-AndApply } })

    $script:ReloadBtn.Add_Click({
        if ($script:isDirty) {
            $r = [System.Windows.MessageBox]::Show('Discard unsaved edits and reload current notes & checkboxes from desktop?', 'Reload from Skin', 'YesNo', 'Question')
            if ($r -ne 'Yes') { return }
        }
        $script:autoSaveTimer.Stop()
        $script:data = Load-MoodboardData $script:IniPath
        $script:isDirty = $false
        Update-TodoBadge
        Render-ActiveTab
        Set-Status 'Reloaded from desktop' $false $false
    })

    $script:RefreshBtn.Add_Click({
        $ok = Invoke-RainmeterRefresh
        Set-Status $(if ($ok) { 'Desktop refreshed' } else { 'Rainmeter not found' }) $false (-not $ok)
    })

    $script:win.Add_PreviewKeyDown({
        param($s, $e)
        if ($e.Key -eq 'S' -and ([System.Windows.Input.Keyboard]::Modifiers -band [System.Windows.Input.ModifierKeys]::Control) -eq [System.Windows.Input.ModifierKeys]::Control) {
            $e.Handled = $true
            Save-AndApply
        }
    })

    $script:win.Add_Closing({
        param($s, $e)
        $script:autoSaveTimer.Stop()
        if ($null -ne $script:bootTimer) { $script:bootTimer.Stop() }
        if (-not $script:isDirty) { return }
        if ($script:AutoSaveBox.IsChecked) {
            Save-AndApply
            return
        }
        $res = [System.Windows.MessageBox]::Show('You have unsaved changes. Save and update your desktop moodboard before closing?', 'Unsaved Changes', 'YesNoCancel', 'Question')
        if ($res -eq 'Yes') { Save-AndApply }
        elseif ($res -eq 'Cancel') { $e.Cancel = $true }
    })

    # Always restore & bring forward even when launched from a minimized shortcut,
    # and make sure Rainmeter + MyGlassDashboard desktop skin are active!
    $script:bootTicks = 0
    $script:bootTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:bootTimer.Interval = [TimeSpan]::FromMilliseconds(350)
    $script:bootTimer.Add_Tick({
        $script:bootTicks++
        $exe = Find-RainmeterExe
        $rmRunning = [bool](Get-Process -Name 'Rainmeter' -ErrorAction SilentlyContinue)
        if ($script:rainmeterJustStarted) {
            if ($rmRunning -and $script:bootTicks -ge 3) {
                $script:bootTimer.Stop()
                if (-not [string]::IsNullOrEmpty($exe)) {
                    Invoke-RainmeterBang $exe '!ActivateConfig "MyGlassDashboard" "MyGlassDashboard.ini"' 1500
                }
                Set-Status 'Live on desktop' $false $false
            } elseif ($script:bootTicks -ge 15) {
                $script:bootTimer.Stop()
                Set-Status 'Rainmeter not started' $false $true
            }
        } else {
            $script:bootTimer.Stop()
            if ($rmRunning -and -not [string]::IsNullOrEmpty($exe)) {
                Invoke-RainmeterBang $exe '!ActivateConfig "MyGlassDashboard" "MyGlassDashboard.ini"' 1500
                Set-Status 'Live on desktop' $false $false
            } elseif ([string]::IsNullOrEmpty($exe)) {
                Set-Status 'Rainmeter not found' $false $true
            }
        }
    })

    $script:win.Add_ContentRendered({
        $script:win.WindowState = 'Normal'
        $script:win.Topmost = $true
        [void]$script:win.Activate()
        $script:win.Topmost = $false

        if ($UiTest.Length -eq 0) {
            if ($script:rainmeterJustStarted) {
                Set-Status 'Starting Rainmeter...' $true $false
                $script:bootTimer.Interval = [TimeSpan]::FromMilliseconds(350)
            } else {
                $script:bootTimer.Interval = [TimeSpan]::FromMilliseconds(200)
            }
            $script:bootTicks = 0
            $script:bootTimer.Start()
        }
    })

    Update-TodoBadge
    Select-Tab $script:activeTab
    Set-Status 'Live on desktop' $false $false

    # =========================================================
    # AUTOMATED IN-PROCESS WPF UI TEST (-UiTest <iniPath>)
    # =========================================================
    if ($UiTest.Length -gt 0) {
        function Find-Visuals([System.Windows.DependencyObject]$root, [type]$t, $list) {
            $n = [System.Windows.Media.VisualTreeHelper]::GetChildrenCount($root)
            for ($i = 0; $i -lt $n; $i++) {
                $ch = [System.Windows.Media.VisualTreeHelper]::GetChild($root, $i)
                if ($t.IsInstanceOfType($ch)) { [void]$list.Add($ch) }
                Find-Visuals $ch $t $list
            }
        }
        function Assert-NoMojibake {
            $tbs = New-Object System.Collections.ArrayList
            Find-Visuals $script:ContentStack ([System.Windows.Controls.TextBlock]) $tbs
            foreach ($tb in $tbs) {
                if ($tb.Text -match ([string][char]0x00E2 + [string][char]0x20AC)) {
                    throw "Mojibake detected in TextBlock: $($tb.Text)"
                }
            }
        }
        function Click-Btn([System.Windows.Controls.Button]$b) {
            $b.RaiseEvent((New-Object System.Windows.RoutedEventArgs([System.Windows.Controls.Primitives.ButtonBase]::ClickEvent)))
        }

        $script:win.Measure((New-Object System.Windows.Size(870, 650)))
        $script:win.Arrange((New-Object System.Windows.Rect(0, 0, 870, 650)))
        $script:win.UpdateLayout()

        # 1. Check all 6 tab switches via real Button ClickEvent + mojibake scan
        foreach ($tabKey in @('class','todo','projects','quote','wip','photo','todo')) {
            Click-Btn $script:tabMap[$tabKey]
            $script:win.UpdateLayout()
            if ($script:activeTab -ne $tabKey) { throw "Tab switch failed: expected $tabKey, got $($script:activeTab)" }
            Assert-NoMojibake
        }

        # 2. Test + Add button on To Do tab
        $beforeCount = $script:data.Todos.Count
        $script:qaInput.Text = 'UI Test Task'
        $btns = New-Object System.Collections.ArrayList
        Find-Visuals $script:ContentStack ([System.Windows.Controls.Button]) $btns
        $addBtn = $btns | Where-Object { $_.Content -eq '+ Add' } | Select-Object -First 1
        if ($null -eq $addBtn) { throw 'Could not find + Add button.' }
        Click-Btn $addBtn
        $script:win.UpdateLayout()
        if ($script:data.Todos.Count -ne ($beforeCount + 1)) { throw '+ Add button did not add task.' }
        if ($script:data.Todos[$script:data.Todos.Count - 1].Text -ne 'UI Test Task') { throw '+ Add text mismatch.' }

        # 3. Test inline TextBox editing on newly added row
        $tboxes = New-Object System.Collections.ArrayList
        Find-Visuals $script:ContentStack ([System.Windows.Controls.TextBox]) $tboxes
        $lastRowBox = $tboxes | Where-Object { $_.Tag -and $_.Tag.IsTodo -and $_.Tag.Index -eq ($script:data.Todos.Count - 1) } | Select-Object -First 1
        $lastRowBox.Text = 'UI Test Edited'
        if ($script:data.Todos[$script:data.Todos.Count - 1].Text -ne 'UI Test Edited') { throw 'Inline edit failed.' }

        # 4. Test Up button reorder on last task
        $btns = New-Object System.Collections.ArrayList
        Find-Visuals $script:ContentStack ([System.Windows.Controls.Button]) $btns
        $upLast = $btns | Where-Object { $_.Tag -and $_.Tag.Action -eq 'up' -and $_.Tag.Index -eq ($script:data.Todos.Count - 1) } | Select-Object -First 1
        Click-Btn $upLast
        $script:win.UpdateLayout()
        if ($script:data.Todos[$script:data.Todos.Count - 2].Text -ne 'UI Test Edited') { throw 'Move Up button failed.' }

        # 5. Test Down button reorder back
        $btns = New-Object System.Collections.ArrayList
        Find-Visuals $script:ContentStack ([System.Windows.Controls.Button]) $btns
        $dnBtn = $btns | Where-Object { $_.Tag -and $_.Tag.Action -eq 'down' -and $_.Tag.Index -eq ($script:data.Todos.Count - 2) } | Select-Object -First 1
        Click-Btn $dnBtn
        $script:win.UpdateLayout()
        if ($script:data.Todos[$script:data.Todos.Count - 1].Text -ne 'UI Test Edited') { throw 'Move Down button failed.' }

        # 6. Test CheckBox toggle + Clear Checked
        $cbs = New-Object System.Collections.ArrayList
        Find-Visuals $script:ContentStack ([System.Windows.Controls.CheckBox]) $cbs
        $lastCb = $cbs | Where-Object { [int]$_.Tag -eq ($script:data.Todos.Count - 1) } | Select-Object -First 1
        $lastCb.IsChecked = $true
        $script:win.UpdateLayout()
        if (-not $script:data.Todos[$script:data.Todos.Count - 1].Done) { throw 'Checkbox check failed.' }

        $btns = New-Object System.Collections.ArrayList
        Find-Visuals $script:ContentStack ([System.Windows.Controls.Button]) $btns
        $clrBtn = $btns | Where-Object { $_.Content -eq 'Clear Checked' } | Select-Object -First 1
        Click-Btn $clrBtn
        $script:win.UpdateLayout()
        foreach ($it in $script:data.Todos) { if ($it.Done) { throw 'Clear Checked failed.' } }

        # 7. Test Delete button on Class Notes tab
        Click-Btn $script:tabMap['class']
        $script:win.UpdateLayout()
        $cBefore = $script:data.ClassLines.Count
        $script:qaInput.Text = 'Temp Delete Note'
        $btns = New-Object System.Collections.ArrayList
        Find-Visuals $script:ContentStack ([System.Windows.Controls.Button]) $btns
        Click-Btn ($btns | Where-Object { $_.Content -eq '+ Add' } | Select-Object -First 1)
        $script:win.UpdateLayout()
        if ($script:data.ClassLines.Count -ne ($cBefore + 1)) { throw 'ClassNotes add failed.' }
        $btns = New-Object System.Collections.ArrayList
        Find-Visuals $script:ContentStack ([System.Windows.Controls.Button]) $btns
        $delLast = $btns | Where-Object { $_.Tag -and $_.Tag.Action -eq 'del' -and $_.Tag.Index -eq $cBefore } | Select-Object -First 1
        Click-Btn $delLast
        $script:win.UpdateLayout()
        if ($script:data.ClassLines.Count -ne $cBefore) { throw 'Delete button failed.' }

        # 8. Test Polaroid live preview updates
        Click-Btn $script:tabMap['photo']
        $script:win.UpdateLayout()
        $pBoxes = New-Object System.Collections.ArrayList
        Find-Visuals $script:ContentStack ([System.Windows.Controls.TextBox]) $pBoxes
        $capInput = $pBoxes | Where-Object { $_.Tag -and $_.Tag.Field -eq 'PhotoCaption' } | Select-Object -First 1
        $capInput.Text = 'Hello Live Preview'
        if ($script:photoCap.Text -ne 'Hello Live Preview') { throw 'Polaroid live preview failed.' }
        Save-AndApply

        # Verify persisted scratch INI
        $reloaded = Load-MoodboardData $UiTest
        if ($reloaded.PhotoCaption -ne 'Hello Live Preview') { throw 'Persisted PhotoCaption mismatch.' }
        if ($reloaded.Todos.Count -ne $script:data.Todos.Count) { throw 'Persisted Todo count mismatch.' }

        Write-Output 'UITEST PASS'
        exit 0
    }

    [void]$script:win.ShowDialog()
}
finally {
    if ($null -ne $script:mutex) {
        try { $script:mutex.ReleaseMutex() } catch {}
        $script:mutex.Dispose()
    }
}
