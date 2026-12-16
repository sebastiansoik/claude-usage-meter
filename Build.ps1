# Baut ClaudeUsageMeter.exe (C#-Huelle mit eingebettetem Skript) mit dem csc.exe aus .NET Framework 4.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = $PSScriptRoot
$src  = Join-Path $root 'src'
$csc  = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$ico  = Join-Path $src 'app.ico'
$out  = Join-Path $root 'ClaudeUsageMeter.exe'

# --- Symbol aus dem Pixel-Maskottchen (PNG-komprimierte ICO, 256 px) ---
$map = @('.............','..XXXXXXXXX..','..XX.XXX.XX..','XXXXXXXXXXXXX','..XXXXXXXXX..','..X.X...X.X..','.............')
$size = 256; $px = [int][Math]::Floor($size / 13); $ox = [int](($size - 13 * $px) / 2); $oy = [int](($size - 7 * $px) / 2)
$bmp = New-Object System.Drawing.Bitmap $size, $size
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.Clear([System.Drawing.Color]::Transparent)
$br = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(224, 123, 83))
for ($y = 0; $y -lt $map.Count; $y++) { for ($x = 0; $x -lt 13; $x++) { if ($map[$y][$x] -eq 'X') { $g.FillRectangle($br, $ox + $x * $px, $oy + $y * $px, $px, $px) } } }
$g.Dispose()
$ms = New-Object System.IO.MemoryStream; $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png); $png = $ms.ToArray()
$fs = [IO.File]::Create($ico); $w = New-Object IO.BinaryWriter($fs)
$w.Write([UInt16]0); $w.Write([UInt16]1); $w.Write([UInt16]1)                       # Header
$w.Write([byte]0); $w.Write([byte]0); $w.Write([byte]0); $w.Write([byte]0)          # 256x256, keine Palette
$w.Write([UInt16]1); $w.Write([UInt16]32); $w.Write([UInt32]$png.Length); $w.Write([UInt32]22)
$w.Write($png); $w.Close()

# --- laufendes Widget beenden (sonst ist die EXE gesperrt / alte Version bleibt aktiv) ---
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -like '*ClaudeUsageMeter.ps1*' -and $_.ProcessId -ne $PID } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force }

# --- Kompilieren ---
& $csc /nologo /target:winexe /optimize+ "/out:$out" "/win32icon:$ico" `
    /reference:System.Windows.Forms.dll `
    "/resource:$(Join-Path $root 'ClaudeUsageMeter.ps1'),ClaudeUsageMeter.ps1" `
    (Join-Path $src 'Launcher.cs')
if ($LASTEXITCODE -ne 0) { throw "csc fehlgeschlagen ($LASTEXITCODE)" }
"Gebaut: $out"
