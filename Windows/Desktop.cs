using System;
using System.Collections.Generic;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Text;
using System.Threading.Tasks;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Automation.Peers;
using System.Windows.Controls;
using System.Windows.Data;
using System.Windows.Markup;
using System.Windows.Media;

namespace SundayPersonnel {
    public class Choice {
        public string[] coverage { get; set; }
        public string code { get; set; }
        public string title { get; set; }
        public string option { get; set; }
        public string focusKey { get; set; }
        public string confirm { get; set; }
        public int? annual { get; set; }
        public int? years { get; set; }
        public int? fixedYears { get; set; }
        public int? guaranteed { get; set; }
        public string structure { get; set; }
        public bool? fallback { get; set; }
        public int? releasing { get; set; }
    }
    public class Entry {
        public string key { get; set; }
        public string[] cells { get; set; }
        public string detail { get; set; }
        public string franchiseTag { get; set; }
        public Choice[] actions { get; set; }
        public ScoutCard scouting { get; set; }
        public CardFace card { get; set; }
        public string[] careerNotes { get; set; }
        public PlayerReports reports { get; set; }
        public int? clubID { get; set; }
        public string[] snapChart { get; set; }
        public string[] additionalStats { get; set; }
        public ImageSource ClubMark { get { return ClubMarks.Get(clubID); } }
    }
    public class PlayerReports {
        public string careerProtection { get; set; }
        public string profileHeadline { get; set; }
        public bool includesProfileHeadline { get; set; }
        public string gameLog { get; set; }
        public string playoffLog { get; set; }
        public string[] development { get; set; }
        public string[] draft { get; set; }
        public string[] draftOverview { get; set; }
        public string[] valuation { get; set; }
        public string[] contractEvidence { get; set; }
        public string[] seasonStats { get; set; }
        public string[] outlook { get; set; }
        public AlignmentSection[] receivingAlignment { get; set; }
    }
    public class AlignmentSection {
        public string title { get; set; }
        public string[] rows { get; set; }
    }
    public class OfferCheck {
        public string summary { get; set; }
        public bool canSubmit { get; set; }
    }
    public class Page {
        public OfferCheck offerCheck { get; set; }
        public string careerID { get; set; }
        public int? year { get; set; }
        public string error { get; set; }
        public string notice { get; set; }
        public string screen { get; set; }
        public string context { get; set; }
        public string title { get; set; }
        public string subtitle { get; set; }
        public string[] columns { get; set; }
        public string[] navigation { get; set; }
        public Entry[] rows { get; set; }
        public ClubIdentity identity { get; set; }
        public ClubIdentity visiting { get; set; }
        public CardFace[] comparisonCards { get; set; }
        public Choice[] actions { get; set; }
    }

    internal sealed partial class Desktop {
        readonly Window window;
        readonly Process engine;
        readonly JavaScriptSerializer json = new JavaScriptSerializer { MaxJsonLength = 16 * 1024 * 1024 };
        readonly DataGrid records;
        readonly TextBox filter;
        readonly ComboBox marketPosition;
        string marketCareer;
        readonly TextBlock status;
        readonly Button careers;
        Page page;
        bool busy;
        bool closeWhenSaved;
        bool choosingAction;
        bool drawing;

        [STAThread]
        static void Main() {
            var app = new Application();
            try {
                var saves = Environment.GetEnvironmentVariable("SUNDAY_PERSONNEL_SAVES") ??
                    Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Sunday Personnel", "Careers");
                Directory.CreateDirectory(saves);
                // Prevent two desktop sessions from writing different histories into one save.
                FileStream lease;
                var session = Directory.CreateDirectory(Path.Combine(saves, ".session"));
                try { lease = new FileStream(Path.Combine(session.FullName, "desktop.lock"), FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None); }
                catch (IOException) {
                    MessageBox.Show("Another Sunday Personnel window is using this career folder. Return to that window to continue.", "Sunday Personnel");
                    return;
                }
                using (lease) {
                    var client = new Desktop(saves);
                    try { app.Run(client.window); }
                    finally {
                        if (!client.engine.HasExited) {
                            client.engine.StandardInput.Close();
                            if (!client.engine.WaitForExit(5000)) client.engine.Kill();
                        }
                        client.engine.Dispose();
                    }
                }
            } catch (Exception ex) {
                MessageBox.Show(ex.GetBaseException().Message, "Sunday Personnel could not open", MessageBoxButton.OK, MessageBoxImage.Error);
            }
        }

        Desktop(string saves) {
            using (var xaml = Assembly.GetExecutingAssembly().GetManifestResourceStream("Desktop.xaml"))
                window = (Window)XamlReader.Load(xaml);
            records = Control<DataGrid>("Entries");
            filter = Control<TextBox>("Filter");
            marketPosition = Control<ComboBox>("MarketPosition");
            marketPosition.SelectionChanged += delegate {
                if (!drawing && page != null && page.screen == "Free agents") FilterRows(SelectedKey());
            };
            status = Control<TextBlock>("Status");
            careers = Control<Button>("Careers");
            InitializeAppearance(saves);
            InitializeScouting();
            var start = new ProcessStartInfo {
                FileName = Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "engine", "PersonnelEngine.exe"),
                UseShellExecute = false, CreateNoWindow = true, RedirectStandardInput = true,
                RedirectStandardOutput = true, StandardOutputEncoding = new UTF8Encoding(false)
            };
            start.EnvironmentVariables["SUNDAY_PERSONNEL_SAVES"] = saves;
            engine = Process.Start(start);
            careers.Click += delegate { Execute("shelf", null, null, null); };
            records.SelectionChanged += delegate { if (!drawing) ShowSelection(); };
            records.SizeChanged += delegate(object sender, SizeChangedEventArgs e) {
                // Let the grid distribute its star widths before hiding the redundant result column.
                if (e.WidthChanged) records.Dispatcher.InvokeAsync(FitRecordColumns, System.Windows.Threading.DispatcherPriority.Loaded);
            };
            Control<Grid>("PageBody").SizeChanged += delegate(object sender, SizeChangedEventArgs e) {
                if (e.WidthChanged) FitPageActions();
            };
            Control<ScrollViewer>("ReportScroll").SizeChanged += delegate { FitPlayerCard(); };
            filter.TextChanged += delegate { if (!drawing) FilterRows(SelectedKey()); };
            window.ContentRendered += delegate { if (page == null && !busy) Execute("shelf", null, null, null); };
            window.Closing += delegate(object sender, CancelEventArgs e) {
                if (busy) {
                    e.Cancel = true;
                    closeWhenSaved = true;
                    status.Text = "Finishing the current action before closing…";
                }
            };
        }
        T Control<T>(string name) where T : FrameworkElement { return (T)window.FindName(name); }

