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
        public string ground { get; set; }
        public string field { get; set; }
        public string accent { get; set; }
        public Dictionary<string,string> colors { get; set; }
        public PortraitLayer[] layers { get; set; }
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
        bool cardBack;
        void ShowCard(CardFace card) {
            var host = Control<Border>("PlayerCard");
            host.Visibility = card == null ? Visibility.Collapsed : Visibility.Visible;
            if (card == null) { Control<Image>("HeroPortrait").Source = null; return; }
            var recipe = card.portrait;
            var accent = PortraitDrawing.Brush(recipe.accent);
            host.BorderBrush = accent;
            Control<Grid>("CardField").Background = new LinearGradientBrush(
                PortraitDrawing.Brush(recipe.ground).Color, PortraitDrawing.Brush(recipe.field).Color,0);
            Control<TextBlock>("CardEdition").Text = card.edition.ToUpperInvariant();
            Control<TextBlock>("CardEdition").Foreground = accent;
            int space = card.name.LastIndexOf(' ');
            Control<TextBlock>("GivenName").Text = space < 0 ? "" : card.name.Substring(0,space);
            var name = Control<TextBlock>("FamilyName");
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
