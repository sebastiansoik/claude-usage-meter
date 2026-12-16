# Claude Usage Meter - Desktop-Widget fuer die Claude-Nutzung (5-h-Fenster + Woche)
# Start ohne Konsole:  conhost.exe --headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File ClaudeUsageMeter.ps1
param(
    [switch]$Demo,            # Beispieldaten statt API (kein Zugriff auf Anmeldedaten)
    [string]$Snapshot = '',   # Ordner: rendert alle Designs als PNG und beendet sich (impliziert -Demo)
    [string]$SettingsDir = '',# Ordner fuer settings.json (Standard: Skriptordner) - von der EXE gesetzt
    [string]$LaunchPath = ''  # Pfad der EXE - Autostart zeigt dann auf die EXE statt aufs Skript
)
$ErrorActionPreference = 'Stop'
if ($Snapshot) { $Demo = $true }

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms, System.Drawing, System.Net.Http

# ---- nur eine Instanz ----
$mutex = New-Object System.Threading.Mutex($false, 'Local\ClaudeUsageMeter')
if (-not $Snapshot -and -not $mutex.WaitOne(0)) { return }

$ScriptPath   = $MyInvocation.MyCommand.Path
$Dir          = Split-Path -Parent $ScriptPath
$SettingsPath = Join-Path $(if ($SettingsDir) { $SettingsDir } else { $Dir }) 'settings.json'
$CredPath     = Join-Path $env:USERPROFILE '.claude\.credentials.json'
$ProjectsDir  = Join-Path $env:USERPROFILE '.claude\projects'
$StartupLnk   = Join-Path ([Environment]::GetFolderPath('Startup')) 'Claude Usage Meter.lnk'
$UsageUrl     = 'https://api.anthropic.com/api/oauth/usage'
$RefreshSec   = 120

# ---- Designs ----
$Themes = [ordered]@{
    'Clawd'       = @{ Bg='#141414'; Border='#3A3A3A'; Card='#262626'; Text='#F5F5F5'; Sub='#D0D0D0'; Accent='#E07B53'; Track='#4B4458'; Pill='#4B4458'; PillText='#F0F0F0'; Low='#C8E27C'; Mid='#E8714A'; High='#FF4D5E'; TitleFont='Georgia';  BodyFont='Segoe UI';  Radius=18 }
    'Paper'       = @{ Bg='#F3EEE3'; Border='#D9D0BE'; Card='#FFFDF8'; Text='#2A2723'; Sub='#6B655B'; Accent='#C96442'; Track='#E6DFD1'; Pill='#EADFCB'; PillText='#5A4F3F'; Low='#7FA35B'; Mid='#D97757'; High='#C0392B'; TitleFont='Georgia';  BodyFont='Segoe UI';  Radius=18 }
    'Neon'        = @{ Bg='#0D0221'; Border='#FF2E97'; Card='#1B0B3A'; Text='#FFFFFF'; Sub='#B8A9E6'; Accent='#FF2E97'; Track='#2E1A5C'; Pill='#2E1A5C'; PillText='#00F0FF'; Low='#00F0FF'; Mid='#FFB800'; High='#FF2E63'; TitleFont='Segoe UI Black'; BodyFont='Segoe UI'; Radius=14 }
    'Terminal'    = @{ Bg='#000000'; Border='#1F7A3A'; Card='#07140B'; Text='#39FF6A'; Sub='#25B04A'; Accent='#39FF6A'; Track='#0F3319'; Pill='#0F3319'; PillText='#39FF6A'; Low='#39FF6A'; Mid='#E5E510'; High='#FF4040'; TitleFont='Consolas'; BodyFont='Consolas';  Radius=4  }
    'Nord'        = @{ Bg='#2E3440'; Border='#4C566A'; Card='#3B4252'; Text='#ECEFF4'; Sub='#D8DEE9'; Accent='#88C0D0'; Track='#4C566A'; Pill='#4C566A'; PillText='#ECEFF4'; Low='#A3BE8C'; Mid='#EBCB8B'; High='#BF616A'; TitleFont='Segoe UI Semibold'; BodyFont='Segoe UI'; Radius=16 }
    'Midnight'    = @{ Bg='#0B1220'; Border='#24324D'; Card='#141F33'; Text='#E6EDF7'; Sub='#9FB0CC'; Accent='#7AA2F7'; Track='#24324D'; Pill='#24324D'; PillText='#C0CAF5'; Low='#9ECE6A'; Mid='#E0AF68'; High='#F7768E'; TitleFont='Georgia';  BodyFont='Segoe UI';  Radius=18 }
}

# ---- Einstellungen ----
$S = [ordered]@{ Theme='Clawd'; Scale=1.0; Topmost=$true; Opacity=1.0; ClickThrough=$false; Lang='en'; Left=$null; Top=$null }
$firstRun = -not (Test-Path $SettingsPath)
if (-not $firstRun) {
    try {
        $j = Get-Content $SettingsPath -Raw | ConvertFrom-Json
        foreach ($k in @($S.Keys)) { if ($null -ne $j.$k) { $S[$k] = $j.$k } }
    } catch {}
}
if ($S.Theme -eq 'Papier') { $S.Theme = 'Paper' } elseif ($S.Theme -eq 'Mitternacht') { $S.Theme = 'Midnight' }
if (-not $Themes.Contains($S.Theme)) { $S.Theme = 'Clawd' }
if ($S.Lang -ne 'de') { $S.Lang = 'en' }

