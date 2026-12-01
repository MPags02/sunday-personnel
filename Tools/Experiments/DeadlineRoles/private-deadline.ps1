param([Parameter(Mandatory)][string]$Executable, [Parameter(Mandatory)][string]$CareerFile,
      [Parameter(Mandatory)][string]$CareerID, [Parameter(Mandatory)][string]$Log,
      [switch]$WithOffer, [switch]$Injuries, [switch]$WithReturn, [switch]$Finale, [switch]$OnPrivate)
$ErrorActionPreference = 'Stop'
$exe = (Resolve-Path $Executable).Path
$fixture = (Resolve-Path $CareerFile).Path
$Log = [IO.Path]::GetFullPath($Log)
Add-Type -Path "$PSScriptRoot/../ReturnDepth/PrivateQaDesktop.cs"
if (!$OnPrivate) {
    $env:SUNDAY_DEADLINE_QA = 'SundayPersonnelQA-' + [guid]::NewGuid().ToString('N')
    $child = '-NoProfile -NonInteractive -File "' + $PSCommandPath + '" -Executable "' + $exe + '" -CareerFile "' +
             $fixture + '" -CareerID "' + $CareerID + '" -Log "' + $Log + '" -OnPrivate'
    if ($WithOffer) { $child += ' -WithOffer' }
    if ($Injuries) { $child += ' -Injuries' }
    if ($WithReturn) { $child += ' -WithReturn' }
    if ($Finale) { $child += ' -Finale' }
    exit [PrivateQaDesktop]::Run((Get-Process -Id $PID).Path, $child, $env:SUNDAY_DEADLINE_QA)
}
[PrivateQaDesktop]::Verify($env:SUNDAY_DEADLINE_QA)
$repo = (Resolve-Path "$PSScriptRoot/../../..").Path
$harness = [IO.File]::ReadAllText((Join-Path $repo 'Windows/test-desktop.ps1'))
$split = [regex]::Match($harness, '(?m)^try \{\r?\n    \$desktop = Start-Process')
if (!$split.Success) { throw 'Windows QA helpers changed.' }
$header = $harness.Substring(0,$split.Index).Replace('while ($timer.Elapsed.TotalSeconds -lt 150)', 'while ($timer.Elapsed.TotalSeconds -lt 25)')
$body = @'
New-Item -ItemType Directory -Path $isolated | Out-Null
Copy-Item -LiteralPath $fixture -Destination (Join-Path $isolated ($CareerID + '.career'))
try {
    $desktop = [PrivateQaDesktop]::Game($env:SUNDAY_DEADLINE_QA, $exe)
    Click load
    ResizeDesktop 760 545
    $dot = [char]0x00B7
    if ($Finale) {
        $area = (WindowRoot).Current.BoundingRectangle
        Click room-Standings
        $schedule = WaitControl 'Season schedule' -ByName
        if (!$area.Contains($schedule.Current.BoundingRectangle)) { throw 'Season schedule requires scrolling.' }
        $schedule.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
        $null = WaitControl 'Week 18' -ByName
        $entries = WaitControl Entries
        $grid = $entries.GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern)
        if ($grid.Current.RowCount -ne 16) { throw 'Missing a division finale.' }
        foreach ($column in 0..2) {
            $cell = $grid.GetItem(0,$column).Current
            if ($cell.IsOffscreen -or !$area.Contains($cell.BoundingRectangle)) { throw 'First matchup requires scrolling.' }
            Write-Output ('First matchup cell ' + $column + ' at ' + $cell.BoundingRectangle + ' inside ' + $area)
        }
        $detail = (WaitControl Detail).Current.Name
        if ($detail -notlike '*Flint Hills Copperheads at Prairie City Bison*') { throw "Wrong first matchup: $detail" }
        Write-Output $detail
        CloseDesktop
        return
    }
    if ($Injuries) {
        $label = if ($WithOffer) { '2 starters injured' } else { "RB Taylor Abbott $dot Out 7 weeks" }
        $area = (WindowRoot).Current.BoundingRectangle
        $labels = @($label, 'Advance one week')
        if ($WithOffer) { $labels += "Trade deadline this week $dot 1 offer" }
        if ($WithReturn) { $labels += "Tariq Powell cleared $dot Review return" }
        foreach ($name in $labels) {
            $button = WaitControl $name -ByName
            if (!$area.Contains($button.Current.BoundingRectangle)) { throw "$name needs scrolling." }
            Write-Output ($name + ' at ' + $button.Current.BoundingRectangle + ' inside ' + $area)
        }
        (WaitControl $label -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
        if ($WithOffer) {
            $entries = WaitControl Entries
            $grid = $entries.GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern)
            if ($grid.Current.RowCount -ne 2) { throw 'Expected only the two newly injured starters.' }
            foreach ($row in 0..1) {
                $cell = $grid.GetItem($row,2).Current
                if ($cell.IsOffscreen -or !$area.Contains($cell.BoundingRectangle)) { throw 'Recovery estimate is clipped.' }
            }
            $type = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ControlTypeProperty,[System.Windows.Automation.ControlType]::DataItem)
            $rows = $entries.FindAll($scope,$type)
            $rows[1].GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
            (WaitControl 'Open player file' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
        }
        $expected = if ($WithOffer) { 'Raymond Benton' } else { 'Taylor Abbott' }
        $cardName = (WaitControl CompactName).Current.Name
        if ($cardName -ne $expected) { throw "Opened the wrong roster file: $cardName" }
        Write-Output ('Opened compact player card for ' + $cardName)
        CloseDesktop
        return
    }
    $label = 'Trade deadline this week'
    if ($WithOffer) { $label += " $dot 1 offer" }
    $control = WaitControl $label -ByName
    $area = (WindowRoot).Current.BoundingRectangle
    if (!$area.Contains($control.Current.BoundingRectangle)) { throw 'The deadline needs scrolling.' }
    Write-Output ($label + ' at ' + $control.Current.BoundingRectangle + ' inside ' + $area)
    $control.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    if ((WaitControl Subtitle).Current.Name -ne $label) { throw 'The trade desk lost the deadline and current count.' }
    if ($WithOffer) {
        $null = WaitControl acceptTrade
        $note = (WaitControl Detail).Current.Name
        if ($note -notmatch 'Lorenzo Ibrahim' -or $note -notmatch 'Hunter Smith') { throw 'Wrong incoming call.' }
        Write-Output $note
    }
    CloseDesktop
} finally {
    if ($desktop -and !$desktop.HasExited) { $desktop.Kill(); $desktop.WaitForExit() }
    $env:SUNDAY_PERSONNEL_SAVES = $oldSaves
}
'@
try {
    & ([scriptblock]::Create($header + $body)) -Executable $exe *> $Log
    exit 0
} catch {
    ($_ | Out-String) | Add-Content $Log
    exit 1
}
