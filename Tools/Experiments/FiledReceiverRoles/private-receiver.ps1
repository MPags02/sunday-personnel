param([Parameter(Mandatory)][string]$Executable, [Parameter(Mandatory)][string]$CareerFile,
      [Parameter(Mandatory)][string]$CareerID, [Parameter(Mandatory)][string]$Log,
      [switch]$OnPrivate)
$ErrorActionPreference = 'Stop'
$exe = (Resolve-Path $Executable).Path
$fixture = (Resolve-Path $CareerFile).Path
$Log = [IO.Path]::GetFullPath($Log)
Add-Type -Path "$PSScriptRoot/PrivateQaDesktop.cs"
if (!$OnPrivate) {
    $env:SUNDAY_RECEIVER_QA = 'SundayPersonnelQA-' + [guid]::NewGuid().ToString('N')
    $child = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" -Executable "' + $exe +
             '" -CareerFile "' + $fixture + '" -CareerID "' + $CareerID + '" -Log "' + $Log + '" -OnPrivate'
    exit [PrivateQaDesktop]::Run((Get-Process -Id $PID).Path,$child,$env:SUNDAY_RECEIVER_QA)
}
[PrivateQaDesktop]::Verify($env:SUNDAY_RECEIVER_QA)
$harness = [IO.File]::ReadAllText((Resolve-Path "$PSScriptRoot/../../../Windows/test-desktop.ps1"))
$split = [regex]::Match($harness,'(?m)^try \{\r?\n    \$desktop = Start-Process')
if (!$split.Success) { throw 'The Windows harness has changed.' }
$header = $harness.Substring(0,$split.Index).Replace('while ($timer.Elapsed.TotalSeconds -lt 150)','while ($timer.Elapsed.TotalSeconds -lt 25)')
$body = @'
New-Item -ItemType Directory -Path $isolated | Out-Null
Copy-Item -LiteralPath $fixture -Destination (Join-Path $isolated ($CareerID + '.career'))
try {
    $desktop = [PrivateQaDesktop]::Game($env:SUNDAY_RECEIVER_QA,$exe)
    Click load
    ResizeDesktop 760 545
    Click room-Roster
    SearchBoard 'Hugo Walker'
    ChooseBoardOption player-files 'Original scouting file'
    $line = WaitControl 'draft-overview-2'
    $report = WaitControl ReportScroll
    $visible = $report.Current.BoundingRectangle.Contains($line.Current.BoundingRectangle)
    if (!$line.Current.Name.Contains('1 catch on 1 target (25 total)')) { throw ('Unexpected result: ' + $line.Current.Name) }
    Write-Output ($line.Current.Name + ' | report ' + $report.Current.BoundingRectangle +
                  ' | line ' + $line.Current.BoundingRectangle + ' | fully visible without scrolling: ' + $visible)
    if (!$visible) { throw 'The role result was outside the initial report viewport.' }
    Click Careers
    $null = WaitControl load
} finally {
    if ($desktop -and !$desktop.HasExited) { $desktop.Kill(); $desktop.WaitForExit() }
    $env:SUNDAY_PERSONNEL_SAVES = $oldSaves
}
'@
try { & ([scriptblock]::Create($header+$body)) -Executable $exe *> $Log; exit 0 }
catch { ($_|Out-String) | Add-Content $Log; exit 1 }