# ---- Sprachen ----
$Strings = @{
  en = @{
    title='Usage'; cur='Current'; week='Weekly'; loading='* Loading ...'
    rNone='Resets in --'; rNow='Resets now'; rD='Resets in {0}d {1}h'; rH='Resets in {0}h {1}m'; rM='Resets in {0}m'
    tip='Claude: {0} current, {1} weekly'
    eExpired='Login expired - right-click > Sign in'; eNoLogin='Not signed in - right-click > Sign in'
    eSaveTok='Could not save token'; eRate='Rate limited, waiting'; eOffline='Offline'; eAuto='Autostart failed'
    noExe='Claude Code (claude.exe) was not found.'; loginDone='Done - the widget will refresh shortly. You can close this window.'; loginEnter='Press Enter to close'
    tRead='Reading'; tWrite='Writing'; tEdit='Editing'; tCmd='Running command'; tSearch='Searching files'; tWebRead='Reading web page'
    tWeb='Searching the web'; tAgent='Delegating to subagent'; tPlan='Planning'; tSkill='Loading skill'; tTools='Loading tools'
    tBrowser='Using browser'; tPC='Controlling the PC'; tTerm='Using terminal'; tVoice='Speaking'; tHA='Controlling Home Assistant'
    tArt='Publishing artifact'; tApp='Controlling the app'; tUse='Using {0}'
    sAsk='? Waiting for your answer'; sThink='Thinking'; sPrompt='Reading your message'; sWrite='Writing response'
    sDone='Done'; sWait='waiting for you'; sReady='Ready'
    mDesign='Design'; mSize='Size'; mOpac='Opacity'; mTop='Always on top'; mAuto='Start with Windows'; mLang='Language'
    mClick='Click-through (turn off via tray)'; mLogin='Sign in to Claude…'; mRefresh='Refresh now'; mHide='Hide to tray'; mExit='Exit'
    trShow='Show'; trHide='Hide'; trCT='Click-through'; trExit='Exit'; trCTon='Claude Usage Meter (click-through on)'
    Paper='Paper'; Midnight='Midnight'
  }
  de = @{
    title='Nutzung'; cur='Aktuell'; week='Woche'; loading='* Lade ...'
    rNone='Reset in --'; rNow='Reset jetzt'; rD='Reset in {0}d {1}h'; rH='Reset in {0}h {1}m'; rM='Reset in {0}m'
    tip='Claude: {0} aktuell, {1} Woche'
    eExpired='Anmeldung abgelaufen - Rechtsklick > Anmelden'; eNoLogin='Nicht angemeldet - Rechtsklick > Anmelden'
    eSaveTok='Token speichern fehlgeschlagen'; eRate='Rate-Limit, warte'; eOffline='Offline'; eAuto='Autostart fehlgeschlagen'
    noExe='Claude Code (claude.exe) wurde nicht gefunden.'; loginDone='Fertig - das Widget aktualisiert sich gleich. Fenster kann geschlossen werden.'; loginEnter='Enter zum Schliessen'
    tRead='Liest'; tWrite='Schreibt'; tEdit='Bearbeitet'; tCmd='Führt Befehl aus'; tSearch='Durchsucht Dateien'; tWebRead='Liest Webseite'
    tWeb='Sucht im Web'; tAgent='Delegiert an Subagent'; tPlan='Plant'; tSkill='Lädt Skill'; tTools='Lädt Werkzeuge'
    tBrowser='Bedient Browser'; tPC='Bedient den PC'; tTerm='Nutzt Terminal'; tVoice='Spricht'; tHA='Steuert Home Assistant'
    tArt='Veröffentlicht Artefakt'; tApp='Steuert die App'; tUse='Nutzt {0}'
    sAsk='? Wartet auf deine Antwort'; sThink='Denkt nach'; sPrompt='Liest deine Nachricht'; sWrite='Schreibt Antwort'
    sDone='Fertig'; sWait='wartet auf dich'; sReady='Bereit'
    mDesign='Design'; mSize='Größe'; mOpac='Deckkraft'; mTop='Immer im Vordergrund'; mAuto='Mit Windows starten'; mLang='Sprache'
    mClick='Klick-durch (aus über Tray)'; mLogin='Bei Claude anmelden…'; mRefresh='Jetzt aktualisieren'; mHide='Ausblenden (Tray)'; mExit='Beenden'
    trShow='Anzeigen'; trHide='Ausblenden'; trCT='Klick-durch'; trExit='Beenden'; trCTon='Claude Usage Meter (Klick-durch an)'
    Paper='Papier'; Midnight='Mitternacht'
  }
}
function Tr($k) { $v = $Strings[$S.Lang][$k]; if ($null -eq $v) { $v = $Strings.en[$k] }; if ($null -eq $v) { $v = $k }; $v }

function Save-Settings { if ($Demo) { return }; try { $S | ConvertTo-Json | Set-Content -Path $SettingsPath -Encoding UTF8 } catch {} }

# ---- Oberflaeche ----
function CardXaml($n, $label) {
@"
<Border x:Name="Card$n" CornerRadius="10" Padding="11,5,11,8" Margin="0,0,0,8">
  <StackPanel>
    <Grid>
      <TextBlock x:Name="Pct$n" Text="--%" FontSize="27" FontWeight="Bold"/>
      <Border x:Name="Pill$n" CornerRadius="11" Padding="10,1,10,3" HorizontalAlignment="Right" VerticalAlignment="Center">
        <TextBlock x:Name="PillText$n" Text="$label" FontSize="14" FontWeight="SemiBold"/>
      </Border>
    </Grid>
    <Grid Height="12" Margin="0,3,0,5">
      <Grid.ColumnDefinitions><ColumnDefinition x:Name="FillCol$n" Width="0*"/><ColumnDefinition x:Name="RestCol$n" Width="100*"/></Grid.ColumnDefinitions>
      <Border x:Name="TrackBg$n" Grid.ColumnSpan="2" CornerRadius="3"/>
      <Border x:Name="Fill$n" Grid.Column="0" CornerRadius="3"/>
    </Grid>
    <TextBlock x:Name="Reset$n" Text="$(Tr 'rNone')" FontSize="13" FontWeight="SemiBold"/>
  </StackPanel>
</Border>
"@
}

