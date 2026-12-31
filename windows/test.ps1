# Builds the tests with the compiler that comes with Windows and runs them.
#
#   .\test.ps1              everything
#   .\test.ps1 DiskTests    one group
param([string]$Only)
$ErrorActionPreference = 'Stop'

$out = Join-Path $PSScriptRoot 'build'
New-Item -ItemType Directory -Force $out | Out-Null
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$exe = Join-Path $out 'BoostTests.exe'

# The whole app is compiled in, windows included. x64, because the offsets in Machine.cs are.
$net = Split-Path $csc
$references = 'System.dll', 'System.Core.dll', 'System.Drawing.dll', 'System.Windows.Forms.dll', 'System.Xaml.dll',
    'WPF\PresentationCore.dll', 'WPF\PresentationFramework.dll', 'WPF\WindowsBase.dll', 'WPF\UIAutomationTypes.dll', 'WPF\UIAutomationProvider.dll' |
    ForEach-Object { '/reference:' + (Join-Path $net $_) }
$sources = 'src\Core\*.cs', 'src\System\*.cs', 'src\App\*.cs', 'tests\*.cs' | ForEach-Object { Join-Path $PSScriptRoot $_ }
$icon = Join-Path $PSScriptRoot '..\docs\images\icon.png'
& $csc /nologo /target:exe /main:Boost.Runner /platform:x64 /optimize+ /warn:4 /warnaserror+ "/out:$exe" "/resource:$icon,icon.png" $references $sources
if ($LASTEXITCODE -ne 0) { throw 'The tests did not compile.' }

$groups = if ($Only) { @($Only) } else { 'StrayTests', 'GuardTests', 'DecisionTests', 'DiskTests', 'LiveTests', 'AppListTests', 'EngineTests', 'PauseTests', 'CleaningTests', 'UiTests',
    'PressMemoryTests', 'PressDiskTests', 'PressFilesTests', 'PressOtherTests' }
# Side by side: no group shares a file or a process with another.
$runs = foreach ($g in $groups) {
    $log = Join-Path $out "$g.log"
    $p = Start-Process $exe $g -PassThru -WindowStyle Hidden -RedirectStandardOutput $log
    # Without this, PowerShell forgets the exit code of a process that has ended.
    $null = $p.Handle
    [pscustomobject]@{ Process = $p; Log = $log }
}
$failed = 0
foreach ($r in $runs) {
    $r.Process.WaitForExit()
    Get-Content $r.Log
    if ($r.Process.ExitCode -ne 0) { $failed++ }
}
if ($failed) { Write-Host "$failed group(s) failed."; exit 1 }
Write-Host 'All tests passed.'
exit 0