        async void Execute(string action, string screen, string key, Dictionary<string, object> fields) {
            if (busy) return;
            busy = true;
            ((UIElement)window.Content).IsEnabled = false;
            status.Text = action == "seasonEnd" || action == "advanceCalendar" ? "Simulating games. Each completed week is saved…" : "Working…";
            try {
                var request = fields ?? new Dictionary<string, object>();
                request["action"] = action;
                if (screen != null) request["screen"] = screen;
                if (key != null) request["key"] = key;
                var result = await ReadPage(request);
                if (result.error != null) {
                    closeWhenSaved = false;
                    status.Text = result.error;
                    Prompt(window, "Front office", result.error, false);
                } else if (closeWhenSaved && result.notice == null) {
                    return;
                } else if (action == "projectPasser") {
                    ShowForecast(window, result, "Passing outlook", result.context, "Back to board");
                    status.Text = "Draft board open.";
                } else {
                    bool changed = page == null || page.screen != result.screen;
                    bool returningToFile = action == "view" && key != null && page != null &&
                        page.screen.StartsWith("Player games/") && !result.screen.StartsWith("Player games/");
                    var previous = records.SelectedItem as Entry;
                    page = result;
                    var focus = action == "returnFromIR" ? request["option"] as string : key;
                    Draw(changed, focus, focus != null && (action == "view" || action == "returnFromIR"));
                    if (returningToFile && records.SelectedItem is Entry && ((Entry)records.SelectedItem).reports != null) {
                        selectedFile = "Season statistics";
                        ShowSelection();
                    }
                    status.Text = page.screen == "Careers" ? "Careers are stored on this PC." :
                        (action == "view" || action == "load" ? "Career saved on this PC." : "Saved on this PC.");
                    if (action == "export") status.Text = "Career exported to " + Path.GetFileName((string)fields["option"]) + ".";
                    if (page.screen == "Import career") status.Text = "Review the career before importing.";
                    if (page.screen.StartsWith("Trade/")) status.Text = "Trade proposal open.";
                    if (IsScouting && (action == "film" || action == "workout" || action == "interview")) {
                        status.Text = VisitResult(previous, key, action, fields);
                        Control<ScrollViewer>("ReportScroll").ScrollToTop();
                    }
                    if (result.notice != null) {
                        status.Text = result.notice;
                        Prompt(window, action == "export" ? "Career export" : "Career recovered", result.notice, false);
                    }
                }
            } catch (Exception ex) {
                closeWhenSaved = false;
                status.Text = ex.GetBaseException().Message;
                Prompt(window, "Sunday Personnel", status.Text, false);
            } finally {
                ((UIElement)window.Content).IsEnabled = true;
                busy = false;
                if (closeWhenSaved) window.Close();
            }
        }
        void Draw(bool changed, string key, bool openSelectedPlayer) {
            drawing = true;
            ShowClub(page.identity);
            if (changed) {
                selectedFile = "Player profile";
                reportKey = null;
                Control<ScrollViewer>("ReportScroll").ScrollToTop();
            }
            Control<TextBlock>("Context").Text = page.context;
            Control<TextBlock>("Heading").Text = page.title;
            Control<TextBlock>("Subtitle").Text = page.subtitle;
            careers.Visibility = page.screen == "Careers" ? Visibility.Collapsed : Visibility.Visible;
            var nav = Control<WrapPanel>("Navigation");
            nav.Children.Clear();
            Control<Border>("NavBand").Visibility = page.navigation.Length == 0 ? Visibility.Collapsed : Visibility.Visible;
            foreach (string room in page.navigation) {
                var dest = room;
                var button = MakeButton(room, "room-" + room, room == page.screen, () => Execute("view", dest, null, null));
                if (room != page.screen) {
                    button.Background = Brushes.Transparent;
                    button.BorderBrush = Brushes.Transparent;
                }
                nav.Children.Add(button);
            }
            SetActions(Control<WrapPanel>("Actions"), page.actions, null);
            FitPageActions();
            bool jobOffers = page.screen == "Office" && page.rows.Any(row => row.actions.Any(a => a.code == "job"));
            bool importReview = page.screen == "Import career";
            ArrangeRecords(jobOffers, importReview);
            ConfigureBoard(changed);
            marketPosition.Visibility = page.screen == "Free agents" ? Visibility.Visible : Visibility.Collapsed;
            if (page.screen == "Free agents") {
                var previousPosition = marketCareer == page.careerID && !openSelectedPlayer ? marketPosition.SelectedItem as string : null;
                marketCareer = page.careerID;
                var available = new[] { "All positions" }.Concat(page.rows.Select(r => r.cells[1]).Distinct().OrderBy(position => position)).ToArray();
                marketPosition.ItemsSource = available;
                marketPosition.SelectedItem = previousPosition != null && available.Contains(previousPosition) ? previousPosition : available[0];
            }
            if (openSelectedPlayer) filter.Clear();
            if (openSelectedPlayer && IsScouting) {
                boardList = BoardList.All;
                positions.SelectedIndex = 0;
            }
            if (!IsScouting && (changed || records.Columns.Count != page.columns.Length)) {
                records.Columns.Clear();
                double[] widths = null;
                bool scoring = page.screen == "Scoring plays" || page.screen.EndsWith("/Scoring");
                if (jobOffers) widths = new[] {2.3, .88, 2.28, .65, .92};
                else if (page.screen == "Draft trade") widths = new[] {2.1, 1.0};
                else if (importReview) widths = new[] {1.0, 3.0};
                else if (page.screen.StartsWith("Player games/") && page.columns.Length == 3 && page.columns[0] == "Game")
                    widths = new[] {1.25, 2.1, 2.4};
                else if (page.columns.Length == 3 && page.columns[2] == "Game line") widths = new[] {1.5, .55, 2.45};
                else if (page.screen.Contains("/Book") && page.columns.Length == 3) widths = new[] {3.2, 1.0, 1.0};
                else if (page.screen.StartsWith("Box/") && page.columns.Length == 3) widths = new[] {1.7, 2.2, .7};
                else if (page.screen.StartsWith("Box/") && page.columns.Length == 4 && page.columns[3] != "Yards") widths = new[] { 0.83, 1.6, 2.05, 1.52 };
                else if (scoring) widths = new[] {0.85, 1.65, 2.7, 0.9};
                else if (page.screen == "Film" || page.screen.StartsWith("Archive/") || page.screen.EndsWith("/Final") || (page.screen.StartsWith("Box/") && page.columns.Length == 4)) widths = new[] {0.85, 2.15, 2.15, 0.65};
                else if (page.screen == "History") widths = new[] {0.85, 2.45, 2.45};
                else if (page.screen == "Draft tracker" || page.screen == "All draft picks") widths = new[] {2.35, 0.55, 2.0, 0.85};
                else if (page.screen.StartsWith("History/Retired")) widths = new[] {2.45, 0.65, 2.45, 0.95};
                else if (page.screen.StartsWith("History/")) widths = new[] {2.15, 2.1, 1.6};
                else if (page.screen.StartsWith("Box/")) widths = new[] {2.6, 1.2, 0.9};
                else if (page.screen == "Archive") widths = new[] {1.3, 3.1, 0.9};
                else if (page.screen == "Trade calls") widths = new[] {1.15, 2.0, 1.65};
                else if (page.screen.StartsWith("Trade/")) widths = new[] {2.0, 1.5, 0.85, 1.0};
                else if (page.screen == "Waiver wire report") widths = new[] {3.2, 1.0, 1.8, 0.95};
                else if (page.screen == "Standings") widths = new[] {3.1, 1.0, 1.0, 1.1};
                else if (page.screen == "Undrafted rookies") widths = new[] {3.1, 0.7, 2.6, 1.7};
                else if (page.screen == "Roster") widths = new[] {3.45, 0.94, 0.94, 0.78, 2.22};
                else if (page.screen == "Free agents") widths = new[] {3.1, 0.7, 1.05, 2.2, 1.7};
                else if (page.screen == "Bidding results") widths = new[] {2.1, 0.52, 2.65, 0.55, 1.05};
                else if (page.screen == "Pending offers") widths = new[] {2.4, 0.85, 0.55, 1.0, 1.1};
                else if (page.screen == "Expiring contracts") widths = new[] {2.43, 0.93, 1.54, 1.50};
                else if (page.screen.StartsWith("Schedule/")) widths = new[] {2.0, 2.0, 1.0};
                for (int i = 0; i < page.columns.Length; i++) {
                    double weight = widths != null ? widths[i] : page.columns.Length == 2 ? (i == 0 ? 1 : 2.6) :
                        (i == 0 ? 2.5 : i == page.columns.Length - 1 ? 1.7 : 1);
                    if (i == 0 && page.rows.Any(r => r.card != null)) {
                        BoardColumn(page.columns[i],"cells[0]",weight,null,true);
                        continue;
                    }
                    int clubColumn = page.screen == "Trade calls" || page.screen.StartsWith("Trade/") ? 1 : 0;
                    if (i == clubColumn && page.rows.Any(r => r.clubID.HasValue)) {
                        BoardColumn(page.columns[i],"cells[" + i + "]",weight,null,false,true);
                        continue;
                    }
                    var columnWidth = scoring && (i == 0 || i == 3) ? DataGridLength.Auto : new DataGridLength(weight, DataGridLengthUnitType.Star);
                    records.Columns.Add(new DataGridTextColumn { Header = page.columns[i],
                        Binding = new Binding("cells[" + i + "]"), Width = columnWidth });
                }
            }
            FitRecordColumns();
            drawing = false;
            string selection = changed ? null : key;
            if (IsScouting && selection == null) selection = boardSelection;
            FilterRows(openSelectedPlayer ? key : selection);
        }
        void ArrangeRecords(bool jobOffers, bool importReview) {
            var area = Control<Grid>("RecordArea");
            var list = Control<Border>("RecordList");
            var detail = Control<Border>("RecordDetail");
            bool fullWidth = jobOffers || importReview;
            Control<StackPanel>("RecordFilters").Visibility = fullWidth ? Visibility.Collapsed : Visibility.Visible;
            Grid.SetColumnSpan(list, fullWidth ? 3 : 1);
            Grid.SetRow(detail, jobOffers ? 1 : 0);
            Grid.SetColumn(detail, jobOffers ? 0 : 2);
            Grid.SetColumnSpan(detail, jobOffers ? 3 : 1);
            detail.Visibility = importReview ? Visibility.Collapsed : Visibility.Visible;
            detail.Margin = new Thickness(0, jobOffers ? 10 : 0, 0, 0);
            area.RowDefinitions[0].Height = jobOffers || importReview ? GridLength.Auto : new GridLength(1, GridUnitType.Star);
            area.RowDefinitions[1].Height = jobOffers ? new GridLength(1, GridUnitType.Star) : new GridLength(0);
        }
        void FitPageActions() {
            var body = Control<Grid>("PageBody");
            var heading = Control<DockPanel>("PageHeading");
            var actions = Control<WrapPanel>("Actions");
            bool besideTitle = false;
            if (page != null && page.actions.Length == 1 && page.actions[0].code == "navigate") {
                var naturalSize = new Size(double.PositiveInfinity, double.PositiveInfinity);
                heading.Measure(naturalSize);
                actions.Measure(naturalSize);
                besideTitle = heading.DesiredSize.Width + actions.DesiredSize.Width + 12 <= body.ActualWidth;
            }
            Grid.SetColumnSpan(heading, besideTitle ? 1 : 2);
            Grid.SetRow(actions, besideTitle ? 0 : 1);
            Grid.SetColumn(actions, besideTitle ? 1 : 0);
            Grid.SetColumnSpan(actions, besideTitle ? 1 : 2);
        }

