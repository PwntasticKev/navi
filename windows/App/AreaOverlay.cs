using System.Drawing;
using Navi.Core;
using Forms = System.Windows.Forms;

namespace Navi.App;

public sealed class AreaOverlay : Forms.Form
{
    public const int DimKeep = 145;

    private const int WmDpiChanged = 0x02E0;
    private const int LabelGap = 6;
    private const int LabelPadX = 6;
    private const int LabelPadY = 3;

    private static readonly Color Guide = Color.FromArgb(255, 150, 150, 150);
    private static readonly Color LabelBack = Color.FromArgb(255, 30, 30, 30);

    private readonly Pen guidePen = new(Guide);
    private readonly Pen framePen = new(Color.White);
    private readonly SolidBrush labelBrush = new(LabelBack);
    private readonly Font labelFont = new("Segoe UI Variable Text", 9f, FontStyle.Regular, GraphicsUnit.Point);
    private Frame? frozen;
    private Frame? dim;
    private PixelRect screen;
    private Point? start;
    private Point mouse;
    private long started;
    private Rectangle labelDrawn;

    public AreaOverlay()
    {
        AutoScaleMode = Forms.AutoScaleMode.None;
        FormBorderStyle = Forms.FormBorderStyle.None;
        StartPosition = Forms.FormStartPosition.Manual;
        ShowInTaskbar = false;
        TopMost = true;
        KeyPreview = true;
        Cursor = Forms.Cursors.Cross;
        Text = "Navi Capture";
        SetStyle(Forms.ControlStyles.AllPaintingInWmPaint | Forms.ControlStyles.UserPaint | Forms.ControlStyles.Opaque, true);
        SetStyle(Forms.ControlStyles.OptimizedDoubleBuffer, false);
        _ = Handle;
    }

    public event EventHandler<PixelRect>? Selected;

    public event EventHandler? Cancelled;

    public bool Active => frozen is not null;

    public void Begin(Frame frozen, Frame dim, PixelRect screen, long started)
    {
        this.frozen = frozen ?? throw new ArgumentNullException(nameof(frozen));
        this.dim = dim ?? throw new ArgumentNullException(nameof(dim));
        this.screen = screen;
        this.started = started;
        start = null;
        labelDrawn = Rectangle.Empty;
        mouse = new Point(Forms.Cursor.Position.X - screen.X, Forms.Cursor.Position.Y - screen.Y);
        Native.Place(Handle, screen.X, screen.Y, screen.Width, screen.Height);
        Show();
        Native.Place(Handle, screen.X, screen.Y, screen.Width, screen.Height);
        Activate();
        Native.BringToFront(Handle);
    }

    public void Cancel()
    {
        if (!Active) return;
        End();
        Cancelled?.Invoke(this, EventArgs.Empty);
    }

    protected override void OnFormClosing(Forms.FormClosingEventArgs e)
    {
        ArgumentNullException.ThrowIfNull(e);
        if (e.CloseReason == Forms.CloseReason.UserClosing)
        {
            e.Cancel = true;
            Cancel();
            return;
        }
        base.OnFormClosing(e);
    }

    protected override void OnKeyDown(Forms.KeyEventArgs e)
    {
        ArgumentNullException.ThrowIfNull(e);
        if (e.KeyCode == Forms.Keys.Escape) Cancel();
        base.OnKeyDown(e);
    }

    protected override void OnMouseDown(Forms.MouseEventArgs e)
    {
        ArgumentNullException.ThrowIfNull(e);
        if (e.Button == Forms.MouseButtons.Right)
        {
            Cancel();
            return;
        }
        if (e.Button == Forms.MouseButtons.Left)
        {
            InvalidateGuides(mouse);
            start = e.Location;
        }
        base.OnMouseDown(e);
    }

    protected override void OnMouseMove(Forms.MouseEventArgs e)
    {
        ArgumentNullException.ThrowIfNull(e);
        var before = mouse;
        mouse = e.Location;
        if (start is { } from)
        {
            InvalidateSelectionChange(Box(from, before), Box(from, mouse));
        }
        else
        {
            InvalidateGuides(before);
            InvalidateGuides(mouse);
        }
        base.OnMouseMove(e);
    }

    protected override void OnMouseUp(Forms.MouseEventArgs e)
    {
        ArgumentNullException.ThrowIfNull(e);
        base.OnMouseUp(e);
        if (e.Button != Forms.MouseButtons.Left || start is not { } from || frozen is null) return;
        start = null;
        if (!Selection.IsDrag(from.X, from.Y, e.X, e.Y))
        {
            Invalidate();
            return;
        }
        var rect = Selection.Clamp(Selection.FromDrag(from.X, from.Y, e.X, e.Y), new PixelRect(0, 0, frozen.Width, frozen.Height));
        End();
        if (rect.IsEmpty) Cancelled?.Invoke(this, EventArgs.Empty);
        else Selected?.Invoke(this, rect);
    }

