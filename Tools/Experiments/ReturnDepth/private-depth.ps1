param([Parameter(Mandatory)][string]$Executable, [Parameter(Mandatory)][string]$CareerFile,
      [Parameter(Mandatory)][string]$CareerID, [Parameter(Mandatory)][string]$Log, [switch]$OnPrivate)
$ErrorActionPreference = 'Stop'
$exe = (Resolve-Path $Executable).Path
$fixture = (Resolve-Path $CareerFile).Path
$Log = [IO.Path]::GetFullPath($Log)
$repo = (Resolve-Path "$PSScriptRoot/../../..").Path
$desktopSource = Join-Path $PSScriptRoot 'PrivateQaDesktop.cs'
Add-Type -Path $desktopSource
if (!$OnPrivate) {
    $env:SUNDAY_RETURN_QA = 'SundayPersonnelQA-' + [guid]::NewGuid().ToString('N')
    $child = '-NoProfile -NonInteractive -File "' + $PSCommandPath + '" -Executable "' + $exe + '" -CareerFile "' +
             $fixture + '" -CareerID "' + $CareerID + '" -Log "' + $Log + '" -OnPrivate'
    exit [PrivateQaDesktop]::Run((Get-Process -Id $PID).Path, $child, $env:SUNDAY_RETURN_QA)
}
[PrivateQaDesktop]::Verify($env:SUNDAY_RETURN_QA)
Add-Type -AssemblyName PresentationFramework
$harness = [IO.File]::ReadAllText((Join-Path $repo 'Windows/test-desktop.ps1'))
$split = [regex]::Match($harness, '(?m)^try \{\r?\n    \$desktop = Start-Process')
if (!$split.Success) { throw 'Windows QA helpers changed.' }
$header = $harness.Substring(0,$split.Index).Replace('while ($timer.Elapsed.TotalSeconds -lt 150)', 'while ($timer.Elapsed.TotalSeconds -lt 40)')
$body = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'private-depth-body.ps1'))
try {
    & ([scriptblock]::Create($header + $body)) -Executable $exe *> $Log
    exit 0
} catch {
    ($_ | Out-String) | Add-Content $Log
    exit 1
}
