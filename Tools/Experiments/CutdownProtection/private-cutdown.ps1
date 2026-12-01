param([Parameter(Mandatory)][string]$Executable, [Parameter(Mandatory)][string]$CareerFile,
      [Parameter(Mandatory)][string]$CareerID, [Parameter(Mandatory)][string]$Log,
      [Parameter(Mandatory)][string]$ResultSave, [switch]$OnPrivate)
$ErrorActionPreference = 'Stop'
$exe = (Resolve-Path $Executable).Path
$fixture = (Resolve-Path $CareerFile).Path
$Log = [IO.Path]::GetFullPath($Log)
$ResultSave = [IO.Path]::GetFullPath($ResultSave)
Add-Type -Path "$PSScriptRoot/PrivateQaDesktop.cs"
if (!$OnPrivate) {
    $env:SUNDAY_CUTDOWN_QA = 'SundayPersonnelQA-' + [guid]::NewGuid().ToString('N')
    $child = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" -Executable "' + $exe +
             '" -CareerFile "' + $fixture + '" -CareerID "' + $CareerID + '" -Log "' + $Log +
             '" -ResultSave "' + $ResultSave + '" -OnPrivate'
    exit [PrivateQaDesktop]::Run((Get-Process -Id $PID).Path,$child,$env:SUNDAY_CUTDOWN_QA)
}
[PrivateQaDesktop]::Verify($env:SUNDAY_CUTDOWN_QA)
$harness = [IO.File]::ReadAllText((Resolve-Path "$PSScriptRoot/../../../Windows/test-desktop.ps1"))
$split = [regex]::Match($harness,'(?m)^try \{\r?\n    \$desktop = Start-Process')
if (!$split.Success) { throw 'The Windows harness has changed.' }
$header = $harness.Substring(0,$split.Index).Replace('while ($timer.Elapsed.TotalSeconds -lt 150)','while ($timer.Elapsed.TotalSeconds -lt 25)')
$body = @'
New-Item -ItemType Directory -Path $isolated | Out-Null
$saved = Join-Path $isolated ($CareerID + '.career')
Copy-Item -LiteralPath $fixture -Destination $saved
try {
    $desktop = [PrivateQaDesktop]::Game($env:SUNDAY_CUTDOWN_QA,$exe)
    Click load
    ResizeDesktop 760 545
    Click room-Cutdown
    SearchBoard 'Keane Coleman'
    $null = WaitControl protect
    $initial = (WaitControl Subtitle).Current.Name
    if (!$initial.Contains('12 releases') -or $initial.Contains('Skip signing')) { throw "Unexpected original proposal: $initial" }
    Click protect
    $null = WaitControl unprotect
    $label = WaitControl Subtitle
    $revised = $label.Current.Name
    if (!$revised.Contains('Keep Keane Coleman') -or !$revised.Contains('Skip signing Alec Jordan')) { throw "Missing revised 53: $revised" }
    $area = (WindowRoot).Current.BoundingRectangle
    foreach ($item in @($label,(WaitControl unprotect),(WaitControl camp))) {
        if ($item.Current.IsOffscreen -or !$area.Contains($item.Current.BoundingRectangle)) { throw 'Cutdown decision extends beyond the compact window.' }
        Write-Output ($item.Current.Name + ' | ' + $item.Current.BoundingRectangle)
    }
    Click unprotect
    $null = WaitControl protect
    if ((WaitControl Subtitle).Current.Name -ne $initial) { throw 'Undo did not restore the original proposal.' }
    Click protect
    $null = WaitControl unprotect
    Click Careers
    Click load
    Click room-Cutdown
    $null = WaitControl camp
    if ((WaitControl Subtitle).Current.Name -ne $revised) { throw 'The protected 53 did not survive reopening.' }
    Click camp
    Confirm
    $null = WaitControl next
    Copy-Item -LiteralPath $saved -Destination $ResultSave
    Write-Output ('Approved from '+$area+' after undo and reopening the protected 53.')
    Click Careers
    $null = WaitControl load
} finally {
    if ($desktop -and !$desktop.HasExited) { $desktop.Kill(); $desktop.WaitForExit() }
    $env:SUNDAY_PERSONNEL_SAVES = $oldSaves
}
'@
try { & ([scriptblock]::Create($header+$body)) -Executable $exe *> $Log; exit 0 }
catch { ($_|Out-String) | Add-Content $Log; exit 1 }
