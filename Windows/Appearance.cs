using System;
using System.Collections.Generic;
using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Interop;
using System.Windows.Media;

namespace SundayPersonnel {
    internal sealed partial class Desktop {
        bool dark;
        string appearanceFile;
        [DllImport("dwmapi.dll")]
        static extern int DwmSetWindowAttribute(IntPtr hwnd, int attribute, ref int value, int size);

        void InitializeAppearance(string saves) {
            appearanceFile = Path.Combine(saves, ".session", "appearance.txt");
            dark = true;
            try { if (File.Exists(appearanceFile)) dark = File.ReadAllText(appearanceFile).Trim() != "Light"; }
            catch (IOException) { /* The default theme remains usable if the preference is unavailable. */ }
            catch (UnauthorizedAccessException) { /* Career loading is independent of this preference. */ }
            window.SourceInitialized += delegate { TitleBar(window); };
            ApplyAppearance();
            Control<Button>("Theme").Click += delegate {
                dark = !dark;
                ApplyAppearance();
                var temp = appearanceFile + ".tmp";
                try {
                    File.WriteAllText(temp, dark ? "Dark" : "Light");
                    if (File.Exists(appearanceFile)) File.Replace(temp, appearanceFile, null);
                    else File.Move(temp, appearanceFile);
                } catch (IOException) { status.Text = "Theme changed for this session. Windows could not save the preference."; }
                  catch (UnauthorizedAccessException) { status.Text = "Theme changed for this session. Windows could not save the preference."; }
            };
        }
        void TitleBar(Window w) {
            var handle = new WindowInteropHelper(w).Handle;
            int enabled = dark ? 1 : 0;
            if (handle != IntPtr.Zero) DwmSetWindowAttribute(handle, 20, ref enabled, sizeof(int));
        }
        void BrushPair(string name, string night, string day) {
            var brush = (SolidColorBrush)new BrushConverter().ConvertFromString(dark ? night : day);
            brush.Freeze();
            Application.Current.Resources[name] = brush;
        }
        void ApplyAppearance() {
            BrushPair("Canvas",    "#101715", "#F3F2EA");
            BrushPair("Mast",      "#152B22", "#153B2E");
            BrushPair("Surface",   "#19231F", "#FFFDF6");
            BrushPair("Alternate", "#1C2823", "#F5F6EE");
            BrushPair("HeaderBg",  "#203029", "#E9EDDF");
            BrushPair("Field",     "#111C17", "#FFFFFF");
            BrushPair("ButtonBg",  "#27382E", "#F1F3E9");
            BrushPair("Line",      "#39483F", "#CBD5C7");
            BrushPair("ScrollThumb","#667C6D", "#94A69A");
            BrushPair("Ink",       "#F0F3E9", "#182F24");
            BrushPair("Muted",     "#B3C3B5", "#4E6556");
            BrushPair("Selected",  "#344C38", "#D9E9CC");
            BrushPair("Accent",    "#C9E89B", "#365D26");
            BrushPair("Primary",   "#C9E89B", "#315D3D");
            BrushPair("OnPrimary", "#17251A", "#FFFFFF");
            Control<Button>("Theme").Content = dark ? "Light mode" : "Dark mode";
            TitleBar(window);
        }
        void DecorateDialog(Window dialog, Window owner) {
            dialog.Resources.MergedDictionaries.Add(window.Resources);
            dialog.FontFamily = window.FontFamily;
            dialog.FontSize = 14;
            dialog.Owner = owner;
            dialog.WindowStartupLocation = WindowStartupLocation.CenterOwner;
            dialog.SizeToContent = SizeToContent.Height;
            dialog.ResizeMode = ResizeMode.NoResize;
            dialog.SetResourceReference(Window.BackgroundProperty, "Canvas");
            dialog.SetResourceReference(Window.ForegroundProperty, "Ink");
            dialog.SourceInitialized += delegate { TitleBar(dialog); };
        }
        bool Prompt(Window owner, string title, string text, bool confirmation, Dictionary<string,object> draftNotes = null) {
            var dialog = new Window { Title = title, Width = 410 };
            DecorateDialog(dialog, owner);
            var panel = new StackPanel { Margin = new Thickness(20) };
            panel.Children.Add(new TextBlock { Text = text, TextWrapping = TextWrapping.Wrap, Margin = new Thickness(0,0,0,12) });
            if (draftNotes != null) {
                foreach (var field in new[] { new { Key = "rationale", Label = "Why make this pick? (optional)" },
                                               new { Key = "openQuestion", Label = "What do you want to learn in camp? (optional)" } }) {
                    var box = new TextBox { MaxLength = 280, TextWrapping = TextWrapping.Wrap, MinLines = 2, MaxLines = 4,
                                            Margin = new Thickness(0,0,0,8), VerticalScrollBarVisibility = ScrollBarVisibility.Auto };
                    AutomationProperties.SetAutomationId(box, field.Key);
                    AutomationProperties.SetName(box, field.Label);
                    string key = field.Key;
                    box.TextChanged += delegate { draftNotes[key] = box.Text; };
                    panel.Children.Add(new Label { Content = field.Label, Target = box });
                    panel.Children.Add(box);
                }
            }
            var buttons = new WrapPanel { HorizontalAlignment = HorizontalAlignment.Right };
            if (confirmation) buttons.Children.Add(new Button { Content = "Cancel", IsCancel = true, IsDefault = true });
            var accept = MakeButton(confirmation ? title : "OK", confirmation ? "6" : "2", true, () => dialog.DialogResult = true);
            accept.IsDefault = !confirmation;
            buttons.Children.Add(accept);
            panel.Children.Add(buttons);
            dialog.Content = panel;
            return dialog.ShowDialog() == true;
        }
    }
}
