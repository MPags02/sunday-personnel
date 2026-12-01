New-Item -ItemType Directory -Path $isolated | Out-Null
Copy-Item -LiteralPath $fixture -Destination (Join-Path $isolated ($CareerID + '.career'))
function PressLabel($name) {
    $control = WaitControl $name -ByName
    $bounds = $control.Current.BoundingRectangle
    if (!(WindowRoot).Current.BoundingRectangle.Contains($bounds)) { throw "$name does not fit the window." }
    Write-Output "$name at $bounds"
    $control.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
}
function OpenMagnolia {
    PressLabel 'Trade this pick'
    SearchBoard 'Magnolia Forge'
    Click tradeCurrentPick
    $null = WaitControl 'Back to trade partners' -ByName
}
try {
    $desktop = [PrivateQaDesktop]::Game($env:SUNDAY_DRAFT_QUOTE_QA, $exe)
    Click load
    ResizeDesktop 760 545
    Click room-Scouting
    OpenMagnolia
    SearchBoard 'R1 #17'
    Click addTradeAsset
    $null = WaitControl removeTradeAsset
    SearchBoard 'R3 #81'
    Click addTradeAsset
    $null = WaitControl removeTradeAsset
    $null = WaitControl completeProposal
    $quote = (WaitControl Subtitle).Current.Name
    if ($quote -notmatch '#17' -or $quote -notmatch '#81') { throw 'The initial offer lacked both incoming picks.' }
    Write-Output $quote
    if ($Candidate) {
        PressLabel 'Pinned prospects (5)'
        $null = WaitControl 'Back to offer' -ByName
        SearchBoard 'Gabriel Archer'
        $takeaway = (WaitControl Detail).Current.Name
        if ($takeaway -notlike '*man coverage*') { throw "Missing filed coverage read ($takeaway)." }
        Write-Output $takeaway
        $skills = WaitControl 'Individual ratings' -ByName
        $skills.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern).Expand()
        $measurements = (WaitControl SnapChartFacts).Current.Name
        if ($measurements -notmatch '–') { throw 'Missing existing individual skill ranges.' }
        Write-Output $measurements
        PressLabel 'Back to offer'
        $null = WaitControl completeProposal
        if ((WaitControl Subtitle).Current.Name -ne $quote) { throw 'Terms changed while reading pinned prospects.' }
        Write-Output 'Returned to the complete offer with both picks.'
    } else {
        PressLabel 'Back to trade partners'
        PressLabel 'Back to draft board'
        SearchBoard 'Gabriel Archer'
        OpenMagnolia
        $terms = (WaitControl Subtitle).Current.Name
        if ($terms -notlike '*Receive*Choose assets*' -or $terms -match '#81') { throw "Did not reproduce lost terms ($terms)." }
        Write-Output $terms
    }
    CloseDesktop
} finally {
    if ($desktop -and !$desktop.HasExited) { $desktop.Kill(); $desktop.WaitForExit() }
    $env:SUNDAY_PERSONNEL_SAVES = $oldSaves
}
