using System;
using System.Collections.Generic;
using System.IO;
using System.Reflection;
using System.Web.Script.Serialization;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Data;
using System.Windows.Media;
using System.Windows.Media.Imaging;

namespace SundayPersonnel {
    public class PortraitLayer {
        public string part { get; set; }
        public string clip { get; set; }
        public double sx { get; set; }
        public double sy { get; set; }
        public double dx { get; set; }
        public double dy { get; set; }
    }
    public class PortraitRecipe {
        public int? clubID { get; set; }
        public string ground { get; set; }
        public string field { get; set; }
        public string accent { get; set; }
        public Dictionary<string,string> colors { get; set; }
        public PortraitLayer[] layers { get; set; }
    }
    public class ClubUniform {
        public string body { get; set; }
        public string shadow { get; set; }
        public string stripe { get; set; }
        public DrawingImage Picture() {
            return PortraitDrawing.Draw(new PortraitRecipe {
                colors = new Dictionary<string,string> {{"kit",body},{"kitDark",shadow},{"trim",stripe}},
                layers = new[] {new PortraitLayer { part = "uniform", sx = 1, sy = 1 }}
            });
        }
    }
    public class ClubIdentity {
        public int id { get; set; }
        public string colorNames { get; set; }
        public ClubUniform home { get; set; }
        public ClubUniform away { get; set; }
    }
    internal static class ClubMarks {
        static readonly BitmapSource[] marks = Load();
        static BitmapSource[] Load() {
            var marks = new BitmapSource[32];
            using (var file = Assembly.GetExecutingAssembly().GetManifestResourceStream("ClubCrests.png")) {
                var atlas = new BitmapImage();
                atlas.BeginInit(); atlas.CacheOption = BitmapCacheOption.OnLoad; atlas.StreamSource = file; atlas.EndInit(); atlas.Freeze();
                var size = atlas.PixelWidth / 8;
                for (int id = 0; id < marks.Length; id++) {
                    var crop = new CroppedBitmap(atlas,new Int32Rect(id % 8 * size, id / 8 * size, size, size));
                    crop.Freeze(); marks[id] = crop;
                }
            }
            return marks;
        }
        public static BitmapSource Get(int? id) {
            return id.HasValue && id >= 0 && id < marks.Length ? marks[id.Value] : null;
        }
    }
    public class CardFace {
        public string name { get; set; }
        public string position { get; set; }
        public string affiliation { get; set; }
        public int age { get; set; }
        public string edition { get; set; }
        public string grade { get; set; }
        public string gradeLabel { get; set; }
        public string context { get; set; }
        public string contextLabel { get; set; }
        public PortraitRecipe portrait { get; set; }
        DrawingImage picture;
        public DrawingImage Picture { get { return picture ?? (picture = PortraitDrawing.Draw(portrait)); } }
    }
    internal static class PortraitDrawing {
        public class Shape {
            public string ink { get; set; }
            public string path { get; set; }
            public double width { get; set; }
            public Geometry Outline;
        }
        static readonly Dictionary<string,Shape[]> parts = ReadParts();
        static readonly Dictionary<string,SolidColorBrush> brushes = new Dictionary<string,SolidColorBrush>();
        static Dictionary<string,Shape[]> ReadParts() {
            using (var stream = Assembly.GetExecutingAssembly().GetManifestResourceStream("PortraitParts.json"))
            using (var reader = new StreamReader(stream)) {
                var art = new JavaScriptSerializer().Deserialize<Dictionary<string,Shape[]>>(reader.ReadToEnd());
                foreach (var group in art.Values) foreach (var s in group) {
                    s.Outline = Geometry.Parse(s.path); s.Outline.Freeze();
                }
                return art;
            }
        }
        public static SolidColorBrush Brush(string hex) {
            SolidColorBrush brush;
            if (!brushes.TryGetValue(hex,out brush)) {
                brush = new SolidColorBrush((Color)ColorConverter.ConvertFromString("#" + hex));
                brush.Freeze(); brushes.Add(hex,brush);
            }
            return brush;
        }
        public static DrawingImage Draw(PortraitRecipe r) {
            var bounds = new RectangleGeometry(new Rect(0,0,180,200));
            var drawing = new DrawingGroup { ClipGeometry = bounds };
            using (var dc = drawing.Open()) {
                dc.DrawRectangle(Brushes.Transparent,null,new Rect(0,0,180,200));
                foreach (var layer in r.layers) {
                    dc.PushTransform(new MatrixTransform(layer.sx,0,0,layer.sy,layer.dx,layer.dy));
                    if (layer.clip != null) dc.PushClip(parts[layer.clip][0].Outline);
                    foreach (var s in parts[layer.part]) {
                        var color = Brush(r.colors[s.ink]);
                        if (s.width == 0) dc.DrawGeometry(color,null,s.Outline);
                        else dc.DrawGeometry(null,new Pen(color,s.width) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round, LineJoin = PenLineJoin.Round },s.Outline);
                    }
                    if (layer.clip != null) dc.Pop();
                    dc.Pop();
                }
            }
            drawing.Freeze();
            var image = new DrawingImage(drawing); image.Freeze(); return image;
        }
    }
    internal sealed partial class Desktop {
        string selectedFile = "Player profile";
        void FitPlayerCard() {
            var height = Control<ScrollViewer>("ReportScroll").ActualHeight;
            bool reading = selectedFile != "Player profile";
            bool compact = height < 430 || (reading && height < 570);
            bool shortReport = reading && height < 330;
            Control<DockPanel>("FullPlayerCard").Visibility = compact ? Visibility.Collapsed : Visibility.Visible;
            Control<Grid>("CompactPlayerCard").Visibility = compact ? Visibility.Visible : Visibility.Collapsed;
            Control<TextBlock>("CompactBio").Visibility = shortReport ? Visibility.Collapsed : Visibility.Visible;
            Control<TextBlock>("CompactFigures").Visibility = shortReport ? Visibility.Collapsed : Visibility.Visible;
            var portrait = Control<Image>("CompactPortrait");
            portrait.Width = shortReport ? 33 : 51;
            portrait.Height = shortReport ? 38 : 58;
        }

        void ShowCard(CardFace card) {
            var host = Control<Border>("PlayerCard");
            host.Visibility = card == null ? Visibility.Collapsed : Visibility.Visible;
            if (card == null) { Control<Image>("HeroPortrait").Source = null; return; }
            FitPlayerCard();
            var recipe = card.portrait;
            var mark = Control<Image>("CardCrest");
            mark.Source = ClubMarks.Get(recipe.clubID);
            mark.Visibility = mark.Source == null ? Visibility.Collapsed : Visibility.Visible;
            var accent = PortraitDrawing.Brush(recipe.accent);
            host.BorderBrush = accent;
            Control<Grid>("CardField").Background = new LinearGradientBrush(
                PortraitDrawing.Brush(recipe.ground).Color, PortraitDrawing.Brush(recipe.field).Color,0);
            Control<TextBlock>("CardEdition").Text = card.edition.ToUpperInvariant();
            Control<TextBlock>("CardEdition").Foreground = accent;
            int space = card.name.LastIndexOf(' ');
            Control<TextBlock>("GivenName").Text = space < 0 ? "" : card.name.Substring(0,space);
            var name = Control<TextBlock>("FamilyName");
            Control<TextBlock>("CompactName").Text = card.name;
            Control<TextBlock>("CompactFigures").Text = card.gradeLabel + " " + card.grade + "  ·  " + card.contextLabel + " " + card.context;
            name.Text = (space < 0 ? card.name : card.name.Substring(space+1)).ToUpperInvariant();
            AutomationProperties.SetName(name,card.name);
            Control<TextBlock>("CardBio").Text = card.position + "  /  " + card.affiliation + "  /  Age " + card.age;
            Control<TextBlock>("CardGrade").Text = card.grade;
            Control<TextBlock>("CardGrade").Foreground = accent;
            Control<TextBlock>("GradeCaption").Text = card.gradeLabel.ToUpperInvariant();
            Control<TextBlock>("CardContext").Text = card.context;
            Control<TextBlock>("ContextCaption").Text = card.contextLabel.ToUpperInvariant();
            Control<Image>("HeroPortrait").Source = card.Picture;
            AutomationProperties.SetName(Control<Image>("HeroPortrait"),card.name + " portrait");
        }
        static FrameworkElementFactory WithClubMark(FrameworkElementFactory text) {
            var row = new FrameworkElementFactory(typeof(DockPanel));
            var mark = new FrameworkElementFactory(typeof(Image));
            mark.SetValue(FrameworkElement.WidthProperty,25.0); mark.SetValue(FrameworkElement.HeightProperty,25.0);
            mark.SetValue(FrameworkElement.MarginProperty,new Thickness(0,0,7,0));
            mark.SetValue(RenderOptions.BitmapScalingModeProperty,BitmapScalingMode.HighQuality);
            mark.SetBinding(Image.SourceProperty,new Binding("ClubMark"));
            row.AppendChild(mark); row.AppendChild(text);
            return row;
        }
        void ShowClub(ClubIdentity club) {
            var mark = Control<Image>("HeadingCrest");
            mark.Source = ClubMarks.Get(club == null ? (int?)null : club.id);
            mark.Visibility = club == null || page.visiting != null ? Visibility.Collapsed : Visibility.Visible;
            var kits = Control<StackPanel>("Uniforms");
            bool visible = club != null && (page.visiting != null || page.screen.StartsWith("Club/") || page.screen.StartsWith("Interview/"));
            kits.Visibility = visible ? Visibility.Visible : Visibility.Collapsed;
            if (!visible) return;
            Control<Image>("HomeKit").Source = club.home.Picture();
            var visiting = page.visiting ?? club;
            Control<Image>("AwayKit").Source = visiting.away.Picture();
            string colors = page.visiting == null ? club.colorNames : "Home · " + club.colorNames + " / Away · " + visiting.colorNames;
            kits.ToolTip = colors;
            AutomationProperties.SetName(kits,"Home and away uniforms, " + colors);
        }
        static FrameworkElementFactory WithHeadshot(FrameworkElementFactory text) {
            var row = new FrameworkElementFactory(typeof(DockPanel));
            var frame = new FrameworkElementFactory(typeof(Border));
            var style = new Style(typeof(Border));
            var noCard = new DataTrigger { Binding = new Binding("card"), Value = null };
            noCard.Setters.Add(new Setter(UIElement.VisibilityProperty, Visibility.Collapsed));
            style.Triggers.Add(noCard);
            frame.SetValue(FrameworkElement.StyleProperty,style);
            frame.SetValue(FrameworkElement.WidthProperty,34.0);
            frame.SetValue(FrameworkElement.HeightProperty,38.0);
            frame.SetValue(FrameworkElement.VerticalAlignmentProperty,VerticalAlignment.Center);
            frame.SetValue(FrameworkElement.MarginProperty,new Thickness(0,0,7,0));
            frame.SetResourceReference(Border.BackgroundProperty,"HeaderBg");
            var image = new FrameworkElementFactory(typeof(Image));
            image.SetBinding(Image.SourceProperty,new Binding("card.Picture"));
            image.SetValue(Image.StretchProperty,Stretch.Uniform); frame.AppendChild(image);
            row.AppendChild(frame); row.AppendChild(text); return row;
        }
    }
}