$xaml = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Claude Usage" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ResizeMode="NoResize" SizeToContent="WidthAndHeight" ShowInTaskbar="False" UseLayoutRounding="True">
  <Grid x:Name="Outer">
    <Border x:Name="Root" BorderThickness="2" Padding="14,8,14,10" Margin="12">
      <Border.Effect><DropShadowEffect BlurRadius="16" ShadowDepth="2" Opacity="0.45"/></Border.Effect>
      <Border.LayoutTransform><ScaleTransform x:Name="Scale" ScaleX="1" ScaleY="1"/></Border.LayoutTransform>
      <StackPanel Width="272">
        <Grid Margin="0,0,0,6">
          <Canvas x:Name="Mascot" Width="39" Height="15" HorizontalAlignment="Left" VerticalAlignment="Center">
            <Canvas.RenderTransform><TranslateTransform x:Name="Hop"/></Canvas.RenderTransform>
          </Canvas>
          <TextBlock x:Name="Title" Text="$(Tr 'title')" FontSize="30" HorizontalAlignment="Center" VerticalAlignment="Center"/>
          <Canvas x:Name="Battery" Width="27" Height="14" HorizontalAlignment="Right" VerticalAlignment="Center">
            <Rectangle x:Name="BatOutline" Width="23" Height="14" RadiusX="3" RadiusY="3" StrokeThickness="2"/>
            <Rectangle x:Name="BatNub" Canvas.Left="24" Canvas.Top="4" Width="3" Height="6" RadiusX="1" RadiusY="1"/>
            <Rectangle x:Name="BatFill" Canvas.Left="4" Canvas.Top="4" Width="15" Height="6"/>
          </Canvas>
        </Grid>
        $(CardXaml 1 (Tr 'cur'))
        $(CardXaml 2 (Tr 'week'))
        <TextBlock x:Name="Status" Text="$(Tr 'loading')" HorizontalAlignment="Center" FontSize="14" FontWeight="SemiBold" Margin="0,0,0,0"/>
      </StackPanel>
    </Border>
  </Grid>
</Window>
"@

$win = [Windows.Markup.XamlReader]::Parse($xaml)
$UI = @{}
foreach ($n in 'Outer','Root','Scale','Mascot','Hop','Title','Battery','BatOutline','BatNub','BatFill','Status') { $UI[$n] = $win.FindName($n) }
foreach ($i in 1,2) { foreach ($n in 'Card','Pct','Pill','PillText','FillCol','RestCol','TrackBg','Fill','Reset') { $UI["$n$i"] = $win.FindName("$n$i") } }

# Pixel-Maskottchen
$MascotMap = @(
    '..XXXXXXXXX..',
    '..XX.XXX.XX..',
    'XXXXXXXXXXXXX',
    '..XXXXXXXXX..',
    '..X.X...X.X..'
)
$MascotPx = New-Object System.Collections.ArrayList
for ($y = 0; $y -lt $MascotMap.Count; $y++) {
    for ($x = 0; $x -lt $MascotMap[$y].Length; $x++) {
        if ($MascotMap[$y][$x] -eq 'X') {
            $r = New-Object System.Windows.Shapes.Rectangle
            $r.Width = 3; $r.Height = 3
            [System.Windows.Controls.Canvas]::SetLeft($r, $x * 3); [System.Windows.Controls.Canvas]::SetTop($r, $y * 3)
            [void]$UI.Mascot.Children.Add($r); [void]$MascotPx.Add($r)
        }
    }
}

$bc = New-Object System.Windows.Media.BrushConverter
function B($hex) { $b = $bc.ConvertFromString($hex); $b.Freeze(); $b }

# ---- Zustand ----
$script:T          = $Themes[$S.Theme]
$script:rows       = @{ 1 = @{ Pct = $null; Reset = $null }; 2 = @{ Pct = $null; Reset = $null } }
$script:err        = $null
$script:lastOk     = $null
$script:pending    = $null
$script:nextFetch  = Get-Date
$script:active     = $false
$script:candidates = @()
$script:tick       = 0
$Spin  = @([char]0x00B7, [char]0x2722, [char]0x2733, [char]0x2736, [char]0x273B, [char]0x273D, [char]0x273B, [char]0x2736, [char]0x2733, [char]0x2722)

function Level-Brush($p) {
    if ($null -eq $p) { return (B $script:T.Track) }
    if ($p -ge 80) { B $script:T.High } elseif ($p -ge 50) { B $script:T.Mid } else { B $script:T.Low }
}

function Apply-Theme($name) {
    $S.Theme = $name; $script:T = $Themes[$name]; $t = $script:T
    $UI.Root.Background = B $t.Bg; $UI.Root.BorderBrush = B $t.Border
    $UI.Root.CornerRadius = New-Object System.Windows.CornerRadius($t.Radius)
    $win.FontFamily = New-Object System.Windows.Media.FontFamily($t.BodyFont)
    $UI.Title.FontFamily = New-Object System.Windows.Media.FontFamily($t.TitleFont)
    $UI.Title.Foreground = B $t.Text
    foreach ($i in 1,2) {
        $UI["Card$i"].Background = B $t.Card
        $UI["Card$i"].CornerRadius = New-Object System.Windows.CornerRadius([Math]::Max(3, $t.Radius - 8))
        $UI["Pct$i"].Foreground = B $t.Text
        $UI["Pill$i"].Background = B $t.Pill
        $UI["PillText$i"].Foreground = B $t.PillText
        $UI["TrackBg$i"].Background = B $t.Track
        $UI["Reset$i"].Foreground = B $t.Sub
    }
    foreach ($r in $MascotPx) { $r.Fill = B $t.Accent }
    $UI.BatOutline.Stroke = B $t.Text; $UI.BatNub.Fill = B $t.Text
    Update-View
}

function Format-Left($resetAt) {
    if ($null -eq $resetAt) { return (Tr 'rNone') }
    $d = $resetAt - [DateTimeOffset]::Now
    if ($d.TotalSeconds -le 0) { return (Tr 'rNow') }
    if ($d.TotalDays -ge 1)  { return ((Tr 'rD') -f [int][Math]::Floor($d.TotalDays), $d.Hours) }
    if ($d.TotalHours -ge 1) { return ((Tr 'rH') -f [int][Math]::Floor($d.TotalHours), $d.Minutes) }
    return ((Tr 'rM') -f [Math]::Max(1, [int][Math]::Ceiling($d.TotalMinutes)))
}

