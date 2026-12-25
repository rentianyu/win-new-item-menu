using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Forms;
using Microsoft.Win32;

static class Program
{
    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    private static extern void SHChangeNotify(int wEventId, uint uFlags, string dwItem1, string dwItem2);

    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int val, int size);

    [DllImport("user32.dll")]
    private static extern bool SetProcessDPIAware();

    [DllImport("user32.dll")]
    private static extern uint GetDpiForSystem();

    [DllImport("user32.dll")]
    private static extern bool ReleaseCapture();

    [DllImport("user32.dll")]
    private static extern IntPtr SendMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);

    private static float gScale = 1f;
    private static int Sc(int v) { return (int)Math.Round(v * gScale); }
    private static float ScF(float v) { return v * gScale; }

    private sealed class Theme
    {
        public Color Bg, Border, Title, InputBg, InputBorder, InputBorderFocus, Text;
        public Color Accent, AccentHover, AccentPress, AccentText, CloseHover, CloseX;
    }

    private static Theme LoadTheme()
    {
        bool light = true;
        try
        {
            object v = Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme", 1);
            if (v is int) light = ((int)v) != 0;
        }
        catch { }
        if (light)
        {
            return new Theme
            {
                Bg = Color.FromArgb(0xF7, 0xF7, 0xF8),
                Border = Color.FromArgb(0xE2, 0xE2, 0xE6),
                Title = Color.FromArgb(0x1A, 0x1A, 0x1A),
                InputBg = Color.White,
                InputBorder = Color.FromArgb(0xCF, 0xCF, 0xD4),
                InputBorderFocus = Color.FromArgb(0x00, 0x67, 0xC0),
                Text = Color.FromArgb(0x1A, 0x1A, 0x1A),
                Accent = Color.FromArgb(0x00, 0x67, 0xC0),
                AccentHover = Color.FromArgb(0x19, 0x75, 0xC5),
                AccentPress = Color.FromArgb(0x00, 0x5A, 0xA7),
                AccentText = Color.White,
                CloseHover = Color.FromArgb(0xE8, 0xE8, 0xEB),
                CloseX = Color.FromArgb(0x3A, 0x3A, 0x3A)
            };
        }

        return new Theme
        {
            Bg = Color.FromArgb(0x20, 0x20, 0x20),
            Border = Color.FromArgb(0x3D, 0x3D, 0x3D),
            Title = Color.FromArgb(0xF3, 0xF3, 0xF3),
            InputBg = Color.FromArgb(0x2C, 0x2C, 0x2C),
            InputBorder = Color.FromArgb(0x4D, 0x4D, 0x4D),
            InputBorderFocus = Color.FromArgb(0x60, 0xCD, 0xFF),
            Text = Color.FromArgb(0xFF, 0xFF, 0xFF),
            Accent = Color.FromArgb(0x0F, 0x6C, 0xBD),
            AccentHover = Color.FromArgb(0x1B, 0x7F, 0xD4),
            AccentPress = Color.FromArgb(0x0C, 0x5F, 0xA8),
            AccentText = Color.White,
            CloseHover = Color.FromArgb(0x33, 0x33, 0x33),
            CloseX = Color.FromArgb(0xDD, 0xDD, 0xDD)
        };
    }

    private static GraphicsPath RoundRect(RectangleF r, float rad)
    {
        GraphicsPath p = new GraphicsPath();
        float d = rad * 2f;
        if (d > r.Width) d = r.Width;
        if (d > r.Height) d = r.Height;
        p.AddArc(r.X, r.Y, d, d, 180, 90);
        p.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        p.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        p.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        p.CloseFigure();
        return p;
    }

    private sealed class XButton : Control
    {
        private readonly Theme t;
        private bool hover;

        public XButton(Theme theme)
        {
            t = theme;
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.SupportsTransparentBackColor, true);
            BackColor = Color.Transparent;
            TabStop = false;
            Cursor = Cursors.Hand;
        }

        protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hover = false; Invalidate(); base.OnMouseLeave(e); }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.Clear(t.Bg);
            if (hover)
            {
                using (GraphicsPath p = RoundRect(new RectangleF(ScF(1), ScF(1), Width - ScF(2), Height - ScF(2)), ScF(5)))
                using (SolidBrush b = new SolidBrush(t.CloseHover))
                    g.FillPath(b, p);
            }
            float cx = Width / 2f, cy = Height / 2f, s = ScF(4.6f);
            using (Pen pen = new Pen(t.CloseX, ScF(1.35f)))
            {
                pen.StartCap = LineCap.Round;
                pen.EndCap = LineCap.Round;
                g.DrawLine(pen, cx - s, cy - s, cx + s, cy + s);
                g.DrawLine(pen, cx + s, cy - s, cx - s, cy + s);
            }
        }
    }

    private sealed class PillButton : Control
    {
        private readonly Theme t;
        private bool hover;
        private bool press;

        public PillButton(Theme theme)
        {
            t = theme;
            SetStyle(ControlStyles.UserPaint | ControlStyles.AllPaintingInWmPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw | ControlStyles.SupportsTransparentBackColor | ControlStyles.StandardClick, true);
            TabStop = false;
            Cursor = Cursors.Hand;
            Font = new Font("Microsoft YaHei UI", 9.5F, FontStyle.Regular);
        }

        protected override void OnMouseEnter(EventArgs e) { hover = true; Invalidate(); base.OnMouseEnter(e); }
        protected override void OnMouseLeave(EventArgs e) { hover = false; press = false; Invalidate(); base.OnMouseLeave(e); }

        protected override void OnMouseDown(MouseEventArgs e) { if (e.Button == MouseButtons.Left) { press = true; Invalidate(); } base.OnMouseDown(e); }
        protected override void OnMouseUp(MouseEventArgs e) { press = false; Invalidate(); base.OnMouseUp(e); }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            g.Clear(t.Bg);
            Color fill = press ? t.AccentPress : (hover ? t.AccentHover : t.Accent);
            using (GraphicsPath p = RoundRect(new RectangleF(ScF(0.5f), ScF(0.5f), Width - ScF(1f), Height - ScF(1f)), ScF(7)))
            using (SolidBrush b = new SolidBrush(fill))
                g.FillPath(b, p);
            TextRenderer.DrawText(g, Text, Font, new Rectangle(0, 0, Width, Height), t.AccentText,
                TextFormatFlags.HorizontalCenter | TextFormatFlags.VerticalCenter | TextFormatFlags.NoPadding | TextFormatFlags.SingleLine);
        }
    }

    private sealed class NewItemDialog : Form
    {
        private readonly Theme t;
        private readonly string title;
        private readonly int selLen;
        private readonly TextBox tb;
        private readonly int pad;
        private readonly int inputY;
        private readonly int inputH;

        public string Value { get { return tb.Text; } }

        public NewItemDialog(Theme theme, string titleText, string initial, int selectLen)
        {
            t = theme;
            title = titleText;
            selLen = selectLen;
            pad = Sc(16);
            inputY = Sc(50);
            inputH = Sc(36);
            int btnW = Sc(72);
            int gap = Sc(10);
            int closeSize = Sc(30);

            Text = title;
            FormBorderStyle = FormBorderStyle.None;
            StartPosition = FormStartPosition.Manual;
            ShowInTaskbar = false;
            TopMost = true;
            KeyPreview = true;
            AutoScaleMode = AutoScaleMode.None;
            DoubleBuffered = true;
            BackColor = t.Bg;
            Font = new Font("Microsoft YaHei UI", 9.5F);
            ClientSize = new Size(Sc(432), Sc(102));
            SetStyle(ControlStyles.OptimizedDoubleBuffer | ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.ResizeRedraw, true);

            int boxW = ClientSize.Width - pad * 2 - btnW - gap;

            tb = new TextBox();
            tb.BorderStyle = BorderStyle.None;
            tb.BackColor = t.InputBg;
            tb.ForeColor = t.Text;
            tb.Font = new Font("Microsoft YaHei UI", 10.5F);
            tb.Text = initial;
            tb.TabStop = true;
            int th = tb.PreferredHeight;
            tb.Bounds = new Rectangle(pad + Sc(11), inputY + (inputH - th) / 2, boxW - Sc(22), th);
            tb.GotFocus += delegate { Invalidate(); };
            tb.LostFocus += delegate { Invalidate(); };

            PillButton ok = new PillButton(t);
            ok.Text = "\u786E\u5B9A";
            ok.Bounds = new Rectangle(pad + boxW + gap, inputY, btnW, inputH);
            ok.Click += delegate { Confirm(); };

            XButton close = new XButton(t);
            close.Bounds = new Rectangle(ClientSize.Width - Sc(10) - closeSize, Sc(8), closeSize, closeSize);
            close.Click += delegate { CancelDialog(); };

            Controls.Add(tb);
            Controls.Add(ok);
            Controls.Add(close);
        }

        protected override CreateParams CreateParams
        {
            get
            {
                CreateParams cp = base.CreateParams;
                cp.ClassStyle |= 0x20000; // CS_DROPSHADOW
                return cp;
            }
        }

        protected override void OnHandleCreated(EventArgs e)
        {
            base.OnHandleCreated(e);
            try
            {
                int pref = 2; // DWMWCP_ROUND
                DwmSetWindowAttribute(Handle, 33, ref pref, 4); // DWMWA_WINDOW_CORNER_PREFERENCE
            }
            catch { }
        }

        protected override void OnShown(EventArgs e)
        {
            base.OnShown(e);
            Activate();
            tb.Focus();
            tb.Select(0, Math.Min(selLen, tb.Text.Length));
        }

        protected override void OnMouseDown(MouseEventArgs e)
        {
            base.OnMouseDown(e);
            if (e.Button == MouseButtons.Left)
            {
                ReleaseCapture();
                SendMessage(Handle, 0x00A1, (IntPtr)2, IntPtr.Zero); // WM_NCLBUTTONDOWN, HTCAPTION
            }
        }

        protected override void OnPaint(PaintEventArgs e)
        {
            Graphics g = e.Graphics;
            g.SmoothingMode = SmoothingMode.AntiAlias;
            using (SolidBrush b = new SolidBrush(t.Bg)) g.FillRectangle(b, ClientRectangle);

            using (Font tf = new Font("Microsoft YaHei UI", 10.5F, FontStyle.Bold))
                TextRenderer.DrawText(g, title, tf, new Point(pad + Sc(2), Sc(10)), t.Title,
                    TextFormatFlags.NoPadding | TextFormatFlags.SingleLine);

            int btnW = Sc(72);
            int gap = Sc(10);
            int boxW = ClientSize.Width - pad * 2 - btnW - gap;
            RectangleF box = new RectangleF(pad, inputY, boxW, inputH);
            using (GraphicsPath p = RoundRect(box, ScF(7)))
            using (SolidBrush b = new SolidBrush(t.InputBg))
                g.FillPath(b, p);
            using (GraphicsPath p = RoundRect(new RectangleF(pad + ScF(0.6f), inputY + ScF(0.6f), boxW - ScF(1.2f), inputH - ScF(1.2f)), ScF(6.5f)))
            using (Pen pen = new Pen(tb.Focused ? t.InputBorderFocus : t.InputBorder, ScF(tb.Focused ? 1.5f : 1f)))
                g.DrawPath(pen, p);

            using (GraphicsPath p = RoundRect(new RectangleF(ScF(0.5f), ScF(0.5f), Width - ScF(1f), Height - ScF(1f)), ScF(9)))
            using (Pen pen = new Pen(t.Border, ScF(1f)))
                g.DrawPath(pen, p);
        }

        protected override bool ProcessCmdKey(ref Message msg, Keys keyData)
        {
            if (keyData == Keys.Escape)
            {
                CancelDialog();
                return true;
            }
            if (keyData == Keys.Enter)
            {
                Confirm();
                return true;
            }
            return base.ProcessCmdKey(ref msg, keyData);
        }

        private bool done;
        private void Confirm()
        {
            if (done) return;
            done = true;
            DialogResult = DialogResult.OK;
            Close();
        }

        private void CancelDialog()
        {
            if (done) return;
            done = true;
            DialogResult = DialogResult.Cancel;
            Close();
        }
    }

    [STAThread]
    private static int Main(string[] args)
    {
        try
        {
            try
            {
                SetProcessDPIAware();
                uint dpi = GetDpiForSystem();
                if (dpi >= 96) gScale = dpi / 96f;
            }
            catch { }
            if (gScale < 1f) gScale = 1f;

            string kind = (args.Length > 0 ? args[0] : "txt").Trim().ToLowerInvariant();
            string dir = args.Length > 1 ? args[1].Trim() : "";
            if (dir.Length >= 2 && dir[0] == '"' && dir[dir.Length - 1] == '"')
                dir = dir.Substring(1, dir.Length - 2);
            if (string.IsNullOrWhiteSpace(dir) || !Directory.Exists(dir))
                dir = Environment.GetFolderPath(Environment.SpecialFolder.DesktopDirectory);
            dir = Path.GetFullPath(dir);
            dir = dir.TrimEnd('\\');
            if (dir.Length == 2 && dir[1] == ':') dir += "\\";

            string baseName;
            string ext;
            bool isFolder = false;
            if (kind == "folder")
            {
                baseName = "\u65B0\u5EFA\u6587\u4EF6\u5939";
                ext = "";
                isFolder = true;
            }
            else if (kind == "md")
            {
                baseName = "\u65B0\u5EFA" + "MD" + "\u6587\u4EF6";
                ext = ".md";
            }
            else
            {
                baseName = "\u65B0\u5EFA\u6587\u672C\u6587\u4EF6";
                ext = ".txt";
            }

            string entered;
            Theme theme = LoadTheme();
            using (NewItemDialog dlg = new NewItemDialog(theme, baseName, baseName + ext, baseName.Length))
            {
                Point p = Cursor.Position;
                Rectangle wa = Screen.FromPoint(p).WorkingArea;
                int x = Math.Min(Math.Max(wa.Left, p.X - Sc(24)), wa.Right - dlg.Width);
                int y = Math.Min(Math.Max(wa.Top, p.Y - Sc(24)), wa.Bottom - dlg.Height);
                dlg.Location = new Point(x, y);
                if (dlg.ShowDialog() != DialogResult.OK) return 0;
                entered = dlg.Value;
            }

            entered = entered.Trim();
            StringBuilder sb = new StringBuilder();
            char[] invalid = Path.GetInvalidFileNameChars();
            foreach (char c in entered)
            {
                if (Array.IndexOf(invalid, c) < 0) sb.Append(c);
            }
            entered = sb.ToString().Trim().TrimEnd('.');
            if (entered.Length == 0) return 0;

            string path;
            if (isFolder)
            {
                string folderName = entered;
                path = Path.Combine(dir, folderName);
                int i = 2;
                while (File.Exists(path) || Directory.Exists(path))
                {
                    path = Path.Combine(dir, folderName + " (" + i + ")");
                    i++;
                }
                Directory.CreateDirectory(path);
            }
            else
            {
                if (!entered.EndsWith(ext, StringComparison.OrdinalIgnoreCase))
                    entered += ext;
                string stem = Path.GetFileNameWithoutExtension(entered);
                string usedExt = Path.GetExtension(entered);
                if (string.IsNullOrEmpty(stem)) stem = baseName;
                if (string.IsNullOrEmpty(usedExt)) usedExt = ext;
                path = Path.Combine(dir, stem + usedExt);
                int i = 2;
                while (File.Exists(path) || Directory.Exists(path))
                {
                    path = Path.Combine(dir, stem + " (" + i + ")" + usedExt);
                    i++;
                }
                using (File.Create(path)) { }
            }

            SHChangeNotify(0x00000002, 0x0005 | 0x1000, path, null);
            return 0;
        }
        catch
        {
            return 1;
        }
    }
}
