param([Parameter(Mandatory)][string]$Executable, [Parameter(Mandatory)][string]$CareerFile,
      [Parameter(Mandatory)][string]$ExpectedTitle, [Parameter(Mandatory)][string]$ExpectedPlayer,
      [Parameter(Mandatory)][string]$Log, [switch]$OnPrivate)
$ErrorActionPreference = 'Stop'
$exe = (Resolve-Path $Executable).Path
$fixture = (Resolve-Path $CareerFile).Path
$Log = [IO.Path]::GetFullPath($Log)
Add-Type -Path "$PSScriptRoot/PrivateQaDesktop.cs"
if (!$OnPrivate) {
    $env:SUNDAY_GAME_REVIEW_QA = 'SundayPersonnelQA-' + [guid]::NewGuid().ToString('N')
    $child = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" -Executable "' + $exe +
             '" -CareerFile "' + $fixture + '" -ExpectedTitle "' + $ExpectedTitle + '" -ExpectedPlayer "' + $ExpectedPlayer +
             '" -Log "' + $Log + '" -OnPrivate'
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
    SearchBoard 'Last game'
    $open = WaitControl 'Open game' -ByName
    $open.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $null = WaitControl 'Scoring plays' -ByName
    $title = WaitControl DetailTitle
    $credits = WaitControl Detail
    $viewport = (WaitControl ReportScroll).Current.BoundingRectangle
    $name = $title.Current.Name
    $facts = $credits.Current.Name
    Write-Output ("Selected: " + $name + [environment]::NewLine + $facts)
    if (!$name.Contains($ExpectedTitle) -or !$facts.Contains($ExpectedPlayer)) { throw 'The expected snap/player was not selected.' }
    if (!$viewport.Contains($title.Current.BoundingRectangle) -or !$viewport.Contains($credits.Current.BoundingRectangle)) {
         throw 'The selected snap or its credits required scrolling.'
    }
    Write-Output ("Visible at 760x545; title " + $title.Current.BoundingRectangle + "; credits " + $credits.Current.BoundingRectangle)
    Click Careers
    $null = WaitControl load
} finally {
    if ($desktop -and !$desktop.HasExited) { $desktop.Kill(); $desktop.WaitForExit() }
    $env:SUNDAY_PERSONNEL_SAVES = $oldSaves
}
'@
try { & ([scriptblock]::Create($header+$body)) -Executable $exe *> $Log; exit 0 }
catch { ($_|Out-String) | Add-Content $Log; exit 1 }