function Update-View {
    foreach ($i in 1,2) {
        $p = $script:rows[$i].Pct
        if ($null -eq $p) { $UI["Pct$i"].Text = '--%'; $v = 0 }
        else { $v = [Math]::Min(100, [Math]::Max(0, [double]$p)); $UI["Pct$i"].Text = ('{0}%' -f [int][Math]::Round($p)) }
        $UI["FillCol$i"].Width = New-Object System.Windows.GridLength($v, 'Star')
        $UI["RestCol$i"].Width = New-Object System.Windows.GridLength((100 - $v), 'Star')
        $UI["Fill$i"].Background = Level-Brush $p
        $UI["Reset$i"].Text = Format-Left $script:rows[$i].Reset
    }
    # Batterie = Rest im aktuellen 5-h-Fenster
    $p1 = $script:rows[1].Pct
    $rest = if ($null -eq $p1) { 100 } else { 100 - [Math]::Min(100, [Math]::Max(0, [double]$p1)) }
    $UI.BatFill.Width = [Math]::Max(1, 15 * $rest / 100)
    $UI.BatFill.Fill = if ($rest -le 20) { B $script:T.High } else { B $script:T.Text }
    if ($tray) {
        $tip = (Tr 'tip') -f $UI.Pct1.Text, $UI.Pct2.Text
        $tray.Text = $tip.Substring(0, [Math]::Min(63, $tip.Length))
    }
}

function Set-Row($i, $o) {
    if ($null -eq $o) { $script:rows[$i] = @{ Pct = $null; Reset = $null }; return }
    $reset = $null
    if ($o.resets_at) { try { $reset = [DateTimeOffset]::Parse([string]$o.resets_at, [Globalization.CultureInfo]::InvariantCulture) } catch {} }
    $script:rows[$i] = @{ Pct = [double]$o.utilization; Reset = $reset }
}

# ---- Datenabruf (asynchron) ----
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$http = New-Object System.Net.Http.HttpClient
$http.Timeout = [TimeSpan]::FromSeconds(20)

$TokenUrl  = 'https://console.anthropic.com/v1/oauth/token'
$ClientId  = '9d1c250a-e61b-44d9-88ed-5944d1962f5e'   # oeffentliche Client-ID von Claude Code
$script:credFile = $null; $script:cred = $null; $script:pendingKind = ''; $script:refreshTried = $false

function Load-Cred {
    $script:credFile = $null; $script:cred = $null
    $paths = @()
    if ($env:CLAUDE_CONFIG_DIR) { $paths += (Join-Path $env:CLAUDE_CONFIG_DIR '.credentials.json') }
    $paths += $CredPath
    foreach ($p in $paths) {
        try {
            if (Test-Path $p) {
                $c = Get-Content $p -Raw | ConvertFrom-Json
                if ($c.claudeAiOauth.accessToken) { $script:credFile = $p; $script:cred = $c; return }
            }
        } catch {}
    }
}

function NowMs { [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() }

function Start-Refresh {
    $script:refreshTried = $true
    $rt = $script:cred.claudeAiOauth.refreshToken
    if (-not $rt) { $script:err = (Tr 'eExpired'); return }
    $body = @{ grant_type = 'refresh_token'; refresh_token = $rt; client_id = $ClientId } | ConvertTo-Json -Compress
    $req = New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::Post, $TokenUrl)
    $req.Content = New-Object System.Net.Http.StringContent($body, [Text.Encoding]::UTF8, 'application/json')
    [void]$req.Headers.TryAddWithoutValidation('User-Agent', 'claude-usage-meter/1.0')
    $script:pendingKind = 'refresh'
    $script:pending = $http.SendAsync($req)
}

function Start-Usage($tok) {
    $req = New-Object System.Net.Http.HttpRequestMessage([System.Net.Http.HttpMethod]::Get, $UsageUrl)
    $req.Headers.Authorization = New-Object System.Net.Http.Headers.AuthenticationHeaderValue('Bearer', $tok)
    [void]$req.Headers.TryAddWithoutValidation('anthropic-beta', 'oauth-2025-04-20')
    [void]$req.Headers.TryAddWithoutValidation('User-Agent', 'claude-usage-meter/1.0')
    $script:pendingKind = 'usage'
    $script:pending = $http.SendAsync($req)
}

function Start-Fetch {
    if ($script:pending) { return }
    $script:refreshTried = $false
    Load-Cred
    if ($script:cred) {
        $o = $script:cred.claudeAiOauth
        if ($o.expiresAt -and ([int64]$o.expiresAt -lt (NowMs) + 60000) -and $o.refreshToken) { Start-Refresh; return }
        Start-Usage $o.accessToken; return
    }
    if ($env:CLAUDE_CODE_OAUTH_TOKEN) { Start-Usage $env:CLAUDE_CODE_OAUTH_TOKEN; return }
    $script:err = (Tr 'eNoLogin')
}

function Save-Refreshed($j) {
    $o = $script:cred.claudeAiOauth
    $o.accessToken = $j.access_token
    if ($j.refresh_token) { $o.refreshToken = $j.refresh_token }
    if ($j.expires_in) { $o.expiresAt = [int64]((NowMs) + [int64]$j.expires_in * 1000) }
    $json = $script:cred | ConvertTo-Json -Depth 10 -Compress
    $tmp = $script:credFile + '.tmp'
    [IO.File]::WriteAllText($tmp, $json, (New-Object Text.UTF8Encoding($false)))
    Move-Item -Force $tmp $script:credFile
}

function Check-Pending {
    $t = $script:pending
    if (-not $t -or -not $t.IsCompleted) { return }
    $script:pending = $null
    if ($t.IsFaulted -or $t.IsCanceled) { $script:err = (Tr 'eOffline'); return }
    $resp = $t.Result
    $code = [int]$resp.StatusCode
    $text = $resp.Content.ReadAsStringAsync().Result
    if ($script:pendingKind -eq 'refresh') {
        if ($code -eq 200) {
            try { Save-Refreshed ($text | ConvertFrom-Json) } catch { $script:err = (Tr 'eSaveTok'); return }
            Start-Usage $script:cred.claudeAiOauth.accessToken
        } else { $script:err = (Tr 'eExpired') }
        return
    }
    if ($code -eq 200) {
        $d = $text | ConvertFrom-Json
        Set-Row 1 $d.five_hour
        Set-Row 2 $d.seven_day
        $script:err = $null; $script:lastOk = Get-Date
        Update-View
    } elseif ($code -eq 401) {
        if ($script:cred -and -not $script:refreshTried) { Start-Refresh }
        else { $script:err = (Tr 'eExpired') }
    } elseif ($code -eq 429) { $script:err = (Tr 'eRate'); $script:nextFetch = (Get-Date).AddMinutes(5)
    } else { $script:err = "HTTP $code" }
}

