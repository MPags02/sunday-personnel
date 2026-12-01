param([Parameter(Mandatory)][string]$Executable, [Parameter(Mandatory)][string]$CareerFile,
      [Parameter(Mandatory)][string]$CareerID, [Parameter(Mandatory)][string]$Log, [switch]$OnPrivate)
$ErrorActionPreference = 'Stop'
$exe = (Resolve-Path $Executable).Path
$fixture = (Resolve-Path $CareerFile).Path
$Log = [IO.Path]::GetFullPath($Log)
Add-Type -Path "$PSScriptRoot/PrivateQaDesktop.cs"
if (!$OnPrivate) {
    $env:SUNDAY_PROTECTION_QA = 'SundayPersonnelQA-' + [guid]::NewGuid().ToString('N')
    $child = '-NoProfile -NonInteractive -File "' + $PSCommandPath + '" -Executable "' + $exe +
             '" -CareerFile "' + $fixture + '" -CareerID "' + $CareerID + '" -Log "' + $Log + '" -OnPrivate'
    exit [PrivateQaDesktop]::Run((Get-Process -Id $PID).Path,$child,$env:SUNDAY_PROTECTION_QA)
}
[PrivateQaDesktop]::Verify($env:SUNDAY_PROTECTION_QA)
Add-Type -MemberDefinition '[System.Runtime.InteropServices.DllImport("user32.dll", SetLastError=true)] public static extern bool PostMessage(System.IntPtr window, uint msg, System.IntPtr wParam, System.IntPtr lParam);' -Name QaWindow -Namespace ProtectionCheck
$harness = [IO.File]::ReadAllText((Resolve-Path "$PSScriptRoot/../../../Windows/test-desktop.ps1"))
$split = [regex]::Match($harness,'(?m)^try \{\r?\n    \$desktop = Start-Process')
if (!$split.Success) { throw 'The Windows harness has changed.' }
$header = $harness.Substring(0,$split.Index).Replace('while ($timer.Elapsed.TotalSeconds -lt 150)','while ($timer.Elapsed.TotalSeconds -lt 20)')
$body = @'
New-Item -ItemType Directory -Path $isolated | Out-Null
Copy-Item -LiteralPath $fixture -Destination (Join-Path $isolated ($CareerID + '.career'))
try {
    $desktop = [PrivateQaDesktop]::Game($env:SUNDAY_PROTECTION_QA,$exe)
    Click load
    ResizeDesktop 760 545
    Click room-Scouting
    $area = (WindowRoot).Current.BoundingRectangle
    foreach ($case in @(@('Isaac Mensah','Can miss the rusher in protection.'),@('Tristan Austin','Can he pick up the rush consistently?'))) {
        SearchBoard $case[0]
        $line = WaitControl $case[1] -ByName
        foreach ($control in @($line,(WaitControl pick),(WaitControl individual-ratings))) {
            $rect = $control.Current.BoundingRectangle
            if (!$area.Contains($rect)) { throw ($control.Current.Name + ' needs scrolling.') }
            Write-Output ($case[0] + ' | ' + $control.Current.Name + ' | ' + $rect + ' in ' + $area)
        }
        Click individual-ratings
        $null = WaitControl 'Individual skill projections' -ByName
        Click individual-ratings
    }
    Click Careers
    $null = WaitControl load
    $window = WindowRoot
    $handle = [IntPtr]$window.Current.NativeWindowHandle
    if (![ProtectionCheck.QaWindow]::PostMessage($handle,0x0010,[IntPtr]::Zero,[IntPtr]::Zero)) {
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
