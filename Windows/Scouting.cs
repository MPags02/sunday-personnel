using System;
using System.Collections.Generic;
using System.Linq;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Data;
using System.Windows.Media;

namespace SundayPersonnel {
    public class RoleRead {
        public string confidence { get; set; }
        public string name { get; set; }
        public string assignment { get; set; }
        public string inventory { get; set; }
        public int? reps { get; set; }
        public int low { get; set; }
        public int high { get; set; }
        public bool teamRole { get; set; }
        public string Range { get { return low + "–" + high; } }
    }
    public class ScoutFact {
        public string label { get; set; }
        public string value { get; set; }
    }
    public class ScoutVisit {
        public string method { get; set; }
        public string roleName { get; set; }
        public string source { get; set; }
        public string finding { get; set; }
        public string[] contactEvidence { get; set; }
        public ScoutFact[] timing { get; set; }
        public string filedOn { get; set; }
    }
    public class ScoutedRating {
        public int id { get; set; }
        public string label { get; set; }
        public int? low { get; set; }
        public int? high { get; set; }
        public string evidence { get; set; }
        public string twoYearChange { get; set; }
        public bool? publicTape { get; set; }
        public string Range { get { return low.HasValue ? low + "–" + high : "Unscouted"; } }
    }
    public class ProspectBrief {
        public string role { get; set; }
        public string takeaway { get; set; }
        public string strength { get; set; }
        public string concern { get; set; }
        public string question { get; set; }
        public string source { get; set; }
    }
    public class ScoutCard {
        public string name { get; set; }
        public string position { get; set; }
        public string school { get; set; }
        public string round { get; set; }
        public string confidence { get; set; }
        public string collegeNote { get; set; }
        public string depthTitle { get; set; }
        public string depthNote { get; set; }
        public string production { get; set; }
        public int? rank { get; set; }
        public bool pinned { get; set; }
        public string boardRole { get; set; }
        public ProspectBrief brief { get; set; }
        public int age { get; set; }
        public int snaps { get; set; }
        public int low { get; set; }
        public int high { get; set; }
        public string potential { get; set; }
        public RoleRead[] roles { get; set; }
        public ScoutedRating[] ratings { get; set; }
        public ScoutVisit[] visits { get; set; }
        public RoleRead Scheme { get { return roles.First(r => r.teamRole); } }
        public RoleRead BoardFit { get { return roles.FirstOrDefault(r => r.name == boardRole) ?? Scheme; } }
        public string OverallRange { get { return low + "–" + high; } }
        public string DisplayRank { get { return (pinned ? "★ " : "") + (rank.HasValue ? rank.Value.ToString() : "NR"); } }
        public string Projection { get { return round.Replace("Rounds ", "Rds ").Replace("Round ", "Rd ").Replace("Priority free agent", "Priority FA").Replace("free agency","FA"); } }
    }
    internal sealed partial class Desktop {
        ComboBox positions, order, compactList;
        enum BoardList { All, Pinned, Scouted }
        Button shortlist, scouted;
        BoardList boardList;
        bool showRatings;
        bool showGrowth;
        string compareKey, reportKey, lastBoard, search = "", boardSelection;
        bool IsScouting { get { return page != null && page.screen == "Scouting"; } }
        string SelectedKey() { var row = records.SelectedItem as Entry; return row == null ? null : row.key; }