# ---- Anmelden: claude auth login (PATH oder das Claude Code der Desktop-App) ----
function Find-ClaudeExe {
    $c = Get-Command claude -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    $base = Join-Path $env:LOCALAPPDATA 'Claude-Data'
    if (Test-Path $base) {
        $f = Get-ChildItem -Path $base -Filter claude.exe -Recurse -Depth 5 -ErrorAction SilentlyContinue |
             Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($f) { return $f.FullName }
    }
    return $null
}
function Start-Login {
    $exe = Find-ClaudeExe
    if (-not $exe) { [System.Windows.MessageBox]::Show((Tr 'noExe'), 'Claude Usage Meter') | Out-Null; return }
    $cmd = "& '$exe' auth login; Write-Host ''; Write-Host '$(Tr 'loginDone')'; Read-Host '$(Tr 'loginEnter')'"
    Start-Process powershell.exe -ArgumentList @('-NoProfile', '-Command', $cmd)
    $script:loginWatch = (Get-Date).AddMinutes(5)
}
$script:loginWatch = $null

# ---- Claude-Code-Aktivitaet (Session-Dateien) ----
function Rescan-Sessions {
    $cut = (Get-Date).AddHours(-6); $list = New-Object System.Collections.ArrayList
    try {
        if (Test-Path $ProjectsDir) {
            foreach ($f in [IO.Directory]::EnumerateFiles($ProjectsDir, '*.jsonl', [IO.SearchOption]::AllDirectories)) {
                if ([IO.File]::GetLastWriteTime($f) -gt $cut) { [void]$list.Add($f) }
            }
        }
    } catch {}
    $script:candidates = $list
    $script:lastRescan = Get-Date
}
# Letzten Gespraechs-Eintrag (assistant/user) aus dem Dateiende lesen und in einen Zustand uebersetzen
function Read-SessionState($file) {
    $text = $null
    try {
        $fs = New-Object IO.FileStream($file, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
        try {
            $len = [Math]::Min($fs.Length, 393216)
            $null = $fs.Seek(-$len, [IO.SeekOrigin]::End)
            $buf = New-Object byte[] $len
            $read = 0; while ($read -lt $len) { $n = $fs.Read($buf, $read, $len - $read); if ($n -le 0) { break }; $read += $n }
            $text = [Text.Encoding]::UTF8.GetString($buf, 0, $read)
        } finally { $fs.Dispose() }
    } catch { return $null }
    $lines = $text.Split("`n")
    for ($i = $lines.Count - 1; $i -ge 1; $i--) {          # Zeile 0 ist evtl. abgeschnitten
        $l = $lines[$i]
        if ($l.Length -lt 20 -or $l.Length -gt 200000) { continue }
        if ($l.StartsWith('{"type":"api-request')) { continue }
        if ($l -notmatch '"type":"(assistant|user)"') { continue }
        try { $j = $l | ConvertFrom-Json } catch { continue }
        if ($j.type -ne 'assistant' -and $j.type -ne 'user') { continue }
        if ($j.isMeta) { continue }
        $c = $j.message.content
        if ($j.type -eq 'assistant') {
            $b = @($c)[-1]
            switch ($b.type) {
                'tool_use' { return @{ Kind = 'tool'; Name = [string]$b.name; Input = $b.input } }
                'thinking' { return @{ Kind = 'think' } }
                'text'     { if ($j.message.stop_reason -eq 'end_turn') { return @{ Kind = 'done' } } else { return @{ Kind = 'write' } } }
                default    { return @{ Kind = 'think' } }
            }
        } else {
            if ($c -is [string]) { $s0 = $c } else { $s0 = (@($c) | Where-Object { $_.type -eq 'text' } | ForEach-Object { $_.text }) -join ' ' }
            if (@($c) | Where-Object { $_.type -eq 'tool_result' }) { return @{ Kind = 'result' } }
            if ($s0 -match 'Request interrupted') { return @{ Kind = 'done' } }
            return @{ Kind = 'prompt' }
        }
    }
    return $null
}

function Tool-Label($name, $inp) {
    $leaf = ''
    try { if ($inp.file_path) { $leaf = [IO.Path]::GetFileName([string]$inp.file_path) } elseif ($inp.path) { $leaf = [IO.Path]::GetFileName([string]$inp.path) } } catch {}
    if ($leaf.Length -gt 22) { $leaf = $leaf.Substring(0, 21) + [char]0x2026 }
    $withFile = { param($t) if ($leaf) { "$t $leaf" } else { $t } }
    switch -Regex ($name) {
        '^(Read|NotebookRead)$'          { return (& $withFile (Tr 'tRead')) }
        '^Write$'                        { return (& $withFile (Tr 'tWrite')) }
        '^(Edit|MultiEdit|NotebookEdit)$'{ return (& $withFile (Tr 'tEdit')) }
        '^(Bash|PowerShell)$'            { return (Tr 'tCmd') }
        '^(Grep|Glob)$'                  { return (Tr 'tSearch') }
        '^WebFetch$'                     { return (Tr 'tWebRead') }
        '^WebSearch$'                    { return (Tr 'tWeb') }
        '^(Agent|Task)$'                 { return (Tr 'tAgent') }
        '^(TodoWrite|mcp__ccd_turn__update_plan|EnterPlanMode)$' { return (Tr 'tPlan') }
        '^Skill$'                        { return (Tr 'tSkill') }
        '^ToolSearch$'                   { return (Tr 'tTools') }
        'Claude_Browser|claude-in-chrome'{ return (Tr 'tBrowser') }
        'computer-use|Windows-MCP'       { return (Tr 'tPC') }
        'terminal__'                     { return (Tr 'tTerm') }
        '^mcp__voice'                    { return (Tr 'tVoice') }
        'homeassistant'                  { return (Tr 'tHA') }
        'claude-artifacts'               { return (Tr 'tArt') }
        '^mcp__ccd_'                     { return (Tr 'tApp') }
        '^mcp__([^_]+(?:_[^_]+)*)__'     { return ((Tr 'tUse') -f $Matches[1]) }
        default                          { return ((Tr 'tUse') -f $name) }
    }
}

$script:sess = $null; $script:sessFile = $null; $script:sessMTime = [datetime]::MinValue; $script:lastRescan = Get-Date

function Check-Activity {
    # neue Sitzungen schnell finden: Projektordner mit neuer Aenderung -> neu einlesen
    try {
        foreach ($d in [IO.Directory]::EnumerateDirectories($ProjectsDir)) {
            if ([IO.Directory]::GetLastWriteTime($d) -gt $script:lastRescan) { Rescan-Sessions; break }
        }
    } catch {}
    $best = $null; $bt = [datetime]::MinValue
    foreach ($f in $script:candidates) {
        try { $t = [IO.File]::GetLastWriteTime($f); if ($t -gt $bt) { $bt = $t; $best = $f } } catch {}
    }
    if (-not $best) { $script:sess = $null; return }
    if ($best -ne $script:sessFile -or $bt -ne $script:sessMTime) {
        $st = Read-SessionState $best
        if ($st) { $script:sess = $st }
        $script:sessFile = $best; $script:sessMTime = $bt
    }
}

function Format-Age($sec) { if ($sec -ge 3600) { '{0}h{1:00}' -f [int][Math]::Floor($sec / 3600), [int](($sec % 3600) / 60) } else { '{0}:{1:00}' -f [int][Math]::Floor($sec / 60), [int]($sec % 60) } }

function Update-Status {
    $age = ((Get-Date) - $script:sessMTime).TotalSeconds
    $st = $script:sess
    $txt = $null; $col = $script:T.Accent; $anim = $true
    if ($st) {
        switch ($st.Kind) {
            'tool' {
                if ($st.Name -match '^(AskUserQuestion|ExitPlanMode)$') { $txt = (Tr 'sAsk'); $col = $script:T.Mid; $anim = $false }
                elseif ($age -lt 600) {
                    $txt = (Tool-Label $st.Name $st.Input) + [char]0x2026
                    if ($age -ge 20) { $txt += '  ' + (Format-Age $age) }   # laeuft lange oder wartet auf Freigabe
                }
            }
            'think'  { if ($age -lt 120) { $txt = (Tr 'sThink') + [char]0x2026 } }
            'result' { if ($age -lt 120) { $txt = (Tr 'sThink') + [char]0x2026 } }
            'prompt' { if ($age -lt 120) { $txt = (Tr 'sPrompt') + [char]0x2026 } }
            'write'  { if ($age -lt 120) { $txt = (Tr 'sWrite') + [char]0x2026 } }
            'done'   { if ($age -lt 1800) { $txt = [string][char]0x2713 + ' ' + (Tr 'sDone') + ' ' + [char]0x00B7 + ' ' + (Tr 'sWait'); $col = $script:T.Low; $anim = $false } }
        }
    }
    $script:active = [bool]($txt -and $anim)
    if ($txt -and -not ($script:err -and -not $anim -and $st.Kind -eq 'done')) {
        if ($anim) { $txt = [string]$Spin[$script:tick % $Spin.Count] + ' ' + $txt }
        $UI.Status.Text = $txt
        $UI.Status.Foreground = B $col
        $UI.Hop.Y = if ($anim -and (($script:tick % 4) -ge 2)) { -2 } else { 0 }
    } else {
        $UI.Hop.Y = 0
        if ($script:err) {
            $UI.Status.Text = '! ' + $script:err
            $UI.Status.Foreground = B $script:T.High
        } else {
            $txt = [string][char]0x00B7 + ' ' + (Tr 'sReady')
            if ($script:lastOk) { $txt += '  ' + $script:lastOk.ToString('HH:mm') }
            $UI.Status.Text = $txt
            $UI.Status.Foreground = B $script:T.Sub
        }
    }
}

function On-Tick {
    $script:tick++
    Check-Pending
    if ($script:loginWatch -and $script:err -and ($script:tick % 15 -eq 0)) {
        if ((Get-Date) -lt $script:loginWatch) { $script:nextFetch = Get-Date } else { $script:loginWatch = $null }
    }
    if (-not $Demo -and (Get-Date) -ge $script:nextFetch) { $script:nextFetch = (Get-Date).AddSeconds($RefreshSec); Start-Fetch }
    if ($script:tick % 5 -eq 1)   { Check-Activity }
    if ($script:tick % 10 -eq 1)  { Update-View }
    if ($script:tick % 150 -eq 1) { Rescan-Sessions }
    Update-Status
}

# ---- Autostart ----
function Test-Autostart { Test-Path $StartupLnk }
function Set-Autostart([bool]$on) {
    if ($on) {
        $ws = New-Object -ComObject WScript.Shell
        $l = $ws.CreateShortcut($StartupLnk)
        if ($LaunchPath) {
            $l.TargetPath = $LaunchPath; $l.Arguments = ''
            $l.WorkingDirectory = Split-Path -Parent $LaunchPath
        } else {
            $l.TargetPath = Join-Path $env:WINDIR 'System32\conhost.exe'
            $l.Arguments = "--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$ScriptPath`""
            $l.WorkingDirectory = $Dir
        }
        $l.Description = 'Claude Usage Meter'
        $l.Save()
    } else { Remove-Item $StartupLnk -ErrorAction SilentlyContinue }
}

# ---- Fenster-Funktionen ----
function Apply-Window {
    $win.Topmost = [bool]$S.Topmost
    $win.Opacity = [double]$S.Opacity
    $UI.Scale.ScaleX = [double]$S.Scale; $UI.Scale.ScaleY = [double]$S.Scale
}
# ---- Klick-durch (WS_EX_TRANSPARENT): Mausklicks gehen durch das Widget hindurch ----
Add-Type -Namespace CUM -Name Win -MemberDefinition @"
[DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
[DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
"@
function Set-ClickThrough([bool]$on) {
    $S.ClickThrough = $on
    $h = (New-Object System.Windows.Interop.WindowInteropHelper($win)).Handle
    if ($h -ne [IntPtr]::Zero) {
        $ex = [CUM.Win]::GetWindowLong($h, -20)
        if ($on) { $ex = $ex -bor 0x20 -bor 0x80000 } else { $ex = $ex -band (-bnot 0x20) }
        [void][CUM.Win]::SetWindowLong($h, -20, $ex)
    }
    if ($script:trayCT) { $script:trayCT.Checked = $on }
    if ($tray) { $tray.Text = if ($on) { (Tr 'trCTon') } else { 'Claude Usage Meter' } }
}
function Show-Widget { $win.Show(); $win.Activate() | Out-Null; if ($S.Topmost) { $win.Topmost = $false; $win.Topmost = $true } }

function Set-Language($lg) {
    $S.Lang = $lg
    $UI.Title.Text = Tr 'title'
    $UI.PillText1.Text = Tr 'cur'; $UI.PillText2.Text = Tr 'week'
    Update-View; Update-Status; Save-Settings
}

# ---- Kontextmenue ----
function New-MI($header) { $m = New-Object System.Windows.Controls.MenuItem; $m.Header = $header; $m }
$menu = New-Object System.Windows.Controls.ContextMenu

$miDesign = New-MI 'Design'
foreach ($n in $Themes.Keys) {
    $m = New-MI $n; $m.Tag = $n; $m.IsCheckable = $true
    $m.add_Click({ param($snd, $ev) Apply-Theme $snd.Tag; Save-Settings })
    [void]$miDesign.Items.Add($m)
}
$miSize = New-MI 'Size'
foreach ($v in 0.75, 1.0, 1.25, 1.5, 2.0) {
    $m = New-MI ('{0} %' -f [int]($v * 100)); $m.Tag = $v; $m.IsCheckable = $true
    $m.add_Click({ param($snd, $ev) $S.Scale = [double]$snd.Tag; Apply-Window; Save-Settings })
    [void]$miSize.Items.Add($m)
}
$miOpac = New-MI 'Opacity'
foreach ($v in 1.0, 0.9, 0.75, 0.6) {
    $m = New-MI ('{0} %' -f [int]($v * 100)); $m.Tag = $v; $m.IsCheckable = $true
    $m.add_Click({ param($snd, $ev) $S.Opacity = [double]$snd.Tag; Apply-Window; Save-Settings })
    [void]$miOpac.Items.Add($m)
}
$miTop = New-MI 'Always on top'; $miTop.IsCheckable = $true
$miTop.add_Click({ $S.Topmost = $miTop.IsChecked; Apply-Window; Save-Settings })
$miAuto = New-MI 'Start with Windows'; $miAuto.IsCheckable = $true
$miAuto.add_Click({ try { Set-Autostart $miAuto.IsChecked } catch { $script:err = (Tr 'eAuto') } })
$miLogin = New-MI 'Sign in to Claude…'
$miLogin.add_Click({ Start-Login })
$miRefresh = New-MI 'Refresh now'
$miRefresh.add_Click({ if (-not $Demo) { $script:nextFetch = Get-Date } })
$miClick = New-MI 'Click-through (turn off via tray)'
$miClick.add_Click({ Set-ClickThrough $true; Save-Settings })
$miHide = New-MI 'Hide to tray'
$miHide.add_Click({ $win.Hide() })
$miLang = New-MI 'Language'
foreach ($lg in @(@('de', 'Deutsch'), @('en', 'English'))) {
    $m = New-MI $lg[1]; $m.Tag = $lg[0]; $m.IsCheckable = $true
    $m.add_Click({ param($snd, $ev) Set-Language $snd.Tag })
    [void]$miLang.Items.Add($m)
}
$miExit = New-MI 'Exit'
$miExit.add_Click({ $win.Close() })

foreach ($x in $miDesign, $miSize, $miOpac, $miLang, (New-Object System.Windows.Controls.Separator), $miTop, $miAuto, (New-Object System.Windows.Controls.Separator), $miClick, $miLogin, $miRefresh, $miHide, $miExit) { [void]$menu.Items.Add($x) }
$menu.add_Opened({
    $miDesign.Header = Tr 'mDesign'; $miSize.Header = Tr 'mSize'; $miOpac.Header = Tr 'mOpac'; $miLang.Header = Tr 'mLang'
    $miTop.Header = Tr 'mTop'; $miAuto.Header = Tr 'mAuto'; $miClick.Header = Tr 'mClick'; $miLogin.Header = Tr 'mLogin'
    $miRefresh.Header = Tr 'mRefresh'; $miHide.Header = Tr 'mHide'; $miExit.Header = Tr 'mExit'
    foreach ($m in $miDesign.Items) { $m.Header = Tr $m.Tag }
    foreach ($m in $miLang.Items)   { $m.IsChecked = ($m.Tag -eq $S.Lang) }
    foreach ($m in $miDesign.Items) { $m.IsChecked = ($m.Tag -eq $S.Theme) }
    foreach ($m in $miSize.Items)   { $m.IsChecked = ([double]$m.Tag -eq [double]$S.Scale) }
    foreach ($m in $miOpac.Items)   { $m.IsChecked = ([double]$m.Tag -eq [double]$S.Opacity) }
    $miTop.IsChecked = [bool]$S.Topmost
    $miAuto.IsChecked = Test-Autostart
})
$UI.Root.ContextMenu = $menu

# Ziehen zum Verschieben (eigene Logik statt DragMove: DragMove startet eine verschachtelte
# Nachrichtenschleife, in der der Timer PowerShell erneut betritt -> Absturz), Doppelklick = aktualisieren
$script:drag = $null
$script:dpiK = 1.0
function End-Drag {
    if (-not $script:drag) { return }
    $script:drag = $null
    $S.Left = [int]$win.Left; $S.Top = [int]$win.Top; Save-Settings
}
$UI.Root.add_MouseLeftButtonDown({
    param($snd, $e)
    if ($e.ClickCount -ge 2) { if (-not $Demo) { $script:nextFetch = Get-Date }; return }
    $p = [System.Windows.Forms.Cursor]::Position
    $script:drag = @{ X = $p.X; Y = $p.Y; L = $win.Left; T = $win.Top }
    [void]$UI.Root.CaptureMouse()
    $e.Handled = $true
})
$UI.Root.add_MouseMove({
    if (-not $script:drag) { return }
    $p = [System.Windows.Forms.Cursor]::Position
    $win.Left = $script:drag.L + ($p.X - $script:drag.X) * $script:dpiK
    $win.Top  = $script:drag.T + ($p.Y - $script:drag.Y) * $script:dpiK
})
$UI.Root.add_MouseLeftButtonUp({ if ($script:drag) { $UI.Root.ReleaseMouseCapture(); End-Drag } })
$UI.Root.add_LostMouseCapture({ End-Drag })

# ---- Tray-Symbol ----
$tray = $null
if (-not $Snapshot) {
    $bmp = New-Object System.Drawing.Bitmap 16, 16
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.Clear([System.Drawing.Color]::Transparent)
    $br = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(224, 123, 83))
    $g.FillRectangle($br, 3, 3, 10, 7); $g.FillRectangle($br, 0, 6, 16, 2)
    $g.FillRectangle($br, 4, 10, 2, 3); $g.FillRectangle($br, 10, 10, 2, 3)
    $bk = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::Black)
    $g.FillRectangle($bk, 5, 5, 2, 2); $g.FillRectangle($bk, 9, 5, 2, 2)
    $g.Dispose()
    $tray = New-Object System.Windows.Forms.NotifyIcon
    $tray.Icon = [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
    $tray.Text = 'Claude Usage Meter'
    $cms = New-Object System.Windows.Forms.ContextMenuStrip
    [void]$cms.Items.Add('Show', $null, { Show-Widget })
    [void]$cms.Items.Add('Hide', $null, { $win.Hide() })
    $script:trayCT = New-Object System.Windows.Forms.ToolStripMenuItem 'Click-through'
    $script:trayCT.CheckOnClick = $true
    $script:trayCT.add_Click({ Set-ClickThrough $script:trayCT.Checked; Save-Settings })
    [void]$cms.Items.Add($script:trayCT)
    [void]$cms.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))
    [void]$cms.Items.Add('Exit', $null, { $win.Close() })
    $cms.add_Opening({
        $cms.Items[0].Text = Tr 'trShow'; $cms.Items[1].Text = Tr 'trHide'
        $script:trayCT.Text = Tr 'trCT'; $cms.Items[4].Text = Tr 'trExit'
    })
    $tray.ContextMenuStrip = $cms
    $tray.add_MouseClick({ param($snd, $ev) if ($ev.Button -eq [System.Windows.Forms.MouseButtons]::Left) { if ($win.IsVisible) { $win.Hide() } else { Show-Widget } } })
    $tray.Visible = $true
}

