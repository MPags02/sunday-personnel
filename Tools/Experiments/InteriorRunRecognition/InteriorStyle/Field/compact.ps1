param(
    [Parameter(Mandatory)][string]$Executable,
    [Parameter(Mandatory)][string]$FieldsDirectory,
    [Parameter(Mandatory)][string]$Log,
    [ValidateSet('market', 'roster')][string]$Room = 'roster',
    [switch]$OnPrivate
)
$ErrorActionPreference = 'Stop'
$exe = (Resolve-Path -LiteralPath $Executable).Path
$case = (Resolve-Path -LiteralPath $FieldsDirectory).Path
$logFile = [IO.Path]::GetFullPath($Log)
Add-Type -Path "$PSScriptRoot/PrivateQaDesktop.cs"
if (!$OnPrivate) {
    $env:SUNDAY_TRADE_QA = 'SundayPersonnelQA-' + [guid]::NewGuid().ToString('N')
    $arguments = '-NoProfile -NonInteractive -File "' + $PSCommandPath + '" -OnPrivate -Executable "' + $exe +
        '" -FieldsDirectory "' + $case + '" -Log "' + $logFile + '" -Room ' + $Room
    exit [PrivateQaDesktop]::Run((Get-Process -Id $PID).Path, $arguments, $env:SUNDAY_TRADE_QA)
}
[PrivateQaDesktop]::Verify($env:SUNDAY_TRADE_QA)
Add-Type -AssemblyName PresentationFramework
$harness = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '../../../../../Windows/test-desktop.ps1'))
$split = [regex]::Match($harness, '(?m)^try \{\r?\n    \$desktop = Start-Process')
if (!$split.Success) { throw 'The existing desktop helper preamble could not be located.' }
$header = $harness.Substring(0, $split.Index)
$fieldSave = if ($Room -eq 'market') { 'free-agency.career' } else { 'signed.career' }
$roomID = if ($Room -eq 'market') { 'room-Free agents' } else { 'room-Roster' }
$originals = @(Get-ChildItem -LiteralPath $case -File -Filter '*.career' | Where-Object { $_.BaseName -match '^[a-fA-F0-9-]{36}$' })
if ($originals.Count -ne 1) { throw 'Expected one UUID-named career from the Fields playback.' }
$body = {
    New-Item -ItemType Directory -Path $isolated | Out-Null
    Copy-Item -LiteralPath (Join-Path $case $fieldSave) -Destination (Join-Path $isolated $originals[0].Name)
    try {
        $desktop = [PrivateQaDesktop]::Game($env:SUNDAY_TRADE_QA, $exe)
        Click load
        ResizeDesktop 760 545
        Click $roomID
        SearchBoard 'Adrian Fields'
        ChooseBoardOption player-files 'Season statistics'
        $report = (WaitControl ReportScroll).Current.BoundingRectangle
        $note = (WindowRoot).FindAll($scope, [System.Windows.Automation.Condition]::TrueCondition) |
            Where-Object { $_.Current.Name -like '*Holds the point*2/12 backside blocks*' } | Select-Object -First 1
        if (!$note) { throw 'Adrian Fields has no matching season evidence.' }
        $bounds = $note.Current.BoundingRectangle
        Write-Output ($note.Current.Name + ' / top ' + $bounds.Top + ' / bottom ' + $bounds.Bottom +
                      ' / report top ' + $report.Top + ' / bottom ' + $report.Bottom)
        if ($note.Current.IsOffscreen -or $bounds.Top -lt $report.Top -or $bounds.Bottom -gt $report.Bottom) {
            throw 'The note is outside the report viewport.'
        }
    } finally {
        if ($desktop -and !$desktop.HasExited) { $desktop.Kill(); $desktop.WaitForExit() }
        $env:SUNDAY_PERSONNEL_SAVES = $oldSaves
    }
}
try { & ([scriptblock]::Create($header + $body.ToString())) -Executable $exe *> $logFile }
catch { ($_ | Out-String) | Add-Content -LiteralPath $logFile; exit 1 }
