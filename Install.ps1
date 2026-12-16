# Richtet den Claude Usage Meter ein: Autostart + Startmenue-Verknuepfung auf die EXE, dann Start.
$Exe = Join-Path $PSScriptRoot 'ClaudeUsageMeter.exe'
if (-not (Test-Path $Exe)) { throw "ClaudeUsageMeter.exe fehlt - zuerst Build.ps1 ausfuehren." }
$ws = New-Object -ComObject WScript.Shell
$targets = @(
    (Join-Path ([Environment]::GetFolderPath('Startup'))  'Claude Usage Meter.lnk'),
    (Join-Path ([Environment]::GetFolderPath('Programs')) 'Claude Usage Meter.lnk')
)
foreach ($t in $targets) {
    $l = $ws.CreateShortcut($t)
    $l.TargetPath = $Exe; $l.Arguments = ''
    $l.WorkingDirectory = $PSScriptRoot
    $l.Description = 'Claude Usage Meter'
    $l.Save()
    "Verknuepfung: $t"
}
# laufende Instanz (Skript- oder EXE-Version) beenden, dann neu starten
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -like '*ClaudeUsageMeter.ps1*' -and $_.ProcessId -ne $PID } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
Start-Sleep -Milliseconds 500
Start-Process -FilePath $Exe
'Gestartet. Rechtsklick auf das Widget fuer Designs/Optionen.'