# ---- Start ----
if ($Demo) {
    $script:rows[1] = @{ Pct = 50; Reset = [DateTimeOffset]::Now.AddMinutes(82).AddSeconds(30) }
    $script:rows[2] = @{ Pct = 11; Reset = [DateTimeOffset]::Now.AddDays(6).AddHours(8).AddMinutes(1) }
    $script:lastOk = Get-Date
}
Apply-Theme $S.Theme
Apply-Window

$win.add_Loaded({
    if ($S.ClickThrough -and -not $Snapshot) { Set-ClickThrough $true }
    try { $script:dpiK = [System.Windows.PresentationSource]::FromVisual($win).CompositionTarget.TransformFromDevice.M11 } catch {}
    $va = [System.Windows.SystemParameters]
    $ok = $false
    if ($null -ne $S.Left -and $null -ne $S.Top) {
        $ok = ($S.Left -ge $va::VirtualScreenLeft - 50) -and ($S.Left -lt $va::VirtualScreenLeft + $va::VirtualScreenWidth - 50) -and
              ($S.Top -ge $va::VirtualScreenTop - 50) -and ($S.Top -lt $va::VirtualScreenTop + $va::VirtualScreenHeight - 50)
    }
    if ($ok) { $win.Left = $S.Left; $win.Top = $S.Top }
    else { $wa = $va::WorkArea; $win.Left = $wa.Right - $win.ActualWidth - 10; $win.Top = $wa.Top + 10 }
})