        void FitRecordColumns() {
            if (page == null) return;
            if ((page.screen == "Roster" || page.screen == "Free agents") && records.Columns.Count == 5) {
                records.Columns[1].MinWidth = 52;
                records.Columns[2].MinWidth = 52;
                if (page.screen == "Roster") records.Columns[4].MinWidth = 132;
                records.Columns[3].Visibility = records.ActualWidth > 0 && records.ActualWidth < 440 ? Visibility.Collapsed : Visibility.Visible;
            }
            if (records.Columns.Count != 4) return;
            var clockHeader = records.Columns[0].Header as string;
            if (clockHeader != "Time" && clockHeader != "Quarter") return;
            records.Columns[0].MinWidth = 84;
            if (clockHeader != "Time" || !(page.screen.StartsWith("Box/") || page.screen.Contains("/Book/"))) return;
            // A single passer's sack reel already names him in its heading.
            bool onePasser = page.screen.Contains("/sacks/");
            records.Columns[1].Visibility = onePasser ? Visibility.Collapsed : Visibility.Visible;
            // The selected result is already the heading in the adjacent snap chart.
            double resultThreshold = onePasser ? 380 : 500;
            records.Columns[2].Visibility = records.ActualWidth > 0 && records.ActualWidth < resultThreshold ?
                Visibility.Collapsed : Visibility.Visible;
        }
        void FilterRows(string key) {
            if (page == null) return;
            string query = filter.Text.Trim();
            var words = query.Split((char[])null, StringSplitOptions.RemoveEmptyEntries);
            var exactPosition = page.screen == "Free agents" && marketPosition.SelectedIndex > 0 ? marketPosition.SelectedItem as string : null;
            var rows = IsScouting ? BoardRows(query) : page.rows.Where(row => (exactPosition == null || row.cells[1] == exactPosition) && words.All(word => {
                if (page.screen == "Archive" && word.All(char.IsDigit))
                    return row.cells[0].Split(' ').Contains(word);
                return row.cells.Any(cell => cell.IndexOf(word, StringComparison.CurrentCultureIgnoreCase) >= 0);
            })).ToArray();
            drawing = true;
            records.ItemsSource = rows;
            var selected = rows.FirstOrDefault(r => r.key == key) ?? rows.FirstOrDefault();
            records.SelectedItem = selected;
            if (selected != null) records.ScrollIntoView(selected);
            drawing = false;
            ShowSelection();
        }
        void ShowSelection() {
            var row = records.SelectedItem as Entry;
            string nextKey = row == null ? null : row.key;
            if (reportKey != nextKey) {
                selectedFile = page.screen == "Free agents" && row != null && row.reports != null && row.reports.valuation != null
                    && !(row.actions ?? new Choice[0]).Any(choice => choice.code == "withdraw" || choice.code == "counter")
                    ? "Receiver valuation" : "Player profile";
                Control<ScrollViewer>("ReportScroll").ScrollToTop();
            }
            reportKey = nextKey;
            var report = Control<StackPanel>("ScoutReport");
            report.Children.Clear();
            var chart = Control<Expander>("SnapChart");
            chart.IsExpanded = false;
            var facts = row == null ? null : row.additionalStats ?? row.snapChart;
            chart.Header = row != null && row.additionalStats != null ? "More statistics" : "Snap chart";
            if (page.screen.StartsWith("Draft trade pins/")) chart.Header = "Individual ratings";
            bool staffCalls = page.screen == "Staff" && row != null && row.additionalStats != null;
            if (staffCalls) chart.Header = "Defensive calls";
            Grid.SetRow(chart, staffCalls ? 0 : 1);
            Grid.SetRow(Control<TextBlock>("Detail"), staffCalls ? 1 : 0);
            chart.Visibility = facts != null && facts.Length > 0 ? Visibility.Visible : Visibility.Collapsed;
            Control<TextBlock>("SnapChartFacts").Text = facts == null ? "" : String.Join("\n", facts);
            ShowCard(row == null ? null : row.card);
            var tag = Control<TextBlock>("FranchiseTag");
            tag.Text = row == null ? null : row.franchiseTag;
            tag.Visibility = String.IsNullOrEmpty(tag.Text) ? Visibility.Collapsed : Visibility.Visible;
            Control<TextBlock>("DetailTitle").Visibility = row != null && row.card != null ? Visibility.Collapsed : Visibility.Visible;
            if (IsScouting) { ShowProspect(row); return; }
            Control<TextBlock>("Detail").Visibility = Visibility.Visible;
            bool firstCareer = page.screen == "Careers" && page.rows.Length == 0;
            Control<TextBlock>("DetailTitle").Text = row != null ? (row.snapChart != null ? row.cells[2] : row.cells[0]) : firstCareer ? "Your first job" : "No matching records";
            Control<TextBlock>("Detail").Text = row != null ? row.detail :
                firstCareer ? "Start a new career to meet the clubs looking for a general manager." : filter.Text.Length > 0 ? "Clear the filter to see all records." : "";
            SetActions(Control<WrapPanel>("ItemActions"), row == null ? new Choice[0] : row.actions, row == null ? null : row.key);
            if (row != null && row.careerNotes != null) ShowPlayerFiles(row, report);
        }

