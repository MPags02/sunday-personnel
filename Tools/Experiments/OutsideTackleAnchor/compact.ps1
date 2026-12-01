param(
    [Parameter(Mandatory)][string]$Executable,
    [Parameter(Mandatory)][string]$ClubSaveDirectory,
    [Parameter(Mandatory)][string]$PrivateDesktopSource,
    [Parameter(Mandatory)][string]$Log,
    [switch]$Baseline, [switch]$OnPrivate
)
$ErrorActionPreference = 'Stop'
$exe = (Resolve-Path -LiteralPath $Executable).Path
$club = (Resolve-Path -LiteralPath $ClubSaveDirectory).Path
$desktopSource = (Resolve-Path -LiteralPath $PrivateDesktopSource).Path
$logFile = [IO.Path]::GetFullPath($Log)
Add-Type -Path $desktopSource
if (!$OnPrivate) {
    $env:SUNDAY_TRADE_QA = 'SundayPersonnelQA-' + [guid]::NewGuid().ToString('N')
    $arguments = '-NoProfile -NonInteractive -File "' + $PSCommandPath + '" -OnPrivate -Executable "' + $exe +
        '" -ClubSaveDirectory "' + $club + '" -PrivateDesktopSource "' + $desktopSource + '" -Log "' + $logFile + '"'
    if ($Baseline) { $arguments += ' -Baseline' }
    exit [PrivateQaDesktop]::Run((Get-Process -Id $PID).Path, $arguments, $env:SUNDAY_TRADE_QA)
}
[PrivateQaDesktop]::Verify($env:SUNDAY_TRADE_QA)
Add-Type -AssemblyName PresentationFramework
$harness = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '../../../Windows/test-desktop.ps1'))
$split = [regex]::Match($harness, '(?m)^try \{\r?\n    \$desktop = Start-Process')
if (!$split.Success) { throw 'Existing desktop helper preamble missing.' }
$header = $harness.Substring(0, $split.Index)
$career = @(Get-ChildItem -LiteralPath $club -Filter '*.career' | Where-Object { $_.BaseName -match '^[a-fA-F0-9-]{36}$' })
if ($career.Count -ne 1) { throw 'Supply the Cedar Falls club2 directory from windows.py.' }
$body = {
    New-Item -ItemType Directory -Path $isolated | Out-Null
    Copy-Item -LiteralPath (Join-Path $club 'pick.career') -Destination (Join-Path $isolated $career[0].Name)
    try {
        $desktop = [PrivateQaDesktop]::Game($env:SUNDAY_TRADE_QA, $exe)
        Click load
        ResizeDesktop 760 545
        Click room-Scouting
        $read = if ($Baseline) { 'Can he hold up alone in pass protection?' } else { 'Can hold his ground against a tight rush.' }
        foreach ($item in @(@('Dallas Fox', 'Uses his hands well. Has the feet to mirror a wide rusher.'), @('Russell Dennis', $read))) {
            SearchBoard $item[0]
            $tip = (WaitControl $item[1] -ByName).Current
            $window = (WindowRoot).Current.BoundingRectangle
            foreach ($control in $tip, (WaitControl pick).Current, (WaitControl individual-ratings).Current) {
                $b = $control.BoundingRectangle
                if ($control.IsOffscreen -or $b.Top -lt $window.Top -or $b.Bottom -gt $window.Bottom) { throw ($control.Name + ' is outside the window.') }
            }
            Write-Output ($item[0] + ' / ' + $tip.Name + ' / takeaway bottom ' + $tip.BoundingRectangle.Bottom + ' of ' + $window.Bottom)
        }
    } finally {
        if ($desktop -and !$desktop.HasExited) { $desktop.Kill(); $desktop.WaitForExit() }
        $env:SUNDAY_PERSONNEL_SAVES = $oldSaves
    }
}
try { & ([scriptblock]::Create($header + $body.ToString())) -Executable $exe *> $logFile }
catch { ($_ | Out-String) | Add-Content -LiteralPath $logFile; exit 1 }
