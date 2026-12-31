# Builds build\Boost.exe with the compiler that comes with Windows 10 and 11.
# No SDK, no Visual Studio and no packages, as the Mac app needs no Xcode.
$ErrorActionPreference = 'Stop'

$out = Join-Path $PSScriptRoot 'build'
New-Item -ItemType Directory -Force $out | Out-Null
$net = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
$exe = Join-Path $out 'Boost.exe'

# The icon is made from the Mac app's picture, so there is one drawing to change.
Add-Type -AssemblyName System.Drawing
$source = [Drawing.Image]::FromFile((Join-Path $PSScriptRoot '..\docs\images\logo.png'))
$pictures = foreach ($size in 16, 20, 24, 32, 48, 64, 128, 256) {
    $small = New-Object Drawing.Bitmap $size, $size
    $g = [Drawing.Graphics]::FromImage($small)
    $g.InterpolationMode = 'HighQualityBicubic'
    $g.PixelOffsetMode = 'HighQuality'
    $g.DrawImage($source, 0, 0, $size, $size)
    $g.Dispose()
    $png = New-Object IO.MemoryStream
    $small.Save($png, [Drawing.Imaging.ImageFormat]::Png)
    $small.Dispose()
    [pscustomobject]@{ Size = $size; Bytes = $png.ToArray() }
}
$source.Dispose()
[IO.File]::WriteAllBytes((Join-Path $out 'icon.png'), $pictures[-1].Bytes)
$ico = New-Object IO.MemoryStream
$w = New-Object IO.BinaryWriter $ico
$w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$pictures.Count)
$offset = 6 + 16 * $pictures.Count
foreach ($p in $pictures) {
    # 256 does not fit in a byte and is written as 0.
    $w.Write([byte]($p.Size % 256)); $w.Write([byte]($p.Size % 256)); $w.Write([uint16]0)
    $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$p.Bytes.Length); $w.Write([uint32]$offset)
    $offset += $p.Bytes.Length
}
foreach ($p in $pictures) { $w.Write([byte[]]$p.Bytes) }
[IO.File]::WriteAllBytes((Join-Path $out 'Boost.ico'), $ico.ToArray())

$references = 'System.dll', 'System.Core.dll', 'System.Numerics.dll', 'System.Drawing.dll', 'System.Windows.Forms.dll', 'System.Xaml.dll',
    'WPF\PresentationCore.dll', 'WPF\PresentationFramework.dll', 'WPF\WindowsBase.dll', 'WPF\UIAutomationTypes.dll', 'WPF\UIAutomationProvider.dll' |
    ForEach-Object { '/reference:' + (Join-Path $net $_) }
# The mark, and what the screens of Boost Pro look like.
$examples = @(Get-Item (Join-Path $PSScriptRoot '..\docs\assets\img\mark.png'), (Join-Path $PSScriptRoot '..\Resources\ProExamples\*-dark.jpg')) | ForEach-Object { "/resource:$($_.FullName),$($_.Name)" }
$files = 'Core', 'System', 'App' | ForEach-Object { Join-Path $PSScriptRoot "src\$_\*.cs" }
& (Join-Path $net 'csc.exe') /nologo /target:winexe /platform:x64 /optimize+ /warn:4 /warnaserror+ "/out:$exe" "/win32icon:$out\Boost.ico" `
    "/win32manifest:$PSScriptRoot\boost.manifest" "/resource:$out\icon.png,icon.png" $examples $references $files
if ($LASTEXITCODE -ne 0) { throw 'Boost did not compile.' }
Write-Host "Built $exe"