        void ShowPlayerFiles(Entry row, StackPanel report) {
            var sections = new Dictionary<string, string[]>();
            sections.Add("Player profile", null);
            if (row.reports != null) {
                if (row.reports.seasonStats != null) sections.Add("Season statistics", row.reports.seasonStats);
                if (!row.reports.includesProfileHeadline) {
                    string headline = row.reports.profileHeadline ?? (row.reports.seasonStats ?? new string[0]).FirstOrDefault();
                    if (headline != null) {
                        string separator = page.screen == "Free agents" ? "\n" : "\n\n";
                        Control<TextBlock>("Detail").Text = headline + separator + row.detail;
                    }
                }
            }
            if (row.reports != null && row.reports.outlook != null) sections.Add("Outlook", row.reports.outlook);
            if (row.reports != null && row.reports.receivingAlignment != null) sections.Add("Receiving alignment", new string[0]);
            if (row.reports != null && row.reports.playoffLog != null) sections.Add("Playoff statistics", new string[0]);
            if (row.reports != null && row.reports.valuation != null) sections.Add("Receiver valuation", row.reports.valuation);
            if (row.reports != null && row.reports.contractEvidence != null) sections.Add("Contract evidence", row.reports.contractEvidence);
            if (row.reports != null && row.reports.development != null) sections.Add("Development", row.reports.development);
            if (row.reports != null && row.reports.draft != null) sections.Add("Original scouting file", row.reports.draft);
            var history = row.careerNotes;
            if (row.reports != null && row.reports.careerProtection != null)
                history = new[] { row.reports.careerProtection }.Concat(history).ToArray();
            sections.Add("Career history", history);
            if (!sections.ContainsKey(selectedFile)) selectedFile = "Player profile";
            var picker = new ComboBox { ItemsSource = sections.Keys.ToArray(), SelectedItem = selectedFile,
                Margin = new Thickness(2, 3, 2, 3), VerticalContentAlignment = VerticalAlignment.Center };
            AutomationProperties.SetName(picker, "Player file");
            AutomationProperties.SetAutomationId(picker, "player-files");
            Control<WrapPanel>("ItemActions").Children.Add(picker);
            Action show = () => {
                var notes = sections[selectedFile];
                Control<TextBlock>("FranchiseTag").Visibility = notes == null && row.franchiseTag != null ? Visibility.Visible : Visibility.Collapsed;
                foreach (Button action in Control<WrapPanel>("ItemActions").Children.OfType<Button>()) {
                    action.Visibility = notes == null || selectedFile == "Receiver valuation" || selectedFile == "Contract evidence" || page.screen == "Undrafted rookies"
                        ? Visibility.Visible : Visibility.Collapsed;
                }
                FitPlayerCard();
                Control<TextBlock>("Detail").Visibility = notes == null ? Visibility.Visible : Visibility.Collapsed;
                report.Children.Clear();
                if (notes == null) return;
                if (selectedFile == "Receiving alignment") {
                    ShowReceivingAlignment(report, row.reports.receivingAlignment);
                    return;
                }
                if (selectedFile == "Original scouting file" && row.reports.draftOverview != null) {
                    var overview = row.reports.draftOverview;
                    for (int i = 0; i < overview.Length; i++) {
                        var line = Copy(overview[i], 14, "Ink", i == 1);
                        AutomationProperties.SetAutomationId(line, "draft-overview-" + i);
                        report.Children.Add(line);
                    }
                    var more = new StackPanel();
                    foreach (var note in notes.Except(overview)) more.Children.Add(Copy(note, 14, "Ink", false));
                    if (more.Children.Count > 0) report.Children.Add(new Expander { Header = "Scouting evidence", Content = more });
                    return;
                }
                if (selectedFile == "Season statistics" && row.reports.gameLog != null) {
                    var log = MakeButton("Game log", "player-game-log", false,
                        () => Execute("view", row.reports.gameLog + "/from/" + page.screen, null, null));
                    log.HorizontalAlignment = HorizontalAlignment.Left;
                    report.Children.Add(log);
                }
                if (notes.Length == 0) report.Children.Add(Copy("Season records appear after the first completed season.", 14, "Muted", false));
                for (int i = 0; i < notes.Length; i++) {
                    var block = Copy(notes[i], 14, "Ink", i == 0 && selectedFile == "Development");
                    AutomationProperties.SetAutomationId(block, "player-file-note-" + i);
                    block.Margin = new Thickness(0, 2, 0, 2);
                    report.Children.Add(block);
                }
            };
            picker.SelectionChanged += delegate {
                if (picker.SelectedItem == null) return;
                if ((string)picker.SelectedItem == "Playoff statistics") {
                    selectedFile = "Player profile";
                    Execute("view", row.reports.playoffLog + "/from/" + page.screen, null, null);
                    return;
                }
                selectedFile = (string)picker.SelectedItem;
                show();
                Control<ScrollViewer>("ReportScroll").ScrollToTop();
            };
            show();
        }

