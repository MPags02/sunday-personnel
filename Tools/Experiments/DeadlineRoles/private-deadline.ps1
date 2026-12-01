param([Parameter(Mandatory)][string]$Executable, [Parameter(Mandatory)][string]$CareerFile,
      [Parameter(Mandatory)][string]$CareerID, [Parameter(Mandatory)][string]$Log,
      [switch]$WithOffer, [switch]$OnPrivate)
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
    $label = 'Trade deadline this week'
    if ($WithOffer) { $label += ' · 1 offer' }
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
