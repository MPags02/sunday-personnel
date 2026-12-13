param([Parameter(Mandatory)][string]$Executable, [string]$ResumeExecutable = $Executable)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
$exe = (Resolve-Path $Executable).Path
$resumeExe = (Resolve-Path $ResumeExecutable).Path
$isolated = Join-Path ([IO.Path]::GetTempPath()) ('sunday-desktop-' + [Guid]::NewGuid())
$oldSaves = $env:SUNDAY_PERSONNEL_SAVES
$env:SUNDAY_PERSONNEL_SAVES = $isolated
$scope = [System.Windows.Automation.TreeScope]::Descendants
$root = [System.Windows.Automation.AutomationElement]::RootElement
function WindowRoot {
    $pidMatch = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $desktop.Id)
    $title = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::NameProperty, 'Sunday Personnel')
    $root.FindFirst([System.Windows.Automation.TreeScope]::Children, [System.Windows.Automation.AndCondition]::new($pidMatch, $title))
}
function ResizeDesktop([double]$width, [double]$height) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $lastState = 'No main window'
    while ($timer.Elapsed.TotalSeconds -lt 10) {
        $owner = WindowRoot
        if ($owner -and $owner.Current.IsEnabled) {
            $windowPattern = $owner.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern)
            $state = $windowPattern.Current.WindowVisualState
            $lastState = [string]$windowPattern.Current.WindowInteractionState
            if ($state -ne [System.Windows.Automation.WindowVisualState]::Normal) {
                $windowPattern.SetWindowVisualState([System.Windows.Automation.WindowVisualState]::Normal)
            } else {
                $transform = $owner.GetCurrentPattern([System.Windows.Automation.TransformPattern]::Pattern)
                if ($transform.Current.CanResize) {
                    try { $transform.Resize($width, $height); return }
                    catch [System.Management.Automation.MethodInvocationException] { $lastState = $_.Exception.Message }
                }
            }
        }
        Start-Sleep -Milliseconds 100
    }
    throw "Could not resize the game window to $width by $height. Last state: $lastState"
}
function WaitControl([string]$value, [switch]$ByName, [switch]$IncludeDisabled) {
    $property = if ($ByName) { [System.Windows.Automation.AutomationElement]::NameProperty } else { [System.Windows.Automation.AutomationElement]::AutomationIdProperty }
    $match = [System.Windows.Automation.PropertyCondition]::new($property, $value)
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $pidMatch = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $desktop.Id)
    while ($timer.Elapsed.TotalSeconds -lt 150) {
        foreach ($win in $root.FindAll([System.Windows.Automation.TreeScope]::Children, $pidMatch)) {
            $item = $win.FindFirst($scope, $match)
            if ($item -and ($IncludeDisabled -or $item.Current.IsEnabled) -and !$item.Current.IsOffscreen) { return $item }
        }
        if ($desktop.HasExited) { throw "Desktop exited before '$value'." }
        Start-Sleep -Milliseconds 160
    }
    throw "Desktop did not expose '$value'."
}
function SaveScreenshot($element, [string]$name) {
    # Kept for the workflow's desktop screenshot artifact. A failed capture never fails the run.
    try {
        Add-Type -AssemblyName System.Drawing
        $folder = Join-Path $(if ($env:RUNNER_TEMP) { $env:RUNNER_TEMP } else { [IO.Path]::GetTempPath() }) 'desktop-screenshots'
        $null = New-Item -ItemType Directory -Force -Path $folder
        $bounds = $element.Current.BoundingRectangle
        $bitmap = [System.Drawing.Bitmap]::new([int][Math]::Ceiling($bounds.Width), [int][Math]::Ceiling($bounds.Height))
        $graphics = [System.Drawing.Graphics]::FromImage($bitmap)
        $graphics.CopyFromScreen([int]$bounds.X, [int]$bounds.Y, 0, 0, $bitmap.Size)
        $bitmap.Save((Join-Path $folder "$name.png"), [System.Drawing.Imaging.ImageFormat]::Png)
        $graphics.Dispose(); $bitmap.Dispose()
    } catch { Write-Host "Screenshot $name was not saved: $($_.Exception.Message)" }
}
function Click([string]$id) {
    $item = WaitControl $id
    $item.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
}
function SearchBoard([string]$query) {
    $box = WaitControl Filter
    $box.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue($query)
}
function ChooseBoardOption([string]$id,[string]$value,[switch]$IfOffered) {
    $combo = WaitControl $id
    $expand = $combo.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
    $expand.Expand()
    $byName = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::NameProperty, $value)
    $byType = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::ListItem)
    $choice = [System.Windows.Automation.AndCondition]::new($byName, $byType)
    # An option the row may not carry is looked for briefly, and its absence is reported instead of failing.
    $deadline = [DateTime]::UtcNow.AddSeconds($(if ($IfOffered) { 2 } else { 10 }))
    do {
        $entry = $combo.FindFirst($scope,$choice)
        if ($entry) {
            $entry.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
            # Filing a role replaces the selector. Persistent board filters keep their popup.
            if ($id -ne 'prospect-board-role' -and $expand.Current.ExpandCollapseState -eq [System.Windows.Automation.ExpandCollapseState]::Expanded) { $expand.Collapse() }
            if ($IfOffered) { return $true }
            return
        }
        Start-Sleep -Milliseconds 100
    } until ([DateTime]::UtcNow -gt $deadline)
    if ($IfOffered) {
        if ($expand.Current.ExpandCollapseState -eq [System.Windows.Automation.ExpandCollapseState]::Expanded) { $expand.Collapse() }
        return $false
    }
    throw "Missing board option '$value'."
}
function Confirm([switch]$DraftNotes, [switch]$RecoveryNotice) {
    # A damaged save must finish loading its backup before the recovery notice can appear.
    $waitSeconds = if ($RecoveryNotice) { 150 } else { 10 }
    $deadline = [DateTime]::UtcNow.AddSeconds($waitSeconds)
    $buttonID = if ($RecoveryNotice) { '2' } else { '6' }
    $yesMatch = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty, $buttonID)
    do {
        $pidMatch = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $desktop.Id)
        foreach ($win in $root.FindAll([System.Windows.Automation.TreeScope]::Children, $pidMatch)) {
            $yes = $win.FindFirst($scope, $yesMatch)
            if ($yes) {
                if ($DraftNotes) {
                    foreach ($field in 'rationale','openQuestion') {
                        $byID = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty, $field)
                        $box = $win.FindFirst($scope, $byID)
                        if (!$box) { throw "Draft card is missing $field." }
                        $box.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern).SetValue("Filed in the Windows draft room.")
                    }
                }
                $yes.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
                return
            }
        }
        Start-Sleep -Milliseconds 80
    } until ([DateTime]::UtcNow -gt $deadline)
    if ($RecoveryNotice) { throw 'The restored career did not display its recovery notice.' }
    throw 'Could not confirm the action.'
}
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public static class CareerFileInput {
    private delegate bool Visitor(IntPtr window, IntPtr state);
    [DllImport("user32.dll")] private static extern bool EnumWindows(Visitor visit, IntPtr state);
    [DllImport("user32.dll")] private static extern bool EnumChildWindows(IntPtr window, Visitor visit, IntPtr state);
    [DllImport("user32.dll")] private static extern uint GetWindowThreadProcessId(IntPtr window, out int process);
    [DllImport("user32.dll")] private static extern int GetDlgCtrlID(IntPtr window);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] private static extern int GetClassName(IntPtr window, StringBuilder text, int count);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] private static extern int GetWindowText(IntPtr window, StringBuilder text, int count);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] private static extern IntPtr SendMessage(IntPtr window, int message, IntPtr first, IntPtr second);
    [DllImport("user32.dll", EntryPoint="SendMessageW", CharSet=CharSet.Unicode)] private static extern IntPtr ReadText(IntPtr window, int message, IntPtr count, StringBuilder text);
    [DllImport("user32.dll")] private static extern bool PostMessage(IntPtr window, uint message, IntPtr first, IntPtr second);
    public static string Diagnostics;
    public static bool SelectFile(int process, string path) {
        var seen = new List<string>();
        bool submitted = false;
        EnumWindows(delegate(IntPtr dialog, IntPtr unused) {
            int owner;
            GetWindowThreadProcessId(dialog, out owner);
            if (owner != process) return true;
            var title = new StringBuilder(120);
            GetWindowText(dialog, title, title.Capacity);
            if (title.Length > 0) seen.Add(title.ToString());
            if (title.ToString() != "Import career" && title.ToString() != "Export career") return true;
            EnumChildWindows(dialog, delegate(IntPtr item, IntPtr state) {
                var name = new StringBuilder(80);
                GetClassName(item, name, name.Capacity);
                if (name.ToString() != "Edit") return true;
                int id = GetDlgCtrlID(item);
                seen.Add("Edit " + id);
                if (id != 1001 && id != 1148 && id != 1152) return true;
                SendMessage(item, 0x00B1, IntPtr.Zero, new IntPtr(-1));
                // The native Open dialog can resolve an unquoted filename against its current folder.
                string typed = title.ToString() == "Import career" ? "\"" + path + "\"" : path;
                foreach (char value in typed) SendMessage(item, 0x0102, new IntPtr((int)value), IntPtr.Zero);
                var actual = new StringBuilder(typed.Length + 4);
                ReadText(item, 0x000D, new IntPtr(actual.Capacity), actual);
                if (actual.ToString() != typed) return true;
                submitted = PostMessage(dialog, 0x0111, new IntPtr(1), IntPtr.Zero);
                return !submitted;
            }, IntPtr.Zero);
            return !submitted;
        }, IntPtr.Zero);
        Diagnostics = String.Join(", ", seen);
        return submitted;
    }
}
"@
function PickCareerFile([string]$path) {
    $deadline = [DateTime]::UtcNow.AddSeconds(20)
    do {
        if ([CareerFileInput]::SelectFile($desktop.Id, $path)) { return }
        Start-Sleep -Milliseconds 150
    } until ([DateTime]::UtcNow -gt $deadline)
    throw "No native filename field accepted the path. Windows: $([CareerFileInput]::Diagnostics)"
}
function CloseDesktop {
    $win = WindowRoot
    $win.GetCurrentPattern([System.Windows.Automation.WindowPattern]::Pattern).Close()
    if (!$desktop.WaitForExit(30000)) { throw 'The window did not close after finishing the current action.' }
}
try {
    $desktop = Start-Process -FilePath $exe -PassThru -WindowStyle Hidden
    $null = WaitControl 'Light mode' -ByName
    Click Theme
    $null = WaitControl 'Dark mode' -ByName
    Click new
    CloseDesktop
    $desktop = Start-Process -FilePath $exe -PassThru -WindowStyle Hidden
    Click load
    $null = WaitControl 'Inspect the job' -ByName
    $jobSize = (WindowRoot).Current.BoundingRectangle
    ResizeDesktop 760 545
    $jobs = WaitControl Entries
    $comparison = $jobs.GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern)
    if ($comparison.Current.RowCount -ne 3 -or $comparison.Current.ColumnCount -ne 5) { throw 'The job board must compare all three offers.' }
    foreach ($row in 0..2) {
        $last = $comparison.GetItem($row, 4).Current
        if ($last.IsOffscreen -or $last.BoundingRectangle.Right -gt $jobs.Current.BoundingRectangle.Right + 1) { throw 'Cap room is offscreen in the job comparison.' }
    }
    ResizeDesktop $jobSize.Width $jobSize.Height
    (WaitControl 'Inspect the job' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $null = WaitControl 'Back to job offers' -ByName
    # An interview roster player's game log opens before a job and leads back to the interview (#416).
    $interviewGrid = WaitControl Entries
    $dataItem = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::DataItem)
    $logButton = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty, 'player-game-log')
    $openedLog = $false
    foreach ($candidate in $interviewGrid.FindAll($scope, $dataItem)) {
        $candidate.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
        if (!(WindowRoot).FindFirst($scope, [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty, 'player-files'))) { continue }
        # A player whose only film is this preseason has no season line or game log yet; the next candidate is tried.
        if (!(ChooseBoardOption player-files 'Season statistics' -IfOffered)) { continue }
        Start-Sleep -Milliseconds 300
        $button = (WindowRoot).FindFirst($scope, $logButton)
        if ($button) {
            $button.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
            $openedLog = $true
            break
        }
    }
    if (!$openedLog) { throw 'No interview roster player offered a game log.' }
    (WaitControl 'Back to player file' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $null = WaitControl 'Back to job offers' -ByName
    Click job
    Click 'room-Trade calls'
    SearchBoard 'Trade partner'
    $build = WaitControl 'Build trade' -ByName
    $build.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    Click addTradeAsset
    $null = WaitControl removeTradeAsset
    Click removeTradeAsset
    Click room-Roster
    $veteran = (WaitControl FamilyName).Current.Name
    if ((WaitControl HeroPortrait).Current.Name -ne "$veteran portrait") { throw 'Roster card portrait did not match the selected player.' }
    ChooseBoardOption player-files 'Career history'
    $rosterGrid = WaitControl Entries
    $rosterItem = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::DataItem)
    $foundSeason = $false
    foreach ($athlete in $rosterGrid.FindAll($scope, $rosterItem)) {
        $athlete.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
        ChooseBoardOption player-files 'Career history'
        $notes = (WaitControl ReportScroll).FindAll($scope, [System.Windows.Automation.Condition]::TrueCondition)
        if ($notes | Where-Object { $_.Current.AutomationId -like 'player-file-note-*' -and $_.Current.Name -match '^2025 · [^\r\n]+\r?\n' }) {
            $foundSeason = $true
            break
        }
    }
    if (!$foundSeason) { throw 'The opening roster showed no returning veteran with a dated 2025 season.' }
    ChooseBoardOption player-files 'Player profile'
    $owner = WindowRoot
    $beforeOffer = $owner.Current.BoundingRectangle
    ResizeDesktop 760 545
    Click 'room-Free agents'
    $marketGrid = (WaitControl Entries).GetCurrentPattern([System.Windows.Automation.GridPattern]::Pattern)
    $wholeMarket = $marketGrid.Current.RowCount
    ChooseBoardOption MarketPosition 'S'
    $atSafety = $marketGrid.Current.RowCount
    if ($atSafety -lt 1 -or $atSafety -ge $wholeMarket) { throw "Expected only safeties in the free-agent list." }
    ChooseBoardOption MarketPosition 'All positions'
    if ($marketGrid.Current.RowCount -ne $wholeMarket) { throw "Clearing the position filter lost available free agents." }
    Click offer
    $impact = WaitControl 'offer-cap-impact'
    $deadline = [DateTime]::UtcNow.AddSeconds(10)
    while ($impact.Current.Name -notmatch '[0-9]{4} cap charge' -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 75 }
    if ($impact.Current.Name -notmatch '[0-9]{4} cap charge' -or $impact.Current.IsOffscreen) { throw 'Missing the live cap charge before submission.' }
    # Windows keeps an owned modal on screen even when its owner is partly offscreen.
    $dialog = $impact
    $walker = [System.Windows.Automation.TreeWalker]::ControlViewWalker
    while ($dialog -and $dialog.Current.ControlType -ne [System.Windows.Automation.ControlType]::Window) {
        $dialog = $walker.GetParent($dialog)
    }
    if (!$dialog -or $dialog.Current.Name -notlike 'Make offer*') { throw 'Cap forecast did not belong to the active offer window.' }
    $dialogBounds = $dialog.Current.BoundingRectangle
    foreach ($name in 'Annual salary ($ millions)','Years','Total guaranteed ($ millions)','Release if signed','Submit bid','Review cap charges','Cancel') {
        $match = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::NameProperty,$name)
        $field = $dialog.FindFirst($scope,$match)
        if (!$field -or $field.Current.IsOffscreen) { throw "Missing visible contract control '$name'." }
        $bounds = $field.Current.BoundingRectangle
        if ($bounds.Height -lt 12 -or !$dialogBounds.Contains($bounds)) {
            throw "Contract control '$name' needs scrolling in the minimum window. Control $bounds, offer $dialogBounds."
        }
    }
    $years = (WaitControl 'offer-years').GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
    $years.SetValue('8')
    $null = WaitControl 'Choose a contract length of 1–7 years.' -ByName
    if ((WaitControl 'Submit bid' -ByName -IncludeDisabled).Current.IsEnabled) { throw 'An invalid term retained the previous offer approval.' }
    (WaitControl 'Cancel' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    ResizeDesktop $beforeOffer.Width $beforeOffer.Height
    Click room-Scouting
    ChooseBoardOption PositionFilter QB
    ChooseBoardOption BoardSort 'Board role grade'
    if ((WaitControl CardBio).Current.Name -notmatch '^QB ') { throw 'Position selector did not filter the board.' }
    SearchBoard 'QB'
    $first = (WaitControl FamilyName).Current.Name
    $report = (WaitControl ReportScroll).GetCurrentPattern([System.Windows.Automation.ScrollPattern]::Pattern)
    $roleID = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty,'prospect-board-role')
    foreach ($percent in 0,10,20,30,40,50,60,70,80,90,100) {
        if ($report.Current.VerticallyScrollable) { $report.SetScrollPercent(-1,$percent) }
        $roleBox = (WindowRoot).FindFirst($scope,$roleID)
        if ($roleBox -and !$roleBox.Current.IsOffscreen) { break }
    }
    $roleBox = WaitControl 'prospect-board-role'
    $default = $roleBox.GetCurrentPattern([System.Windows.Automation.SelectionPattern]::Pattern).Current.GetSelection()[0].Current.Name
    $alternate = if ($default -like '*Vertical passer') { 'Timing passer' } else { 'Vertical passer' }
    ChooseBoardOption 'prospect-board-role' $alternate
    $null = WaitControl 'prospect-board-role'
    if ((WaitControl 'prospect-board-role').GetCurrentPattern([System.Windows.Automation.SelectionPattern]::Pattern).Current.GetSelection()[0].Current.Name -ne $alternate) {
        throw 'The prospect did not retain the selected board role.'
    }
    $report.SetScrollPercent(-1,0)
    Click compare
    $grid = WaitControl Entries
    $byType = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::DataItem)
    $players = $grid.FindAll($scope, $byType)
    if ($players.Count -lt 2) { throw 'Expected multiple quarterbacks.' }
    # Sorting deliberately keeps the previous player selected at his new rank.
    $second = $first
    $originalRow = $players | Where-Object {
        $_.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected
    } | Select-Object -First 1
    foreach ($player in $players) {
        if ($player.Equals($originalRow)) { continue }
        $selection = $player.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern)
        if (!$selection.Current.IsSelected) {
            $selection.Select()
            $null = WaitControl 'Prospect comparison' -ByName
            $second = (WaitControl 'comparison-selected-name').Current.Name
            if ($second -ne $first) { break }
        }
    }
    if ($second -eq $first -or (WaitControl 'comparison-reference-name').Current.Name -ne $first -or
        (WaitControl 'comparison-reference-portrait').Current.Name -ne "$first portrait" -or
        (WaitControl 'comparison-selected-portrait').Current.Name -ne "$second portrait") { throw 'Comparison did not show the two selected player cards.' }
    foreach ($side in 'reference','selected') {
        $certainty = WaitControl ('comparison-' + $side + '-role-confidence')
        if ($certainty.Current.Name -notmatch ' · (Limited evidence|Developing|Well supported)$' -or
            !(WaitControl ReportScroll).Current.BoundingRectangle.Contains($certainty.Current.BoundingRectangle)) {
            throw 'Both role-confidence readings must fit on the first comparison screen.'
        }
    }
    Click project-passer
    $caption = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::NameProperty, 'Passing outlook')
    $pidMatch = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ProcessIdProperty, $desktop.Id)
    $modal = [System.Windows.Automation.AndCondition]::new($caption, $pidMatch)
    $deadline = [DateTime]::UtcNow.AddSeconds(15)
    do {
        $report = $root.FindFirst($scope,$modal)
        if ($report) { break }
        Start-Sleep -Milliseconds 100
    } until ([DateTime]::UtcNow -gt $deadline)
    if (!$report) { throw 'The quarterback comparison window did not open.' }
    # The dialog's window can be found before WPF has laid out and shown its content, when every row
    # still reads as offscreen. Wait for each row; one that stays offscreen is below the fold.
    foreach ($label in 'Net yards / passing play','Sacks / 100 dropbacks','Scrambles / 100 dropbacks · yards per scramble','Second read / 100 · throws / pressures','Back to board') {
        $match = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::NameProperty,$label)
        $deadline = [DateTime]::UtcNow.AddSeconds(10)
        do {
            $item = $report.FindFirst($scope,$match)
            if ($item -and !$item.Current.IsOffscreen) { break }
            Start-Sleep -Milliseconds 100
        } until ([DateTime]::UtcNow -gt $deadline)
        if (!$item -or $item.Current.IsOffscreen) {
            SaveScreenshot $report 'quarterback-comparison-failure'
            $where = if ($item) { $item.Current.BoundingRectangle } else { 'missing' }
            throw "Quarterback comparison should show $label before scrolling. Row: $where. Window: $($report.Current.BoundingRectangle)."
        }
    }
    SaveScreenshot $report 'quarterback-comparison'
    $item.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    if ((WaitControl 'comparison-selected-name').Current.Name -ne $second) { throw 'Passing comparison lost the board selection.' }
    Click compare
    Click pin
    $null = WaitControl 'Unpin prospect' -ByName
    Click Shortlist
    if ((WaitControl BoardCount).Current.Name -notmatch '^1 of ') { throw 'Pinned filter did not narrow the list.' }
    $boardBounds = (WindowRoot).Current.BoundingRectangle
    ResizeDesktop 760 545
    ChooseBoardOption CompactBoardList Scouted
    $null = WaitControl 'No available prospects with filed reports' -ByName
    ChooseBoardOption CompactBoardList Pinned
    $depth = WaitControl prospect-position-depth
    $viewport = (WaitControl ReportScroll).Current.BoundingRectangle
    $disclosure = $depth.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern)
    if (!$viewport.Contains($depth.Current.BoundingRectangle) -or $disclosure.Current.ExpandCollapseState -ne 'Collapsed') {
        throw 'Current position depth should be visible and initially closed on a compact prospect card.'
    }
    $disclosure.Expand()
    $disclosure.Collapse()
    ResizeDesktop $boardBounds.Width $boardBounds.Height
    Click scout-player
    Click film
    $null = WaitControl "Scout’s evidence" -ByName
    if ((WaitControl Status).Current.Name -notmatch 'Report filed') { throw 'Film assignment did not report the new range.' }
    Click individual-ratings
    $null = WaitControl 'Individual skill projections' -ByName
    $null = WaitControl 'Ball placement' -ByName
    $null = WaitControl 'Wide ranges are public tape. Scouting narrows them.' -ByName
    Click individual-ratings
    Click scout-player
    Click interview
    if ((WaitControl Status).Current.Name -notmatch 'Report filed') { throw 'Interview report was not filed.' }
    Click Scouted
    Click pin
    $null = WaitControl 'Pin prospect' -ByName
    if ((WaitControl BoardCount).Current.Name -notmatch '^1 of ' -or (WaitControl FamilyName).Current.Name -ne $second) {
        throw 'The studied QB should stay on the scouted list after unpinning.'
    }
    Click pin
    $null = WaitControl 'Unpin prospect' -ByName
    Click Scouted
    SearchBoard 'no matching athlete 99999'
    Click reset-board
    $null = WaitControl compare
    ChooseBoardOption PositionFilter WR
    Click room-Office
    (WaitControl 'Advance several weeks' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $null = WaitControl 'Advance calendar' -ByName
    Click calendarPreference
    SearchBoard 'Scouting time'
    Click calendarPreference
    (WaitControl 'Four weeks' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    (WaitControl 'Scout prospect' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    if ((WaitControl FamilyName).Current.Name -ne $second -or (WaitControl CardBio).Current.Name -notmatch '^QB ') {
        throw 'Calendar did not open the pinned QB across the saved receiver filter.'
    }
    Click room-Office
    Click seasonEnd
    Confirm
    $null = WaitControl retention
    Click room-Film
    (WaitControl 'Box score' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    SearchBoard 'Gross passing yards'
    (WaitControl 'Watch contributing plays' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $null = WaitControl 'Back to box score' -ByName
    $filmWindow = WindowRoot
    $normalSize = $filmWindow.Current.BoundingRectangle
    ResizeDesktop 760 545
    $gridBounds = (WaitControl Entries).Current.BoundingRectangle
    if ($gridBounds.Height -lt 80 -or $gridBounds.Bottom -gt $filmWindow.Current.BoundingRectangle.Bottom) {
        throw 'The film heading pushed the play list outside the smallest supported window.'
    }
    (WaitControl 'Back to box score' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $null = WaitControl 'All plays' -ByName
    $matchup = $null
    foreach ($stat in 'Pressured dropbacks','Extra blocker pickups','Deep safety assignments','Checkdowns defended','Passes defended') {
        SearchBoard $stat
        $detail = (WaitControl Detail).Current.Name
        if ($detail.StartsWith($stat) -and $detail -match '[1-9][0-9]* contributing plays?') { $matchup = $stat; break }
    }
    if (!$matchup) { throw 'No charted matchup was available in either the passing or coverage totals.' }
    (WaitControl 'Watch contributing plays' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $null = WaitControl 'Time' -ByName
    ResizeDesktop $normalSize.Width $normalSize.Height
    $headerMatch = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::HeaderItem)
    $filmGrid = WaitControl Entries
    $deadline = [DateTime]::UtcNow.AddSeconds(5)
    while ($filmGrid.FindAll($scope,$headerMatch).Count -lt 4 -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 80 }
    ResizeDesktop 760 545
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        $headers = @($filmGrid.FindAll($scope,$headerMatch) | Where-Object { $_.Current.Name -and !$_.Current.IsOffscreen })
        $widths = @($headers | ForEach-Object { $_.Current.BoundingRectangle.Width })
        $widthUsed = ($widths | Measure-Object -Sum).Sum
        $gridWidth = $filmGrid.Current.BoundingRectangle.Width
        if ($headers.Count -eq 3 -and $widthUsed -gt $gridWidth * 0.85 -and $widthUsed -le $gridWidth + 1) { break }
        Start-Sleep -Milliseconds 80
    } until ($timer.Elapsed.TotalSeconds -gt 5)
    if ($headers.Count -ne 3 -or $widthUsed -le $gridWidth * 0.85 -or $widthUsed -gt $gridWidth + 1) {
        throw "The film columns lost the players' names after resizing. Column widths $widths, grid $gridWidth."
    }
    ResizeDesktop $normalSize.Width $normalSize.Height
    Click room-Office
    Click retention
    # If ownership changes the GM, take one of the newly opened jobs.
    $deadline = [DateTime]::UtcNow.AddSeconds(120)
    do {
        $win = WindowRoot
        foreach ($id in 'job','freeAgency') {
            $match = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty, $id)
            $item = $win.FindFirst($scope, $match)
            if ($item -and $item.Current.IsEnabled) {
                if ($id -eq 'freeAgency') { $inRetention = $true; break }
                $item.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
                break
            }
        }
        Start-Sleep -Milliseconds 180
    } until ($inRetention -or [DateTime]::UtcNow -gt $deadline)
    if (!$inRetention) { throw 'Retention did not open.' }
    Click room-Roster
    ResizeDesktop 760 545
    ChooseBoardOption player-files 'Development'
    $finding = (WaitControl player-file-note-1).Current.BoundingRectangle
    $viewport = (WaitControl ReportScroll).Current.BoundingRectangle
    if ($finding.Top -lt $viewport.Top -or $finding.Bottom -gt $viewport.Bottom) {
        throw 'The latest development finding requires scrolling in the compact player file.'
    }
    ChooseBoardOption player-files 'Player profile'
    $null = WaitControl release
    Click room-Office
    (WaitControl 'Review expiring contracts' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $null = WaitControl 'Back to office' -ByName
    ResizeDesktop 760 545
    $backBounds = (WaitControl 'Back to office' -ByName).Current.BoundingRectangle
    $headingBounds = (WaitControl Heading).Current.BoundingRectangle
    $subtitleBounds = (WaitControl Subtitle).Current.BoundingRectangle
    if ($backBounds.Left -lt $headingBounds.Right - 1 -or $backBounds.Top -ge $subtitleBounds.Bottom) {
        throw 'A single back action took a separate row beside a short retention heading.'
    }
    if ((WaitControl Subtitle).Current.Name -notlike 'No expiring contracts*') {
        $null = WaitControl CompactName
        if ((WaitControl Subtitle).Current.Name -like '*Franchise tag: Available*') {
            $quote = WaitControl FranchiseTag
            $view = (WaitControl ReportScroll).Current.BoundingRectangle
            if (!$view.Contains($quote.Current.BoundingRectangle) -or $quote.Current.Name -notmatch 'guaranteed') {
                throw 'The complete tender and signing budget must fit on the first compact contract view.'
            }
        }
        $listBottom = (WaitControl Entries).Current.BoundingRectangle.Bottom
        $button = (WaitControl focus).Current.BoundingRectangle
        if ($button.Bottom -gt $listBottom -or $button.Height -lt 26) {
            throw 'Review contract requires scrolling on entry at minimum window size.'
        }
    }
    ResizeDesktop $normalSize.Width $normalSize.Height
    (WaitControl 'Back to office' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    Click freeAgency
    Confirm
    Click resolve
    Click draft
    Confirm
    $null = WaitControl 'Draft tracker' -ByName
    $buttons = (WindowRoot).FindAll($scope, [System.Windows.Automation.PropertyCondition]::new(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty, [System.Windows.Automation.ControlType]::Button))
    $clockOffer = $buttons | Where-Object { $_.Current.Name -eq 'Trade this pick' -or $_.Current.Name -like 'Offer from *' } | Select-Object -First 1
    if (!$clockOffer) { throw 'Missing trade decision on the draft board.' }
    if ($clockOffer.Current.IsOffscreen) { throw 'Offering the current pick requires scrolling.' }
    $incomingOffer = $clockOffer.Current.Name -like 'Offer from *'
    $clockOffer.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    if ($incomingOffer) {
        $null = WaitControl 'Keep our pick' -ByName
        $null = WaitControl 'Accept trade' -ByName
        (WaitControl 'Build a different trade' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    }
    $null = WaitControl tradeCurrentPick
    $offering = (WaitControl Subtitle).Current.Name -replace '^Offering ', ''
    Click tradeCurrentPick
    $returnToPartners = WaitControl 'Back to trade partners' -ByName
    if (!$offering.Contains('#') -or !(WaitControl Subtitle).Current.Name.Contains($offering)) {
        throw 'The proposal did not include the selection on the clock.'
    }
    $returnToPartners.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    (WaitControl 'Back to draft board' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $picks = 0
    $deadline = [DateTime]::UtcNow.AddSeconds(150)
    do {
        $win = WindowRoot
        foreach ($id in 'pick','preseason') {
            $match = [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty, $id)
            $item = $win.FindFirst($scope, $match)
            if ($item -and $item.Current.IsEnabled) {
                if ($id -eq 'preseason') { $campReached = $true; break }
                $clock = (WaitControl Subtitle).Current.Name
                if ($picks -eq 0) {
                    $firstPickName = (WaitControl FamilyName).Current.Name
                    if ($clock -notmatch 'guaranteed' -or $clock -notmatch '(Next club pick|Final club pick)') {
                        throw "Draft clock omitted contract terms or the next club pick: $clock"
                    }
                }
                $item.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
                Confirm -DraftNotes:($picks -eq 0)
                $change = [DateTime]::UtcNow.AddSeconds(30)
                do {
                    $win = WindowRoot
                    $label = $win.FindFirst($scope, [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty, 'Subtitle'))
                    if ($label -and $label.Current.Name -ne $clock) { break }
                    $status = $win.FindFirst($scope, [System.Windows.Automation.PropertyCondition]::new([System.Windows.Automation.AutomationElement]::AutomationIdProperty, 'Status'))
                    if ($status -and $status.Current.Name -eq 'This prospect is unavailable.') { throw "The board offered an unavailable prospect at $clock." }
                    Start-Sleep -Milliseconds 100
                } until ([DateTime]::UtcNow -gt $change)
                if (!$label -or $label.Current.Name -eq $clock) { throw "Draft clock did not advance after $clock." }
                $picks++
                break
            }
        }
        Start-Sleep -Milliseconds 180
    } until ($campReached -or [DateTime]::UtcNow -gt $deadline)
    if (!$campReached) { throw 'Draft did not reach training camp.' }
    Click room-Scouting
    (WaitControl 'Draft tracker' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $null = WaitControl 'All selections' -ByName
    SearchBoard $firstPickName
    if ((WaitControl Detail).Current.Name -notmatch 'Filed in the Windows draft room') {
        throw "The draft tracker lost the original report for $firstPickName."
    }
    Click room-Office
    Click preseason
    Click room-Cutdown
    $null = WaitControl 'Opening roster' -ByName
    Click camp
    Confirm
    Click next
    $null = WaitControl 'Week 1' -ByName
    $context = (WaitControl Context).Current.Name
    if ($context -notmatch '2027') { throw "Unexpected year after offseason: $context" }
    CloseDesktop
    $records = @(Get-ChildItem -LiteralPath $isolated -File -Filter '*.career')
    if ($records.Count -ne 1) { throw 'Expected a single isolated playtest career.' }
    $record = $records[0].FullName
    if ([IO.Path]::GetDirectoryName($record) -ne [IO.Path]::GetFullPath($isolated)) { throw 'Unexpected playtest save path.' }
    $savedHash = (Get-FileHash -LiteralPath $record).Hash
    $portable = Join-Path ([IO.Path]::GetTempPath()) ('sunday-transfer-' + [Guid]::NewGuid() + '.career')
    $desktop = Start-Process -FilePath $resumeExe -PassThru -WindowStyle Hidden
    $null = WaitControl 'Dark mode' -ByName
    Click Theme
    $null = WaitControl 'Light mode' -ByName
    Click export
    PickCareerFile $portable
    $deadline = [DateTime]::UtcNow.AddSeconds(30)
    while (!(Test-Path -LiteralPath $portable) -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 120 }
    if ((Get-FileHash -LiteralPath $portable).Hash -ne $savedHash) { throw 'The file picker exported a different checkpoint.' }
    Click import
    PickCareerFile $portable
    $null = WaitControl 'Career already saved' -ByName
    Click shelf
    Click import
    PickCareerFile $portable
    Click installImport
    $null = WaitControl week
    if ((WaitControl Context).Current.Name -ne $context) { throw 'Different career state after relaunch.' }
    CloseDesktop
    if ((Get-FileHash -LiteralPath $record).Hash -ne $savedHash) { throw 'Opening the career changed its saved decisions.' }
    [IO.File]::WriteAllBytes($record, [byte[]]@(0))
    $desktop = Start-Process -FilePath $resumeExe -PassThru -WindowStyle Hidden
    Click load
    Confirm -RecoveryNotice
    if ((WaitControl Status).Current.Name -notlike '*previous save*Training camp*') { throw 'The recovery notice did not identify the restored camp save.' }
    Click room-Standings
    (WaitControl 'GM career' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    Click retire
    Confirm
    $null = WaitControl 'Career archive' -ByName
    if ((WaitControl Context).Current.Name -notlike '*Retired') { throw 'The archived club still shows active-office controls.' }
    Click room-History
    $null = WaitControl 'League history' -ByName
    (WaitControl 'Open season' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    (WaitControl 'League leaders' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $null = WaitControl 'Season' -ByName
    if ((WaitControl Heading).Current.Name -ne 'Passing yards') { throw 'The historical season did not open its passing leaderboard.' }
    # The record book has four columns, one more than the generic history widths.
    Click room-History
    (WaitControl 'Record book' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $null = WaitControl 'Total' -ByName
    Click room-Archive
    SearchBoard '2026 Championship'
    (WaitControl 'Open game film' -ByName).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $null = WaitControl 'Back to film archive' -ByName
    if ((WaitControl Subtitle).Current.Name -notlike '2026*Championship*') { throw 'The year and playoff round did not find the championship film.' }
    CloseDesktop
    $archivedHash = (Get-FileHash -LiteralPath $record).Hash
    $desktop = Start-Process -FilePath $resumeExe -PassThru -WindowStyle Hidden
    $null = WaitControl 'Open career archive' -ByName
    Click load
    $null = WaitControl 'Career archive' -ByName
    CloseDesktop
    if ((Get-FileHash -LiteralPath $record).Hash -ne $archivedHash) { throw 'Reopening changed the archived save.' }
    Write-Output "Windows desktop controls passed through $picks club picks, camp, a saved relaunch and retirement: $context"
} finally {
    if ($desktop -and !$desktop.HasExited) { $desktop.Kill(); $desktop.WaitForExit() }
    $env:SUNDAY_PERSONNEL_SAVES = $oldSaves
    if ($portable -and [IO.File]::Exists($portable)) { [IO.File]::Delete($portable) }
    if ([IO.Path]::GetDirectoryName($isolated) -eq [IO.Path]::GetTempPath().TrimEnd('\') -and
        [IO.Path]::GetFileName($isolated) -like 'sunday-desktop-*' -and (Test-Path -LiteralPath $isolated)) {
        $releaseDeadline = [DateTime]::UtcNow.AddSeconds(4)
        do {
            try { Remove-Item -LiteralPath $isolated -Recurse -Force; break }
            catch [IO.IOException] {
                if ([DateTime]::UtcNow -ge $releaseDeadline) { throw }
                Start-Sleep -Milliseconds 100
            }
        } while (Test-Path -LiteralPath $isolated)
    }
}