        void ShowReceivingAlignment(StackPanel report, AlignmentSection[] periods) {
            var facts = new StackPanel();
            Action<int> select = index => {
                facts.Children.Clear();
                foreach (var note in periods[index].rows) facts.Children.Add(Copy(note, 14, "Ink", false));
            };
            if (periods.Length > 1) {
                var period = new ComboBox { ItemsSource = periods.Select(p => p.title).ToArray(), SelectedIndex = 0,
                    HorizontalAlignment = HorizontalAlignment.Left, Margin = new Thickness(0, 0, 0, 4) };
                AutomationProperties.SetName(period, "Receiving period");
                AutomationProperties.SetAutomationId(period, "receiving-period");
                period.SelectionChanged += delegate { if (period.SelectedIndex >= 0) select(period.SelectedIndex); };
                report.Children.Add(period);
            } else { report.Children.Add(Copy(periods[0].title, 14, "Ink", true)); }
            report.Children.Add(facts);
            select(0);
        }

        Button MakeButton(string text, string id, bool primary, Action action) {
            var button = new Button { Content = text };
            AutomationProperties.SetAutomationId(button, id);
            if (primary) {
                button.SetResourceReference(Button.BackgroundProperty, "Primary");
                button.SetResourceReference(Button.ForegroundProperty, "OnPrimary");
            }
            button.Click += delegate { action(); };
            return button;
        }
        void SetActions(WrapPanel panel, Choice[] actions, string key, bool emphasizeFirst = true) {
            panel.Children.Clear();
            var source = page;
            foreach (var choice in actions) {
                Choice selected = choice;
                panel.Children.Add(MakeButton(choice.title, choice.code, emphasizeFirst && panel.Children.Count == 0, () => {
                    if (busy || choosingAction || source != page || (key != null && key != SelectedKey())) return;
                    choosingAction = true;
                    try {
                        if (selected.code == "navigate") { Execute("view", selected.option, selected.focusKey, null); return; }
                        if (selected.code == "focus") { Execute("view", selected.option, selected.focusKey ?? key, null); return; }
                        var fields = new Dictionary<string, object>();
                        if (selected.code == "import" || selected.code == "export") {
                            Microsoft.Win32.FileDialog picker;
                            if (selected.code == "import") picker = new Microsoft.Win32.OpenFileDialog();
                            else {
                                var row = records.SelectedItem as Entry;
                                if (row == null) return;
                                picker = new Microsoft.Win32.SaveFileDialog { FileName = row.cells[0].Replace(" · ", " - ") };
                            }
                            picker.Title = selected.title;
                            picker.Filter = "Sunday Personnel career (*.career)|*.career";
                            picker.DefaultExt = ".career";
                            if (picker.ShowDialog(window) != true) return;
                            fields["option"] = picker.FileName;
                        }
                        if (selected.confirm != null && !Prompt(window, selected.title, selected.confirm, true,
                                                                selected.code == "pick" ? fields : null)) return;
                        if (selected.annual.HasValue) {
                            var terms = ContractTerms(window, selected, key);
                            if (terms == null) return;
                            fields = terms;
                        } else if (selected.option != null) fields["option"] = selected.option;
                        Execute(selected.code, source.screen, key, fields);
                    } finally { choosingAction = false; }
                }));
            }
        }
        Task<Page> ReadPage(Dictionary<string, object> request) {
            return Task.Run(() => {
                lock (engine) {
                    var bytes = Encoding.UTF8.GetBytes(json.Serialize(request) + "\n");
                    var pipe = engine.StandardInput.BaseStream;
                    pipe.Write(bytes, 0, bytes.Length);
                    pipe.Flush();
                    var line = engine.StandardOutput.ReadLine();
                    if (line == null) throw new IOException("The game engine stopped. Reopen Sunday Personnel to resume your save.");
                    return json.Deserialize<Page>(line);
                }
            });
        }
        Dictionary<string, object> ContractTerms(Window owner, Choice choice, string playerKey) {
            var player = records.SelectedItem as Entry;
            var caption = player != null && player.key == playerKey && player.card != null ? choice.title + " · " + player.card.name : choice.title;
            var dialog = new Window { Title = caption, Width = Math.Min(410, SystemParameters.WorkArea.Width),
                MaxHeight = Math.Min(owner.ActualHeight, SystemParameters.WorkArea.Height) };
            DecorateDialog(dialog, owner);
            // The roster options and cap forecast arrive after the window is centered.
            // Give them space up front so loading them doesn't push the actions offscreen.
            dialog.SizeToContent = SizeToContent.Manual;
            dialog.Height = Math.Min(dialog.MaxHeight, choice.code == "offer" ? 520 : 335);
            var content = new Grid();
            content.SetResourceReference(Grid.BackgroundProperty, "Canvas");
            content.RowDefinitions.Add(new RowDefinition());
            content.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
            var panel = new StackPanel { Margin = new Thickness(16, 12, 16, 4) };
            var fields = new Grid();
            fields.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            fields.ColumnDefinitions.Add(new ColumnDefinition());
            panel.Children.Add(fields);
            Action<string,Control> addField = (name, control) => {
                var label = new Label { Content = name, Target = control, VerticalContentAlignment = VerticalAlignment.Center };
                var row = fields.RowDefinitions.Count;
                fields.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
                Grid.SetRow(label, row);
                Grid.SetRow(control, row);
                Grid.SetColumn(control, 1);
                control.Margin = new Thickness(8, 3, 0, 3);
                fields.Children.Add(label);
                fields.Children.Add(control);
            };
            Func<string, string, TextBox> input = (name, value) => {
                var box = new TextBox { Text = value, Padding = new Thickness(5) };
                AutomationProperties.SetName(box, name);
                addField(name, box);
                return box;
            };
            var restructuring = choice.code == "restructure";
            var annual = input(restructuring ? "Salary to convert ($ millions)" : "Annual salary ($ millions)",
                (choice.annual.Value / 1000m).ToString("0.###"));
            TextBox term = null, guarantee = null;
            var shape = new ComboBox { ItemsSource = new[] {"Even", "Front-loaded", "Back-loaded"}, SelectedIndex = 0 };
            if (!restructuring) {
                term = input(choice.fixedYears.HasValue ? "First rookie contract (years)" : "Years", (choice.fixedYears ?? choice.years ?? 2).ToString());
                term.IsReadOnly = choice.fixedYears.HasValue;
                AutomationProperties.SetAutomationId(term, "offer-years");
                guarantee = input("Total guaranteed ($ millions)", ((choice.guaranteed ?? choice.annual.Value) / 1000m).ToString("0.###"));
                if (choice.structure != null) shape.SelectedItem = choice.structure;
                addField("Salary structure", shape);
            }
            var fallback = new CheckBox { IsChecked = choice.fallback == true, Margin = new Thickness(0,12,0,0),
                Content = new TextBlock { Text = "Only if earlier offers at this position fall through", TextWrapping = TextWrapping.Wrap } };
            var release = new ComboBox { MaxDropDownHeight = 290 };
            var rosterOptions = new List<Entry>();
            if (choice.code == "offer") {
                var explanation = new TextBlock { TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0, 5, 0, 0) };
                explanation.SetResourceReference(TextBlock.ForegroundProperty, "Ink");
                AutomationProperties.SetName(release, "Release if signed");
                panel.Children.Add(new Label { Content = "Release if signed", Target = release });
                panel.Children.Add(release);
                panel.Children.Add(explanation);
                release.SelectionChanged += delegate {
                    explanation.Text = release.SelectedIndex >= 0 ? rosterOptions[release.SelectedIndex].detail : "";
                };
                dialog.Loaded += async delegate {
                    content.IsEnabled = false;
                    try {
                        var options = await ReadPage(new Dictionary<string, object> { {"action", "releaseOptions"}, {"key", playerKey} });
                        if (!dialog.IsVisible) return;
                        if (options.error != null) throw new InvalidOperationException(options.error);
                        rosterOptions.AddRange(options.rows);
                        int selected = rosterOptions.FindIndex(row => row.key == (choice.releasing.HasValue ? choice.releasing.Value.ToString() : ""));
                        if (selected < 0) {
                            selected = rosterOptions.Count;
                            rosterOptions.Add(new Entry { key = choice.releasing.Value.ToString(), cells = new[] { "Agreed release unavailable" }, detail = "Choose another roster move to update these terms." });
                        }
                        release.ItemsSource = rosterOptions.Select(row => row.cells[0]).ToArray();
                        release.SelectedIndex = selected;
                    } catch (Exception error) {
                        if (dialog.IsVisible) { Prompt(dialog, "Roster spot", error.Message, false); dialog.DialogResult = false; }
                    } finally { content.IsEnabled = true; }
                };
                AutomationProperties.SetName(fallback, "Fallback offer");
                fallback.SetResourceReference(CheckBox.ForegroundProperty, "Ink");
                panel.Children.Add(fallback);
            }
            var bidding = choice.code == "offer";
            var footer = new StackPanel { Margin = new Thickness(16, 4, 16, 10) };
            var impact = Copy("Checking cap charges…", 14, "Ink", true);
            AutomationProperties.SetAutomationId(impact, "offer-cap-impact");
            AutomationProperties.SetLiveSetting(impact, AutomationLiveSetting.Polite);
            footer.Children.Add(impact);
            footer.Children.Add(Copy(bidding ? "The player can sign or wait in the next round." :
                restructuring ? "The bonus is paid now and counts against the cap over the remaining contract." :
                "The agent responds to this extension now.", 13, "Muted", false));
            var buttons = new WrapPanel { Margin = new Thickness(0, 5, 0, 0) };
            string submitLabel = bidding ? (choice.title == "Edit offer" ? "Update bid" : "Submit bid") :
                restructuring ? "Convert salary to bonus" : "Offer extension";
            var submit = new Button { Content = submitLabel, IsEnabled = false, IsDefault = true, Padding = new Thickness(9, 4, 9, 4) };
            submit.SetResourceReference(Button.BackgroundProperty, "Primary");
            submit.SetResourceReference(Button.ForegroundProperty, "OnPrimary");
            var cancel = new Button { Content = "Cancel", IsCancel = true, Margin = new Thickness(7, 0, 0, 0), Padding = submit.Padding };
            var preview = new Button { Content = "Review cap charges", IsEnabled = false, Margin = cancel.Margin, Padding = submit.Padding };
            buttons.Children.Add(submit); buttons.Children.Add(preview); buttons.Children.Add(cancel);
            footer.Children.Add(buttons);
            Grid.SetRow(footer, 1);
            content.Children.Add(new ScrollViewer { Content = panel, VerticalScrollBarVisibility = ScrollBarVisibility.Auto });
            content.Children.Add(footer);
            dialog.Content = content;