if ($Snapshot) {
    $win.add_ContentRendered({
        if (-not (Test-Path $Snapshot)) { New-Item -ItemType Directory -Path $Snapshot | Out-Null }
        $script:active = $false
        foreach ($n in $Themes.Keys) {
            Apply-Theme $n
            $script:tick = 3; Update-Status
            $script:sess = $null; $script:sessMTime = Get-Date
            if ($n -eq 'Clawd') { $script:sess = @{ Kind = 'tool'; Name = 'Edit'; Input = @{ file_path = 'C:\x\ClaudeUsageMeter.ps1' } }; $script:tick = 4; Update-Status; $UI.Hop.Y = 0 }
            if ($n -eq 'Paper') { $script:sess = @{ Kind = 'done' }; Update-Status }
            $win.UpdateLayout()
            $el = $UI.Outer
            $sc = 2.0
            $rtb = [System.Windows.Media.Imaging.RenderTargetBitmap]::new([int]($el.ActualWidth * $sc), [int]($el.ActualHeight * $sc), 96 * $sc, 96 * $sc, [System.Windows.Media.PixelFormats]::Pbgra32)
            $rtb.Render($el)
            $enc = New-Object System.Windows.Media.Imaging.PngBitmapEncoder
            $enc.Frames.Add([System.Windows.Media.Imaging.BitmapFrame]::Create($rtb))
            $fs = [IO.File]::Create((Join-Path $Snapshot "$n.png")); $enc.Save($fs); $fs.Close()
            $script:active = $false
        }
        $win.Close()
    })
} else {
    if ($firstRun -and -not $Demo) { try { Set-Autostart $true } catch {}; Save-Settings }
    elseif ($LaunchPath -and -not $Demo -and (Test-Autostart)) { try { Set-Autostart $true } catch {} }  # Autostart auf die EXE umbiegen
    $timer = New-Object System.Windows.Threading.DispatcherTimer
    $timer.Interval = [TimeSpan]::FromMilliseconds(200)
    $timer.add_Tick({ try { On-Tick } catch {} })
    $timer.Start()
}

$app = New-Object System.Windows.Application
$app.ShutdownMode = 'OnExplicitShutdown'
# Fehler protokollieren statt abstuerzen
$LogPath = Join-Path $env:LOCALAPPDATA 'ClaudeUsageMeter\error.log'
$app.add_DispatcherUnhandledException({
    param($snd, $e)
    try {
        $null = New-Item -ItemType Directory -Force -Path (Split-Path $LogPath)
        Add-Content -Path $LogPath -Value ("{0}  {1}`r`n{2}`r`n" -f (Get-Date -Format s), $e.Exception.Message, $e.Exception.StackTrace)
    } catch {}
    $e.Handled = $true
})
$win.add_Closed({ if ($tray) { $tray.Visible = $false; $tray.Dispose() }; $app.Shutdown() })
$win.Show()
[void]$app.Run()
$http.Dispose()
