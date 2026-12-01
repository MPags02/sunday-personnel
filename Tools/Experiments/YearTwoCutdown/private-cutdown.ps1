param([Parameter(Mandatory)][string]$Executable, [Parameter(Mandatory)][string]$CareerFile,
      [Parameter(Mandatory)][string]$ExpectedWork, [Parameter(Mandatory)][string]$ExpectedPlayer,
      [Parameter(Mandatory)][string]$Log, [switch]$Original, [switch]$OnPrivate)
$ErrorActionPreference = 'Stop'
$exe = (Resolve-Path $Executable).Path
$fixture = (Resolve-Path $CareerFile).Path
$Log = [IO.Path]::GetFullPath($Log)
Add-Type -Path "$PSScriptRoot/PrivateQaDesktop.cs"
if (!$OnPrivate) {
    $env:SUNDAY_GAME_REVIEW_QA = 'SundayPersonnelQA-' + [guid]::NewGuid().ToString('N')
    $child = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" -Executable "' + $exe +
             '" -CareerFile "' + $fixture + '" -ExpectedWork "' + $ExpectedWork + '" -ExpectedPlayer "' + $ExpectedPlayer +
             '" -Log "' + $Log + '" -OnPrivate'
    if ($Original) { $child += ' -Original' }
    exit [PrivateQaDesktop]::Run((Get-Process -Id $PID).Path,$child,$env:SUNDAY_GAME_REVIEW_QA)
}
[PrivateQaDesktop]::Verify($env:SUNDAY_GAME_REVIEW_QA)
$harness = [IO.File]::ReadAllText((Resolve-Path "$PSScriptRoot/../../../Windows/test-desktop.ps1"))
$split = [regex]::Match($harness,'(?m)^try \{\r?\n    \$desktop = Start-Process')
if (!$split.Success) { throw 'The Windows harness has changed.' }
$header = $harness.Substring(0,$split.Index).Replace('while ($timer.Elapsed.TotalSeconds -lt 150)','while ($timer.Elapsed.TotalSeconds -lt 35)')
$body = @'
New-Item -ItemType Directory -Path $isolated | Out-Null
Copy-Item -LiteralPath $fixture -Destination (Join-Path $isolated ([IO.Path]::GetFileName($fixture)))
try {
    $desktop = [PrivateQaDesktop]::Game($env:SUNDAY_GAME_REVIEW_QA,$exe)
    Click load
    ResizeDesktop 760 545
    Click room-Office
    (WaitControl 'Review proposed 53' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $null = WaitControl 'Approve proposed 53' -ByName
    SearchBoard $ExpectedPlayer
    $protect = WaitControl 'Protect roster spot' -ByName
    $viewport = (WaitControl ReportScroll).Current.BoundingRectangle
    $detail = WaitControl Detail
    $facts = $detail.Current.Name
    Write-Output ($ExpectedPlayer + [Environment]::NewLine + $facts)
    if (!$viewport.Contains($protect.Current.BoundingRectangle)) { throw 'Roster action requires scrolling.' }
    if ($Original) {
        if ($facts.Contains($ExpectedWork)) { throw 'Stock cutdown unexpectedly has the measured workload.' }
    } else {
        if (!$facts.StartsWith($ExpectedWork)) { throw 'Missing the selected player workload.' }
        $top = $detail.Current.BoundingRectangle.Top
        if ($top -lt $viewport.Top -or $top + 42 -gt $viewport.Bottom) { throw 'The first two workload lines do not fit.' }
        $file = WaitControl 'Player file' -ByName
        if (!$viewport.Contains($file.Current.BoundingRectangle)) { throw 'Player file requires scrolling.' }
        Write-Output ("Visible at 760x545; workload top " + $top + "; viewport " + $viewport + "; file " + $file.Current.BoundingRectangle)
        $file.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
        $compact = WaitControl CompactName
        if ($compact.Current.Name -ne $ExpectedPlayer) { throw ('Opened the wrong player: ' + $compact.Current.Name) }
        ChooseBoardOption player-files 'Original scouting file'
        $all = (WindowRoot).FindAll($scope,[System.Windows.Automation.Condition]::TrueCondition)
        $lines = @($all | Where-Object { $_.Current.AutomationId -like 'draft-overview-*' } | ForEach-Object { $_.Current.Name })
        if ($lines.Count -lt 3 -or $lines[0] -notmatch '2027 draft' -or $lines[2] -notmatch '2027 regular season') { throw 'No dated original scouting comparison opened.' }
        Write-Output ($lines -join [Environment]::NewLine)
    }
    Click Careers
    $null = WaitControl load
} finally {
    if ($desktop -and !$desktop.HasExited) { $desktop.Kill(); $desktop.WaitForExit() }
    $env:SUNDAY_PERSONNEL_SAVES = $oldSaves
}
'@
try { & ([scriptblock]::Create($header+$body)) -Executable $exe *> $Log; exit 0 }
catch { ($_|Out-String) | Add-Content $Log; exit 1 }