            Action<string> showImpact = message => {
                if (impact.Text == message) return;
                impact.Text = message;
                var peer = FrameworkElementAutomationPeer.FromElement(impact);
                if (peer != null) peer.RaiseAutomationEvent(AutomationEvents.LiveRegionChanged);
            };
            Func<Dictionary<string, object>> readTerms = delegate {
                int salary, years, guaranteed;
                if (restructuring) {
                    if (TryReadMillions(annual.Text, out salary) && salary >= 2)
                        return new Dictionary<string, object> { {"annual", salary} };
                    showImpact("Enter an amount to convert in millions, with up to three decimal places.");
                    return null;
                }
                if (!TryReadMillions(annual.Text, out salary) || salary < 750) {
                    showImpact("Enter an annual salary of at least $0.75M, with up to three decimal places.");
                    return null;
                }
                if (!int.TryParse(term.Text, out years) || years < 1 || years > 7) {
                    showImpact("Choose a contract length of 1–7 years.");
                    return null;
                }
                if (!TryReadMillions(guarantee.Text, out guaranteed) || guaranteed > (long)years * salary) {
                    showImpact("Enter a guarantee between zero and the total contract value, with up to three decimal places.");
                    return null;
                }
                var terms = new Dictionary<string, object> { {"annual", salary}, {"years", years}, {"guaranteed", guaranteed}, {"option", shape.SelectedItem} };
                if (bidding) {
                    terms["fallback"] = fallback.IsChecked == true;
                    var outgoing = release.SelectedIndex < 0 ? null : rosterOptions[release.SelectedIndex];
                    if (outgoing != null && outgoing.key.Length > 0) terms["releasing"] = int.Parse(outgoing.key);
                }
                return terms;
            };