    protected override void WndProc(ref Forms.Message m)
    {
        if (m.Msg == WmDpiChanged)
        {
            m.Result = IntPtr.Zero;
            return;
        }
        base.WndProc(ref m);
    }

    protected override void OnPaintBackground(Forms.PaintEventArgs e)
    {
    }

    protected override void OnPaint(Forms.PaintEventArgs e)
    {
        ArgumentNullException.ThrowIfNull(e);
        if (frozen is null || dim is null) return;
        var paintStart = Timing.Now;
        var g = e.Graphics;
        var clip = e.ClipRectangle;
        var hdc = g.GetHdc();
        try
        {
            Native.BitBlt(hdc, clip.X, clip.Y, clip.Width, clip.Height, dim.Dc, clip.X, clip.Y, Native.SrcCopy);
            if (start is { } from)
            {
                var box = Rectangle.Intersect(Box(from, mouse), clip);
                if (!box.IsEmpty) Native.BitBlt(hdc, box.X, box.Y, box.Width, box.Height, frozen.Dc, box.X, box.Y, Native.SrcCopy);
            }
        }
        finally
        {
            g.ReleaseHdc(hdc);
        }
        if (start is { } origin)
        {
            var box = Box(origin, mouse);
            g.DrawRectangle(framePen, box.X - 1, box.Y - 1, box.Width + 1, box.Height + 1);
            var label = LabelRect(box);
            if (label.IntersectsWith(clip)) DrawLabel(g, label, box);
            labelDrawn = label;
        }
        else
        {
            g.DrawLine(guidePen, clip.Left, mouse.Y, clip.Right, mouse.Y);
            g.DrawLine(guidePen, mouse.X, clip.Top, mouse.X, clip.Bottom);
        }
        if (started != 0)
        {
            Timing.Log("select → overlay painted", started);
            started = 0;
        }
        Timing.Log("overlay paint", paintStart);
    }

    protected override void Dispose(bool disposing)
    {
        if (disposing)
        {
            guidePen.Dispose();
            framePen.Dispose();
            labelBrush.Dispose();
            labelFont.Dispose();
        }
        base.Dispose(disposing);
    }

    private static Rectangle Box(Point from, Point to)
    {
        var box = Selection.FromDrag(from.X, from.Y, to.X, to.Y);
        return new Rectangle(box.X, box.Y, box.Width, box.Height);
    }

    private void End()
    {
        start = null;
        frozen = null;
        dim = null;
        Hide();
    }

    private void InvalidateGuides(Point at)
    {
        Invalidate(new Rectangle(0, at.Y, Width, 1));
        Invalidate(new Rectangle(at.X, 0, 1, Height));
    }

    private void InvalidateSelectionChange(Rectangle before, Rectangle after)
    {
        var outerBefore = Rectangle.Inflate(before, 1, 1);
        var outerAfter = Rectangle.Inflate(after, 1, 1);
        using (var changed = new Region(outerBefore))
        {
            changed.Xor(outerAfter);
            Invalidate(changed);
        }
        InvalidateEdges(outerBefore);
        InvalidateEdges(outerAfter);
        if (!labelDrawn.IsEmpty) Invalidate(labelDrawn);
        Invalidate(LabelRect(after));
    }

    private void InvalidateEdges(Rectangle r)
    {
        Invalidate(new Rectangle(r.X, r.Y, r.Width, 2));
        Invalidate(new Rectangle(r.X, r.Bottom - 2, r.Width, 2));
        Invalidate(new Rectangle(r.X, r.Y, 2, r.Height));
        Invalidate(new Rectangle(r.Right - 2, r.Y, 2, r.Height));
    }

    private Rectangle LabelRect(Rectangle box)
    {
        var text = SizeText(box);
        var size = Forms.TextRenderer.MeasureText(text, labelFont, Size.Empty, Forms.TextFormatFlags.NoPadding);
        var width = size.Width + (LabelPadX * 2);
        var height = size.Height + (LabelPadY * 2);
        var x = Math.Clamp(box.Right - width, 0, Math.Max(0, Width - width));
        var top = box.Bottom + LabelGap;
        var y = top + height > Height ? box.Bottom - height - LabelGap : top;
        return new Rectangle(x, y, width, height);
    }

    private void DrawLabel(Graphics g, Rectangle label, Rectangle box)
    {
        g.FillRectangle(labelBrush, label);
        Forms.TextRenderer.DrawText(g, SizeText(box), labelFont, new Point(label.X + LabelPadX, label.Y + LabelPadY), Color.White, LabelBack, Forms.TextFormatFlags.NoPadding);
    }

    private static string SizeText(Rectangle box) => Selection.SizeLabel(new PixelRect(box.X, box.Y, box.Width, box.Height));
}
