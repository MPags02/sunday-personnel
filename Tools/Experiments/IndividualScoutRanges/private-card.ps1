param([Parameter(Mandatory)][string]$Executable, [Parameter(Mandatory)][string]$CareerFile,
      [Parameter(Mandatory)][string]$CareerID, [Parameter(Mandatory)][string]$Log, [switch]$RequireMovementVisible, [switch]$OnPrivate)
$ErrorActionPreference = 'Stop'
$exe = (Resolve-Path $Executable).Path
$fixture = (Resolve-Path $CareerFile).Path
$Log = [IO.Path]::GetFullPath($Log)
Add-Type -Path "$PSScriptRoot/PrivateQaDesktop.cs"
if (!$OnPrivate) {
    $env:SUNDAY_MOVEMENT_QA = 'SundayPersonnelQA-' + [guid]::NewGuid().ToString('N')
    $child = '-NoProfile -NonInteractive -File "' + $PSCommandPath + '" -Executable "' + $exe +
             '" -CareerFile "' + $fixture + '" -CareerID "' + $CareerID + '" -Log "' + $Log + '" -OnPrivate'
    if ($RequireMovementVisible) { $child += ' -RequireMovementVisible' }
    exit [PrivateQaDesktop]::Run((Get-Process -Id $PID).Path,$child,$env:SUNDAY_MOVEMENT_QA)
}
[PrivateQaDesktop]::Verify($env:SUNDAY_MOVEMENT_QA)
Add-Type -MemberDefinition '[System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)] public static extern bool PostMessage(System.IntPtr window, uint msg, System.IntPtr wParam, System.IntPtr lParam);' -Name QaWindow -Namespace MovementCheck
$harness = [IO.File]::ReadAllText((Resolve-Path "$PSScriptRoot/../../../Windows/test-desktop.ps1"))
$split = [regex]::Match($harness,'(?m)^try \{\r?\n    \$desktop = Start-Process')
if (!$split.Success) { throw 'The Windows harness has changed.' }
$header = $harness.Substring(0,$split.Index).Replace('while ($timer.Elapsed.TotalSeconds -lt 150)','while ($timer.Elapsed.TotalSeconds -lt 20)')
$body = @'
New-Item -ItemType Directory -Path $isolated | Out-Null
Copy-Item -LiteralPath $fixture -Destination (Join-Path $isolated ($CareerID + '.career'))
try {
    $desktop = [PrivateQaDesktop]::Game($env:SUNDAY_MOVEMENT_QA,$exe)
    Click load
    ResizeDesktop 760 545
    Click room-Scouting
    $area = (WindowRoot).Current.BoundingRectangle
    foreach ($name in @('Samir Acosta','Hugo Boyd')) {
        SearchBoard $name
        $pick = WaitControl pick
        $button = WaitControl individual-ratings
        if (!$area.Contains($button.Current.BoundingRectangle) -or !$area.Contains($pick.Current.BoundingRectangle)) { throw 'Missing first-screen action.' }
        Click individual-ratings
        $label = WaitControl 'Movement speed' -ByName
        $viewport = (WaitControl ReportScroll).Current.BoundingRectangle
        $rect = $label.Current.BoundingRectangle
        $ready = $viewport.Contains($rect)
        Write-Output ($name + ' | Movement speed ' + $rect + ' | report viewport ' + $viewport + ' | fully visible before scrolling: ' + $ready)
        if ($RequireMovementVisible -and !$ready) { throw "$name still has to scroll to the selected role's movement." }
        if (!$ready) {
            $scroll = (WaitControl ReportScroll).GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern)
            $scroll.Scroll([System.Windows.Automation.ScrollAmount]::NoAmount,[System.Windows.Automation.ScrollAmount]::LargeIncrement)
            $null = WaitControl 'Movement speed' -ByName
        }
        Click individual-ratings
    }
    Click Careers
    $null = WaitControl load
    $window = WindowRoot
    $handle = [IntPtr]$window.Current.NativeWindowHandle
    if (![MovementCheck.QaWindow]::PostMessage($handle,0x0010,[IntPtr]::Zero,[IntPtr]::Zero)) {
        throw 'Windows would not deliver the close message to the private game window.'
    }
    $limit = [datetime]::UtcNow.AddSeconds(10)
    do {
        $visible = WindowRoot
        if (!$visible) { break }
        Start-Sleep -Milliseconds 150
    } until ([datetime]::UtcNow -gt $limit)
    if ($visible) {
        $pidFilter = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $desktop.Id)
        $remaining = $root.FindAll([System.Windows.Automation.TreeScope]::Children,$pidFilter) | ForEach-Object { $_.Current.Name }
        throw ('Game window remained after closing the read-only shelf: ' + ($remaining -join ', '))
    }
    Write-Output 'The copied-career window closed.'
} finally {
    if ($desktop -and !$desktop.HasExited) { $desktop.Kill(); $desktop.WaitForExit() }
    $env:SUNDAY_PERSONNEL_SAVES = $oldSaves
}
'@
try { & ([scriptblock]::Create($header+$body)) -Executable $exe *> $Log; exit 0 }
catch { ($_|Out-String) | Add-Content $Log; exit 1 }
