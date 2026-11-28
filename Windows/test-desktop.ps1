param([Parameter(Mandatory)][string]$Executable)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
$exe = (Resolve-Path $Executable).Path
$isolated = Join-Path ([IO.Path]::GetTempPath()) ('sunday-desktop-' + [Guid]::NewGuid())
$oldSaves = $env:SUNDAY_PERSONNEL_SAVES
$env:SUNDAY_PERSONNEL_SAVES = $isolated
$scope = [System.Windows.Automation.TreeScope]::Descendants
$root = [System.Windows.Automation.AutomationElement]::RootElement
function WindowRoot {
    $pidMatch = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $desktop.Id)
    $root.FindFirst([System.Windows.Automation.TreeScope]::Children, $pidMatch)
}
function WaitControl([string]$value, [switch]$ByName) {
    $property = if ($ByName) { [System.Windows.Automation.AutomationElement]::NameProperty } else { [System.Windows.Automation.AutomationElement]::AutomationIdProperty }
    $match = [System.Windows.Automation.PropertyCondition]::new($property, $value)
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while ($timer.Elapsed.TotalSeconds -lt 150) {
        $win = WindowRoot
        if ($win) {
            $item = $win.FindFirst($scope, $match)
            if ($item -and $item.Current.IsEnabled -and !$item.Current.IsOffscreen) { return $item }
        }
        if ($desktop.HasExited) { throw "Desktop exited before '$value'." }
        Start-Sleep -Milliseconds 160
    }
    throw "Desktop did not expose '$value'."
}
function Click([string]$id) {
    $item = WaitControl $id
    $item.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
}
function Confirm {
    # A native message box can be exposed as a top-level window or an owned child.
    $deadline = [DateTime]::UtcNow.AddSeconds(10)
    $yesMatch = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty, '6')
    do {
        $pidMatch = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $desktop.Id)
        foreach ($win in $root.FindAll([System.Windows.Automation.TreeScope]::Children, $pidMatch)) {
            $yes = $win.FindFirst($scope, $yesMatch)
            if ($yes) { $yes.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); return }
        }
        Start-Sleep -Milliseconds 80
    } until ([DateTime]::UtcNow -gt $deadline)
    throw 'Could not confirm the action.'
}
function CloseDesktop {
    $win = WindowRoot
    $win.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close()
    if (!$desktop.WaitForExit(10000)) { throw 'The window did not close.' }
}
try {
    $desktop = Start-Process -FilePath $exe -PassThru -WindowStyle Hidden
    Click new
    Click job
    Click room-Scouting
    Click pin
    $null = WaitControl 'Unpin prospect' -ByName
    Click room-Office
    Click seasonEnd
    Confirm
    Click retention
    # If ownership changes the GM, take one of the newly opened jobs.
    $deadline = [DateTime]::UtcNow.AddSeconds(120)
    do {
        $win = WindowRoot
        foreach ($id in 'job','freeAgency') {
            $match = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty, $id)
            $item = $win.FindFirst($scope, $match)
            if ($item -and $item.Current.IsEnabled) {
                $item.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
                if ($id -eq 'freeAgency') { $opened = $true }
                break
            }
        }
        Start-Sleep -Milliseconds 180
    } until ($opened -or [DateTime]::UtcNow -gt $deadline)
    if (!$opened) { throw 'Free agency did not open.' }
    Confirm
    Click resolve
    Click draft
    Confirm
    $picks = 0
    $deadline = [DateTime]::UtcNow.AddSeconds(150)
    do {
        $win = WindowRoot
        foreach ($id in 'pick','preseason') {
            $match = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty, $id)
            $item = $win.FindFirst($scope, $match)
            if ($item -and $item.Current.IsEnabled) {
                if ($id -eq 'preseason') { $campReached = $true; break }
                $item.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
                Confirm
                $picks++
                break
            }
        }
        Start-Sleep -Milliseconds 180
    } until ($campReached -or [DateTime]::UtcNow -gt $deadline)
    if (!$campReached) { throw 'Draft did not reach training camp.' }
    Click preseason
    Click camp
    Confirm
    Click next
    $null = WaitControl 'Week 1' -ByName
    $context = (WaitControl Context).Current.Name
    if ($context -notmatch '2027') { throw "Unexpected year after offseason: $context" }
    CloseDesktop
    $desktop = Start-Process -FilePath $exe -PassThru -WindowStyle Hidden
    Click load
    $null = WaitControl week
    if ((WaitControl Context).Current.Name -ne $context) { throw 'Different career state after relaunch.' }
    CloseDesktop
    Write-Output "Windows desktop controls passed through $picks club picks, camp and a saved relaunch: $context"
} finally {
    if ($desktop -and !$desktop.HasExited) { $desktop.Kill(); $desktop.WaitForExit() }
    $env:SUNDAY_PERSONNEL_SAVES = $oldSaves
    if ([IO.Path]::GetDirectoryName($isolated) -eq [IO.Path]::GetTempPath().TrimEnd('\') -and
        [IO.Path]::GetFileName($isolated) -like 'sunday-desktop-*' -and (Test-Path -LiteralPath $isolated)) {
        Remove-Item -LiteralPath $isolated -Recurse -Force
    }
}
