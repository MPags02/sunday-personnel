New-Item -ItemType Directory -Path $isolated | Out-Null
Copy-Item -LiteralPath $fixture -Destination (Join-Path $isolated ($CareerID + '.career'))
function InvokeNamed($name) {
    $item = WaitControl $name -ByName
    $item.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
}
function ExpectLabel($name) {
    $element = WaitControl $name -ByName
    $bounds = $element.Current.BoundingRectangle
    Write-Output ($element.Current.Name + ' | y ' + $bounds.Top + ' to ' + $bounds.Bottom)
}
try {
    $desktop = [PrivateQaDesktop]::Game($env:SUNDAY_RETURN_QA, $exe)
    Click load
    ResizeDesktop 760 545
    Click room-Roster
    InvokeNamed 'Return depth'
    ExpectLabel 'KR1 · Coach selects'
    SearchBoard 'Mateo Hayes'
    Click setReturner
    ExpectLabel 'KR1 · Mateo Hayes'
    InvokeNamed 'Punt returns'
    ExpectLabel 'PR1 · Coach selects'
    SearchBoard 'Abraham Walden'
    Click setReturner
    ExpectLabel 'PR1 · Abraham Walden'
    InvokeNamed 'Kick returns'
    ExpectLabel 'KR1 · Mateo Hayes'
    Click clearReturner
    ExpectLabel 'KR1 · Coach selects'
    InvokeNamed 'Punt returns'
    ExpectLabel 'PR1 · Abraham Walden'
} finally {
    if ($desktop -and !$desktop.HasExited) { $desktop.Kill(); $desktop.WaitForExit() }
    $env:SUNDAY_PERSONNEL_SAVES = $oldSaves
}