        void InitializeScouting() {
            positions = Control<ComboBox>("PositionFilter");
            order = Control<ComboBox>("BoardSort");
            shortlist = Control<Button>("Shortlist");
            scouted = Control<Button>("Scouted");
            compactList = Control<ComboBox>("CompactBoardList");
            compactList.ItemsSource = new[] { "All files", "Pinned", "Scouted" };
            compactList.SelectedIndex = (int)BoardList.All;
            compactList.SelectionChanged += delegate {
                if (!IsScouting || drawing || compactList.SelectedIndex < 0 || compactList.SelectedIndex == (int)boardList) return;
                boardList = (BoardList)compactList.SelectedIndex;
                FilterRows(SelectedKey());
            };
            Control<WrapPanel>("BoardFilters").SizeChanged += delegate(object sender, SizeChangedEventArgs e) {
                if (!e.WidthChanged || e.NewSize.Width <= 0) return;
                bool compact = e.NewSize.Width < 450;
                shortlist.Visibility = scouted.Visibility = compact ? Visibility.Collapsed : Visibility.Visible;
                compactList.Visibility = compact ? Visibility.Visible : Visibility.Collapsed;
            };
            order.ItemsSource = new[] {"Public rank", "Board role grade", "Most scouted"};
            order.SelectedIndex = 0;
            positions.SelectionChanged += delegate { if (IsScouting && !drawing) FilterRows(SelectedKey()); };
            order.SelectionChanged += delegate { if (IsScouting && !drawing) FilterRows(SelectedKey()); };
            shortlist.Click += delegate { SwitchBoardList(BoardList.Pinned); };
            scouted.Click += delegate { SwitchBoardList(BoardList.Scouted); };
        }
        void SwitchBoardList(BoardList selected) {
            boardList = boardList == selected ? BoardList.All : selected;
            FilterRows(SelectedKey());
        }
        void ConfigureBoard(bool changed) {
            var visibility = IsScouting ? Visibility.Visible : Visibility.Collapsed;
            Control<WrapPanel>("BoardFilters").Visibility = visibility;
            Control<TextBlock>("BoardCount").Visibility = visibility;
            Control<Label>("FilterLabel").Content = IsScouting ? "_Search" : "_Filter";
            records.RowHeight = IsScouting || page.rows.Any(r => r.card != null) ? 50 : 34;
            if (!IsScouting) {
                if (changed) filter.Clear();
                return;
            }
            var board = page.careerID + "/" + page.year;
            if (board != lastBoard) {
                boardList = BoardList.All; showRatings = false; compareKey = null; boardSelection = null; search = ""; lastBoard = board;
                order.SelectedIndex = 0; positions.SelectedIndex = -1;
            }
            if (changed) filter.Text = search;
            var pos = positions.SelectedItem as string;
            var values = new[] { "All positions" }.Concat(page.rows.Select(r => r.scouting.position).Distinct().OrderBy(p => p)).ToArray();
            positions.ItemsSource = values;
            positions.SelectedItem = values.Contains(pos) ? pos : values[0];
            if (!page.rows.Any(r => r.key == compareKey)) compareKey = null;
            if (!changed && records.Columns.Count > 0) return;
            records.Columns.Clear();
            BoardColumn("#", "scouting.DisplayRank", .60, null);
            BoardColumn("Prospect", "scouting.name", 2.5, "scouting.school", true);
            BoardColumn("Pos", "scouting.position", .70, null);
            BoardColumn("OVR", "scouting.OverallRange", .85, null);
            BoardColumn("Board role", "scouting.BoardFit.Range", 1.70, "scouting.BoardFit.name");
            BoardColumn("Projection", "scouting.Projection", 1.30, null);
        }
        void BoardColumn(string title, string path, double width, string sub, bool headshot = false, bool clubMark = false) {
            var stack = new FrameworkElementFactory(typeof(StackPanel));
            stack.SetValue(FrameworkElement.VerticalAlignmentProperty,VerticalAlignment.Center);
            var text = new FrameworkElementFactory(typeof(TextBlock));
            text.SetBinding(TextBlock.TextProperty, new Binding(path));
            if (headshot && sub == null) text.SetValue(TextBlock.TextWrappingProperty, TextWrapping.Wrap);
            else text.SetValue(TextBlock.TextTrimmingProperty, TextTrimming.CharacterEllipsis);
            if (sub != null) text.SetValue(TextBlock.FontWeightProperty, FontWeights.SemiBold);
            stack.AppendChild(text);
            if (sub != null) {
                var secondary = new FrameworkElementFactory(typeof(TextBlock));
                secondary.SetBinding(TextBlock.TextProperty, new Binding(sub));
                secondary.SetResourceReference(TextBlock.ForegroundProperty, "Muted");
                secondary.SetValue(TextBlock.FontSizeProperty, 12.0);
                secondary.SetValue(TextBlock.TextTrimmingProperty, TextTrimming.CharacterEllipsis);
                stack.AppendChild(secondary);
            }
            var cell = clubMark ? WithClubMark(stack) : headshot ? WithHeadshot(stack) : stack;
            records.Columns.Add(new DataGridTemplateColumn { Header = title, CellTemplate = new DataTemplate { VisualTree = cell },
                Width = new DataGridLength(width, DataGridLengthUnitType.Star) });
        }
        Entry[] BoardRows(string query) {
            search = filter.Text;
            string position = positions.SelectedItem as string;
            IEnumerable<Entry> pool = page.rows.Where(r => (boardList != BoardList.Pinned || r.scouting.pinned) &&
                (boardList != BoardList.Scouted || r.scouting.visits.Length > 0) &&
                (positions.SelectedIndex <= 0 || r.scouting.position == position) &&
                (query.Length == 0 || new[] {r.scouting.name,r.scouting.school,r.scouting.position,r.scouting.BoardFit.name}
                    .Any(s => s.IndexOf(query, StringComparison.CurrentCultureIgnoreCase) >= 0)));
            var ranked = pool.OrderBy(r => r.scouting.rank ?? int.MaxValue);
            if (order.SelectedIndex == 1) ranked = pool.OrderByDescending(r => r.scouting.BoardFit.low + r.scouting.BoardFit.high).ThenBy(r => r.scouting.rank ?? int.MaxValue);
            if (order.SelectedIndex == 2) ranked = pool.OrderByDescending(r => r.scouting.visits.Length).ThenBy(r => r.scouting.rank ?? int.MaxValue);
            var rows = ranked.ToArray();
            int pins = page.rows.Count(r => r.scouting.pinned);
            int studied = page.rows.Count(r => r.scouting.visits.Length > 0);
            compactList.SelectedIndex = (int)boardList;
            shortlist.Content = (boardList == BoardList.Pinned ? "✓ Shortlist" : "Shortlist") + " (" + pins + ")";
            scouted.Content = (boardList == BoardList.Scouted ? "✓ Scouted" : "Scouted") + " (" + studied + ")";
            shortlist.SetResourceReference(Button.BackgroundProperty, boardList == BoardList.Pinned ? "Selected" : "ButtonBg");
            scouted.SetResourceReference(Button.BackgroundProperty, boardList == BoardList.Scouted ? "Selected" : "ButtonBg");
            string count = rows.Length + " of " + page.rows.Length + " prospects";
            if (positions.SelectedIndex > 0) {
                var available = page.rows.Where(r => r.scouting.position == position);
                count += "  ·  " + available.Count(r => r.scouting.rank <= 96) + " " + position + " in public top 96";
            }
            Control<TextBlock>("BoardCount").Text = count;
            return rows;
        }
        static TextBlock Copy(string value, double size, string brush, bool bold) {
            var text = new TextBlock { Text = value, FontSize = size, TextWrapping = TextWrapping.Wrap,
                FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal };
            text.SetResourceReference(TextBlock.ForegroundProperty, brush);
            return text;
        }
        static void Section(StackPanel body, string name) {
            var rule = new Border { BorderThickness = new Thickness(0,1,0,0), Padding = new Thickness(0,9,0,4), Margin = new Thickness(0,8,0,0) };
            rule.SetResourceReference(Border.BorderBrushProperty, "Line");
            rule.Child = Copy(name, 13, "Muted", true);
            body.Children.Add(rule);
        }
        void ShowProspect(Entry row) {
            var body = Control<StackPanel>("ScoutReport");
            var actions = Control<WrapPanel>("ItemActions");
            var title = Control<TextBlock>("DetailTitle");
            var copy = Control<TextBlock>("Detail");
            copy.Visibility = row == null ? Visibility.Visible : Visibility.Collapsed;
            copy.Text = ""; actions.Children.Clear();
            if (row == null) {
                bool emptyShortlist = boardList == BoardList.Pinned && !page.rows.Any(r => r.scouting.pinned);
                bool noReports = boardList == BoardList.Scouted && !page.rows.Any(r => r.scouting.visits.Length > 0);
                title.Text = emptyShortlist ? "Your shortlist is empty" : noReports ? "No available prospects with filed reports" : "No matching prospects";
                copy.Text = emptyShortlist ? "Pin a prospect on the full board to follow him here." :
                    noReports ? "Study a prospect to file your first report." : "Try another name, school or position.";
                if (boardList != BoardList.All || filter.Text.Length > 0 || positions.SelectedIndex > 0)
                    actions.Children.Add(MakeButton("Show full board","reset-board",false, () => {
                        drawing = true; boardList = BoardList.All; filter.Clear(); positions.SelectedIndex = 0; drawing = false; FilterRows(null);
                    }));
                return;
            }
            boardSelection = row.key;
            var s = row.scouting;
            SetActions(actions, row.actions.Where(a => a.code == "pin" || a.code == "pick").ToArray(), row.key);
            foreach (Button button in actions.Children) {
                var fullLabel = (string)button.Content;
                AutomationProperties.SetName(button, fullLabel);
                button.ToolTip = fullLabel;
                button.Content = AutomationProperties.GetAutomationId(button) == "pick" ? "Draft" : (s.pinned ? "Unpin" : "Pin");
            }
            var reference = page.rows.FirstOrDefault(r => r.key == compareKey);
            if (s.position == "QB") {
                bool pair = reference != null && reference.key != row.key && reference.scouting.position == "QB";
                var project = MakeButton(pair ? "Compare QB outlook" : "QB outlook", "project-passer", false, () =>
                    Execute("projectPasser", page.screen, row.key, pair ? new Dictionary<string, object> { { "option", reference.key } } : null));
                string projectLabel = pair ? "Compare in our offense" : "Project in our offense";
                AutomationProperties.SetName(project, projectLabel);
                project.ToolTip = projectLabel;
                actions.Children.Add(project);
            }
            actions.Children.Add(MakeButton(showRatings ? "Back to report" : "Individual ratings", "individual-ratings", showRatings, () => {
                showRatings = !showRatings; showGrowth = false; compareKey = null; Control<ScrollViewer>("ReportScroll").ScrollToTop(); ShowSelection();
            }));
            actions.Children.Add(MakeButton(reference == null ? "Compare…" : "End comparison", "compare", false, () => {
                showRatings = false; compareKey = reference == null ? row.key : null; ShowSelection();
            }));
            if (showRatings) {
                Control<Border>("PlayerCard").Visibility = Visibility.Collapsed;
                title.Text = s.name + " · " + s.position;
                title.Visibility = Visibility.Visible;
                bool hasGrowth = s.ratings.Any(r => r.twoYearChange != null);
                bool growth = hasGrowth && showGrowth;
                var reportActions = new WrapPanel();
                foreach (var button in actions.Children.OfType<Button>().ToArray()) {
                    if (AutomationProperties.GetAutomationId(button) == "individual-ratings") continue;
                    actions.Children.Remove(button);
                    reportActions.Children.Add(button);
                }
                if (hasGrowth) {
                    actions.Children.Add(MakeButton(growth ? "Show evidence" : "2-year growth", "scout-growth", growth, () => {
                        showGrowth = !showGrowth;
                        Control<ScrollViewer>("ReportScroll").ScrollToTop();
                        ShowSelection();
                    }));
                }
                var grid = new Grid();
                if (!growth) body.Children.Add(Copy("Individual skill projections",13,"Muted",true));
                var widths = growth ? new[] {1.65, .75, 1.0} : new[] {1.0, .82, 1.45};
                foreach (double weight in widths) grid.ColumnDefinitions.Add(new ColumnDefinition {Width = new GridLength(weight, GridUnitType.Star)});
                AddRatingLine(grid,new[] {"Skill",growth ? "Today" : "Estimate",growth ? "2-year change" : "Evidence / next look"},true,true);
                foreach (var rating in s.ratings) {
                    var outlook = rating.twoYearChange ?? (rating.low.HasValue ? "No projection" : "Unscouted");
                    AddRatingLine(grid,new[] {rating.label,rating.Range,growth ? outlook : rating.evidence},false,true);
                }
                body.Children.Add(grid);
                if (!growth && s.ratings.Any(r => r.publicTape == true)) body.Children.Add(Copy("Wide ranges are public tape. Scouting narrows them.",12,"Muted",false));
                if (growth) body.Children.Add(Copy("Typical change in rating points. Reps, coaching and health affect growth.",12,"Muted",false));
                body.Children.Add(reportActions);
                Assignments(body,row);
                return;
            }
            if (reference != null) {
                if (reference.key == row.key) {
                    body.Children.Add(Copy("Choose another prospect on the board to compare with " + s.name + ".", 14, "Accent", true));
                } else {
                    Control<Border>("PlayerCard").Visibility = Visibility.Collapsed;
                    ShowComparison(body, actions, reference, row);
                    return;
                }
            }
            var assignments = new StackPanel();
            Assignments(assignments,row);
            var scout = MakeButton("Scout…","scout-player",false,() => assignments.BringIntoView());
            int draftActionCount = row.actions.Count(a => a.code == "pin" || a.code == "pick");
            actions.Children.Insert(draftActionCount,scout);
            var room = new Expander { Header = s.depthTitle, Content = Copy(s.depthNote,13,"Muted",false) };
            AutomationProperties.SetAutomationId(room, "prospect-position-depth");
            AutomationProperties.SetName(room, s.depthTitle);
            room.Expanded += delegate { room.Dispatcher.BeginInvoke(new Action(() => room.BringIntoView())); };
            if (s.brief == null) actions.Children.Insert(0,room);
            if (s.brief != null) {
                var quick = new StackPanel { Margin = new Thickness(0,0,0,4) };
                quick.SetBinding(FrameworkElement.WidthProperty,new Binding("ActualWidth") { Source = actions });
                room.Header = Copy(s.brief.role + "  ·  " + s.depthTitle,13,"Muted",true);
                quick.Children.Add(room);
                quick.Children.Add(Copy(s.brief.takeaway,15,"Ink",true));
                if (s.potential != null) {
                    var potential = Copy("Potential · " + s.potential,14,"Ink",false);
                    AutomationProperties.SetAutomationId(potential, "prospect-potential");
                    quick.Children.Add(potential);
                }
                actions.Children.Insert(0,quick);
                var evidence = new StackPanel();
                if (s.brief.strength != null) evidence.Children.Add(Copy("Strength · " + s.brief.strength,14,"Ink",false));
                if (s.brief.concern != null) evidence.Children.Add(Copy("Concern · " + s.brief.concern,14,"Ink",false));
                if (s.brief.question != null) evidence.Children.Add(Copy("Open question · " + s.brief.question,14,"Ink",false));
                evidence.Children.Add(Copy(s.brief.source,12,"Muted",false));
                evidence.Children.Add(Copy("Role confidence · " + s.BoardFit.confidence,13,"Muted",false));
                if (s.visits.Length > 0) {
                    Section(evidence, "Filed visits");
                    foreach (var visit in s.visits.Reverse()) Visit(evidence,visit);
                }
                body.Children.Add(new Expander { Header = "Scout’s evidence", Content = evidence });
            }
            Section(body,"Role projections");
            var roleNames = s.roles.Select(r => r.name).ToList();
            var select = new ComboBox { ItemsSource = new[] {"Follow club scheme · " + s.Scheme.name}.Concat(roleNames),
                SelectedIndex = s.boardRole == null ? 0 : roleNames.IndexOf(s.boardRole) + 1 };
            AutomationProperties.SetName(select, "Role on our board");
            AutomationProperties.SetAutomationId(select, "prospect-board-role");
            body.Children.Add(Copy("Role on our board",13,"Muted",true));
            body.Children.Add(select);
            select.SelectionChanged += delegate {
                if (select.SelectedIndex < 0 || drawing || busy) return;
                var fields = new Dictionary<string,object>();
                if (select.SelectedIndex > 0) fields["option"] = roleNames[select.SelectedIndex - 1];
                Execute("boardRole", page.screen, row.key, fields);
            };
            var boardFit = s.BoardFit;
            foreach (var fit in s.roles.OrderByDescending(r => r == boardFit)) {
                var line = new DockPanel { Margin = new Thickness(0,4,0,0) };
                var range = Copy(fit.Range,17,"Ink",true); DockPanel.SetDock(range,Dock.Right); line.Children.Add(range);
                line.Children.Add(Copy(fit.name + (fit.teamRole ? "  ·  Club scheme" : ""),15,fit.teamRole ? "Accent" : "Ink",true));
                body.Children.Add(line);
                var scale = new Grid { Height = 4, Margin = new Thickness(0,4,0,3), ToolTip = "Staff estimate on the 25–99 scouting scale" };
                foreach (var n in new[] { fit.low - 25, fit.high - fit.low, 99 - fit.high })
                    scale.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(n, GridUnitType.Star) });
                scale.SetResourceReference(Grid.BackgroundProperty,"Line");
                var span = new Border(); span.SetResourceReference(Border.BackgroundProperty,fit.teamRole ? "Accent" : "ScrollThumb");
                Grid.SetColumn(span,1); scale.Children.Add(span); body.Children.Add(scale);
                body.Children.Add(Copy(fit.assignment,13,"Muted",false));
                if (fit.inventory != null) body.Children.Add(Copy(fit.inventory,13,"Ink",true));
            }
            Section(body,"College tape");
            if (!string.IsNullOrEmpty(s.production)) body.Children.Add(Copy(s.production,14,"Ink",true));
            body.Children.Add(Copy(s.snaps + " snaps. " + s.collegeNote,13,"Muted",false));
            body.Children.Add(assignments);
        }
        static void AddRatingLine(Grid grid, string[] values, bool header, bool compact = false) {
            int row = grid.RowDefinitions.Count;
            grid.RowDefinitions.Add(new RowDefinition {Height = GridLength.Auto});
            for (int col = 0; col < values.Length; col++) {
                var cell = new Border { Padding = new Thickness(4,compact ? 2 : 6,5,compact ? 2 : 6), BorderThickness = new Thickness(0,0,0,1) };
                cell.SetResourceReference(Border.BorderBrushProperty,"Line");
                if (header) cell.SetResourceReference(Border.BackgroundProperty,"HeaderBg");
                cell.Child = Copy(values[col],header ? 12 : 14,header || col == 2 ? "Muted" : "Ink",header || col == 1);
                Grid.SetColumn(cell,col); Grid.SetRow(cell,row); grid.Children.Add(cell);
            }
        }
        void Assignments(StackPanel body, Entry row) {
            var s = row.scouting;
            Section(body,"Scouting assignments");
            var visits = row.actions.Where(a => a.code == "film" || a.code == "workout" || a.code == "interview")
                .OrderByDescending(a => a.code == "film" && a.option == s.BoardFit.name).ToArray();
            if (visits.Length > 0) {
                body.Children.Add(Copy("Each assignment uses one visit.",12,"Muted",false));
                foreach (var visit in visits) {
                    var choices = new WrapPanel();
                    SetActions(choices, new[] {visit}, row.key, false);
                    var button = (Button)choices.Children[0];
                    var detail = string.Join(Environment.NewLine, visit.coverage);
                    AutomationProperties.SetHelpText(button, detail);
                    body.Children.Add(choices);
                    body.Children.Add(Copy(detail, 13, "Muted", false));
                }
            } else {
                body.Children.Add(Copy(s.visits.Length >= s.roles.Count(r => r.reps != 0) + 2 ? "Every available assignment is on file." : "Your staff has used its visits for this period.",13,"Muted",false));
            }
        }
        static void Visit(StackPanel body, ScoutVisit visit) {
            body.Children.Add(Copy(visit.finding,14,"Ink",false));
            if (visit.contactEvidence != null) {
                var measurements = new StackPanel();
                foreach (var line in visit.contactEvidence) measurements.Children.Add(Copy(line, 13, "Ink", false));
                body.Children.Add(new Expander { Header = "Run-fit evidence", Content = measurements });
            }
            if (visit.timing != null) {
                foreach (var read in visit.timing) body.Children.Add(Copy(read.label + " · " + read.value,13,"Ink",false));
            }
            var credit = Copy((visit.roleName ?? visit.method) + "  ·  " + visit.source + "  ·  " + visit.filedOn,12,"Muted",false);
            credit.Margin = new Thickness(0,2,0,4); body.Children.Add(credit);
        }
        static void ShowComparison(StackPanel body, WrapPanel actions, Entry first, Entry second) {
            var prior = first.scouting;
            var current = second.scouting;
            var overview = new StackPanel { Margin = new Thickness(0,0,0,5) };
            overview.SetBinding(StackPanel.WidthProperty,new Binding("ActualWidth") { Source = actions });
            overview.Children.Add(Copy("Prospect comparison",13,"Muted",true));
            var overviewGrid = new Grid();
            overviewGrid.ColumnDefinitions.Add(new ColumnDefinition());
            overviewGrid.ColumnDefinitions.Add(new ColumnDefinition());
            int column = 0;
            foreach (var entry in new[] { first, second }) {
                var player = entry.scouting;
                var profile = new StackPanel { Margin = new Thickness(column == 0 ? 0 : 5,3,column == 0 ? 5 : 0,0) };
                string side = column == 0 ? "comparison-reference" : "comparison-selected";
                var identity = new DockPanel();
                var portrait = new Image { Source = entry.card.Picture, Width = 27, Height = 30, Margin = new Thickness(0,0,4,0) };
                AutomationProperties.SetAutomationId(portrait, side + "-portrait");
                AutomationProperties.SetName(portrait, player.name + " portrait");
                DockPanel.SetDock(portrait,Dock.Left);
                identity.Children.Add(portrait);
                var name = Copy(player.name,14,"Ink",true);
                name.VerticalAlignment = VerticalAlignment.Center;
                AutomationProperties.SetAutomationId(name, side + "-name");
                identity.Children.Add(name);
                profile.Children.Add(identity);
                if (player.brief != null) profile.Children.Add(Copy(player.brief.takeaway,14,"Ink",false));
                var role = player.BoardFit;
                var confidence = Copy(role.name + " · " + role.confidence,12,"Muted",false);
                AutomationProperties.SetAutomationId(confidence,side + "-role-confidence");
                profile.Children.Add(confidence);
                Grid.SetColumn(profile,column++);
                overviewGrid.Children.Add(profile);
            }
            overview.Children.Add(overviewGrid);
            actions.Children.Insert(0,overview);
            var grid = new Grid();
            grid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(.8, GridUnitType.Star) });
            grid.ColumnDefinitions.Add(new ColumnDefinition());
            grid.ColumnDefinitions.Add(new ColumnDefinition());
            var rows = new List<string[]>();
            Action<string,string,string> add = (label, a, b) => rows.Add(new[] {label, a, b});
            add("School", prior.position + " · " + prior.school, current.position + " · " + current.school);
            add("Overall estimate", prior.low + "–" + prior.high, current.low + "–" + current.high);
            add("Overall confidence", prior.confidence, current.confidence);
            add("Club scheme", prior.Scheme.name, current.Scheme.name);
            add("Scheme grade", prior.Scheme.Range, current.Scheme.Range);
            add("Scheme film", prior.Scheme.inventory ?? "Uncharted", current.Scheme.inventory ?? "Uncharted");
            if (prior.position == current.position) {
                foreach (var role in prior.roles.OrderByDescending(r => r.teamRole)) {
                    if (!role.teamRole) {
                        var other = current.roles.First(r => r.name == role.name);
                        add(role.name, role.Range, other.Range);
                        add("College film", role.inventory ?? "Uncharted", other.inventory ?? "Uncharted");
                    }
                    var a = prior.visits.FirstOrDefault(v => v.roleName == role.name && v.timing != null);
                    var b = current.visits.FirstOrDefault(v => v.roleName == role.name && v.timing != null);
                    if (a == null && b == null) continue;
                    var reads = (a ?? b).timing;
                    for (int n=0; n<reads.Length; n++)
                        add(reads[n].label, a == null ? "Uncharted" : a.timing[n].value, b == null ? "Uncharted" : b.timing[n].value);
                }
            }
            if (prior.boardRole != null || current.boardRole != null)
                add("Role on our board", prior.BoardFit.name + " · " + prior.BoardFit.Range, current.BoardFit.name + " · " + current.BoardFit.Range);
            add("Draft projection", prior.round, current.round);
            add("College production", prior.production ?? prior.collegeNote, current.production ?? current.collegeNote);
            add("Latest finding", prior.visits.Length == 0 ? "No visits yet" : prior.visits.Last().finding,
                current.visits.Length == 0 ? "No visits yet" : current.visits.Last().finding);
            for (int i=0; i<rows.Count; i++) {
                grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
                for (int j=0; j<rows[i].Length; j++) {
                    var cell = new Border { Padding = new Thickness(4,7,4,7), BorderThickness = new Thickness(0,0,0,1) };
                    cell.SetResourceReference(Border.BorderBrushProperty,"Line");
                    if (i==0 || i==5) cell.SetResourceReference(Border.BackgroundProperty,"HeaderBg");
                    var label = Copy(rows[i][j],j==0 ? 12 : i==0 ? 16 : 14, j==0 ? "Muted" : i==0 ? "Accent" : "Ink", i==0 || i==5);
                    cell.Child = label;
                    Grid.SetColumn(cell,j); Grid.SetRow(cell,i); grid.Children.Add(cell);
                }
            }
            body.Children.Add(grid);
            if (prior.position == current.position) {
                Section(body,"Individual skill projections");
                var skills = new Grid();
                for (int i=0; i<3; i++) skills.ColumnDefinitions.Add(new ColumnDefinition());
                AddRatingLine(skills,new[] {"Skill",prior.name,current.name},true);
                foreach (var a in prior.ratings) {
                    var b = current.ratings.First(r => r.id == a.id);
                    AddRatingLine(skills,new[] {a.label,a.Range,b.Range},false);
                }
                body.Children.Add(skills);
            }
        }
        string VisitResult(Entry before, string key, string action, Dictionary<string,object> fields) {
            var row = page.rows.FirstOrDefault(r => r.key == key);
            if (row == null || before == null || before.key != key) return "Scouting report saved.";
            string role = action == "film" && fields != null ? fields["option"] as string : row.scouting.BoardFit.name;
            var old = before.scouting.roles.First(r => r.name == role);
            var now = row.scouting.roles.First(r => r.name == role);
            return "Report filed for " + row.scouting.name + "   ·   " + role + "   " + old.Range + " → " + now.Range + "   ·   Saved";
        }
    }
}