            Page forecast = null;
            int revision = 0;
            var delay = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromMilliseconds(150) };
            Action changed = delegate {
                revision++;
                delay.Stop();
                forecast = null;
                submit.IsEnabled = preview.IsEnabled = false;
                if (!dialog.IsVisible || (bidding && release.SelectedIndex < 0) || readTerms() == null) return;
                impact.Text = "Checking cap charges…";
                delay.Start();
            };
            delay.Tick += async delegate {
                delay.Stop();
                int requested = revision;
                var terms = readTerms();
                if (terms == null) return;
                terms["action"] = restructuring ? "previewRestructure" : "previewTerms";
                terms["screen"] = page.screen;
                terms["key"] = playerKey;
                try {
                    var answer = await ReadPage(terms);
                    if (!dialog.IsVisible || revision != requested) return;
                    if (answer.error != null || answer.offerCheck == null) {
                        showImpact(answer.error ?? "Cap charges are unavailable.");
                        return;
                    }
                    forecast = answer;
                    showImpact(answer.offerCheck.summary);
                    submit.IsEnabled = answer.offerCheck.canSubmit;
                    preview.IsEnabled = true;
                } catch (Exception error) {
                    if (dialog.IsVisible && revision == requested) showImpact(error.Message);
                }
            };
            annual.TextChanged += delegate { changed(); };
            if (term != null) term.TextChanged += delegate { changed(); };
            if (guarantee != null) guarantee.TextChanged += delegate { changed(); };
            shape.SelectionChanged += delegate { changed(); };
            release.SelectionChanged += delegate { changed(); };
            dialog.Loaded += delegate { changed(); };
            dialog.Closed += delegate { delay.Stop(); revision++; };
            preview.Click += delegate {
                if (forecast != null) ShowForecast(dialog, forecast, "Cap charges",
                    restructuring ? forecast.context :
                        forecast.context + "\n\nDraft picks and vacant roster spots reduce the room available. If you release the player after a season, the remaining guarantee still counts against the cap.",
                    "Back to terms");
            };
            Dictionary<string, object> result = null;
            submit.Click += delegate {
                if (forecast == null || !forecast.offerCheck.canSubmit) return;
                result = readTerms();
                if (result != null) dialog.DialogResult = true;
            };
            dialog.ShowDialog();
            return result;
        }
        static bool TryReadMillions(string text, out int thousands) {
            decimal amount;
            thousands = 0;
            if (!decimal.TryParse(text, System.Globalization.NumberStyles.AllowDecimalPoint,
                System.Globalization.CultureInfo.CurrentCulture, out amount) || amount < 0 || amount > int.MaxValue / 1000m) return false;
            var scaled = amount * 1000m;
            if (decimal.Truncate(scaled) != scaled) return false;
            thousands = (int)scaled;
            return true;
        }
        void ShowForecast(Window owner, Page forecast, string caption, string note, string backLabel) {
            bool passing = forecast.comparisonCards != null;
            var dialog = new Window { Title = caption, Width = Math.Min(passing ? 780 : 650, SystemParameters.WorkArea.Width) };
            DecorateDialog(dialog, owner);
            var panel = new StackPanel { Margin = new Thickness(20) };
            var title = new TextBlock { Text = forecast.title, FontSize = 21, FontWeight = FontWeights.SemiBold };
            panel.Children.Add(title);
            panel.Children.Add(new TextBlock { Text = forecast.subtitle, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0,5,0,12) });
            var grid = new Grid();
            foreach (var column in forecast.columns) grid.ColumnDefinitions.Add(new ColumnDefinition {
                Width = new GridLength(column == "Season" ? 0.6 : 1.35, GridUnitType.Star) });
            var lines = new List<string[]> { forecast.columns };
            lines.AddRange(forecast.rows.Select(r => r.cells));
            for (int i = 0; i < lines.Count; i++) {
                grid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
                for (int j = 0; j < lines[i].Length; j++) {
                    FrameworkElement cell;
                    if (passing && i == 0 && j > 0) {
                        cell = PassingCardHeader(forecast.comparisonCards[j-1]);
                    } else {
                        var label = Copy(lines[i][j], passing && i == 1 && j > 0 ? 20 : 14, "Ink", i == 0 || (passing && i == 1));
                        var field = new Border { Child = label, Padding = new Thickness(passing ? 8 : 0,4,9,4),
                            VerticalAlignment = VerticalAlignment.Stretch };
                        if (passing && i % 2 == 1) field.SetResourceReference(Border.BackgroundProperty, "Alternate");
                        cell = field;
                    }
                    Grid.SetRow(cell, i); Grid.SetColumn(cell, j); grid.Children.Add(cell);
                }
            }
            panel.Children.Add(grid);
            var notes = new TextBlock { Text = note, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0,8,0,6) };
            if (passing) {
                var assumptions = new Expander { Header = "Practice personnel and scouting assumptions", Content = notes,
                    Margin = new Thickness(0,10,0,2) };
                assumptions.SetResourceReference(System.Windows.Controls.Control.ForegroundProperty, "Ink");
                panel.Children.Add(assumptions);
            } else { panel.Children.Add(notes); }
            var back = new Button { Content = backLabel, IsDefault = true, IsCancel = true, HorizontalAlignment = HorizontalAlignment.Right,
                Margin = new Thickness(12,4,20,12) };
            back.Click += delegate { dialog.DialogResult = true; };
            var scroll = new ScrollViewer { Content = panel, MaxHeight = SystemParameters.WorkArea.Height * 0.78,
                VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
            scroll.SetResourceReference(ScrollViewer.BackgroundProperty, "Canvas");
            var content = new DockPanel();
            DockPanel.SetDock(back, Dock.Bottom); content.Children.Add(back);
            content.Children.Add(scroll); dialog.Content = content;
            dialog.ShowDialog();
        }

        static FrameworkElement PassingCardHeader(CardFace card) {
            var portrait = new Image { Source = card.Picture, Width = 42, Height = 48, Stretch = Stretch.UniformToFill };
            AutomationProperties.SetName(portrait, card.name + " portrait");
            var frame = new Border { Child = portrait, Width = 42, Height = 48, ClipToBounds = true,
                Background = PortraitDrawing.Brush(card.portrait.ground), Margin = new Thickness(0,0,8,0) };
            var header = new DockPanel { Margin = new Thickness(8,5,3,9) };
            DockPanel.SetDock(frame, Dock.Left); header.Children.Add(frame);
            var bio = new StackPanel { VerticalAlignment = VerticalAlignment.Center };
            bio.Children.Add(Copy(card.name,15,"Ink",true));
            bio.Children.Add(Copy(card.affiliation,12,"Muted",false));
            header.Children.Add(bio);
            return header;
        }
    }
}
