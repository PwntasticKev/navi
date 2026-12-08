using System.Numerics;
using System.Runtime.InteropServices;
using Navi.Core;
using Forms = System.Windows.Forms;

namespace Navi.App;

public sealed unsafe class Frame : IDisposable
{
    private readonly IntPtr bitmap;
    private readonly IntPtr previous;

    private Frame(int width, int height)
    {
        Width = width;
        Height = height;
        Stride = width * 4;
        var info = new Native.BitmapInfoHeader
        {
            Size = (uint)sizeof(Native.BitmapInfoHeader),
            Width = width,
            Height = -height,
            Planes = 1,
            BitCount = 32,
        };
        bitmap = Native.CreateDIBSection(IntPtr.Zero, info, 0, out var bits, IntPtr.Zero, 0);
        if (bitmap == IntPtr.Zero) throw new InvalidOperationException($"Could not make a {width}×{height} frame (error {Marshal.GetLastPInvokeError()})");
        Bits = bits;
        Dc = Native.CreateCompatibleDC(IntPtr.Zero);
        previous = Native.SelectObject(Dc, bitmap);
    }

    public int Width { get; }

    public int Height { get; }

    public int Stride { get; }

    public IntPtr Bits { get; }

    public IntPtr Dc { get; }

    public static Frame Grab(PixelRect rect)
    {
        var frame = new Frame(rect.Width, rect.Height);
        if (ScreenGrabber.TryGrab(rect, frame)) return frame;
        frame.BitBltFrom(rect);
        return frame;
    }

    public static Frame GrabWithGdi(PixelRect rect)
    {
        var frame = new Frame(rect.Width, rect.Height);
        frame.BitBltFrom(rect);
        return frame;
    }

    private void BitBltFrom(PixelRect rect)
    {
        var frame = this;
        var screen = Native.GetDC(IntPtr.Zero);
        try
        {
            if (!Native.BitBlt(frame.Dc, 0, 0, rect.Width, rect.Height, screen, rect.X, rect.Y, Native.SrcCopy | Native.CaptureBlt))
            {
                ErrorLog.Write($"BitBlt failed with error {Marshal.GetLastPInvokeError()}");
            }
            Native.GdiFlush();
        }
        finally
        {
            _ = Native.ReleaseDC(IntPtr.Zero, screen);
        }
    }

    public Frame Dimmed(int keep)
    {
        var dim = new Frame(Width, Height);
        var source = (byte*)Bits;
        var target = (byte*)dim.Bits;
        var length = (long)Stride * Height;
        var chunk = 1L << 20;
        var count = (int)((length + chunk - 1) / chunk);
        Parallel.For(0, count, i =>
        {
            var start = i * chunk;
            var n = (int)Math.Min(chunk, length - start);
            Scale(new ReadOnlySpan<byte>(source + start, n), new Span<byte>(target + start, n), (ushort)keep);
        });
        return dim;
    }

    public byte[] Png(PixelRect rect) =>
        PngEncoder.EncodeBgra(Bits + ((nint)rect.Y * Stride) + (rect.X * 4), rect.Width, rect.Height, Stride);

    public void CopyRows(PixelRect rect, Span<byte> target, bool bottomUp)
    {
        var rowBytes = rect.Width * 4;
        var mask = new Vector<uint>(0xFF000000);
        for (var y = 0; y < rect.Height; y++)
        {
            var source = new ReadOnlySpan<uint>((byte*)Bits + ((long)(rect.Y + y) * Stride) + (rect.X * 4), rect.Width);
            var row = bottomUp ? rect.Height - 1 - y : y;
            var output = MemoryMarshal.Cast<byte, uint>(target.Slice(row * rowBytes, rowBytes));
            var i = 0;
            for (; i <= source.Length - Vector<uint>.Count; i += Vector<uint>.Count)
            {
                (new Vector<uint>(source[i..]) | mask).CopyTo(output[i..]);
            }
            for (; i < source.Length; i++) output[i] = source[i] | 0xFF000000;
        }
    }

    public void Dispose()
    {
        Native.SelectObject(Dc, previous);
        Native.DeleteDC(Dc);
        Native.DeleteObject(bitmap);
    }

    private static void Scale(ReadOnlySpan<byte> source, Span<byte> target, ushort keep)
    {
        var factor = new Vector<ushort>(keep);
        var i = 0;
        for (; i <= source.Length - Vector<byte>.Count; i += Vector<byte>.Count)
        {
            Vector.Widen(new Vector<byte>(source[i..]), out var low, out var high);
            Vector.Narrow((low * factor) >> 8, (high * factor) >> 8).CopyTo(target[i..]);
        }
        for (; i < source.Length; i++) target[i] = (byte)((source[i] * keep) >> 8);
    }
}

public static class ScreenCapture
{
    public static PixelRect VirtualScreen => ToPixelRect(Forms.SystemInformation.VirtualScreen);

    public static PixelRect DisplayUnderMouse => ToPixelRect(Forms.Screen.FromPoint(Forms.Cursor.Position).Bounds);

    private static PixelRect ToPixelRect(System.Drawing.Rectangle r) => new(r.X, r.Y, r.Width, r.Height);
}

public sealed class ClipboardShot
{
    private static readonly uint PngFormat = Native.RegisterClipboardFormat("PNG");

    private IntPtr dib;
    private IntPtr png;

    private ClipboardShot(IntPtr dib, IntPtr png)
    {
        this.dib = dib;
        this.png = png;
    }

    public static unsafe ClipboardShot Prepare(Frame frame, PixelRect rect, byte[] png)
    {
        ArgumentNullException.ThrowIfNull(frame);
        ArgumentNullException.ThrowIfNull(png);
        var header = sizeof(Native.BitmapInfoHeader);
        var pixels = rect.Width * rect.Height * 4;
        var dib = Native.GlobalBytes(header + pixels, target =>
        {
            var info = new Native.BitmapInfoHeader
            {
                Size = (uint)header,
                Width = rect.Width,
                Height = rect.Height,
                Planes = 1,
                BitCount = 32,
                SizeImage = (uint)pixels,
            };
            MemoryMarshal.Write(target, in info);
            frame.CopyRows(rect, target[header..], bottomUp: true);
        });
        var pngMemory = Native.GlobalBytes(png.Length, target => png.CopyTo(target));
        return new ClipboardShot(dib, pngMemory);
    }

    public void Set(IntPtr owner)
    {
        if (!Open(owner))
        {
            ErrorLog.Write($"Could not copy the shot: the clipboard is busy (error {Marshal.GetLastPInvokeError()})");
            Free();
            return;
        }
        try
        {
            Native.EmptyClipboard();
            if (dib != IntPtr.Zero && Native.SetClipboardData(Native.CfDib, dib) != IntPtr.Zero) dib = IntPtr.Zero;
            if (png != IntPtr.Zero && Native.SetClipboardData(PngFormat, png) != IntPtr.Zero) png = IntPtr.Zero;
        }
        finally
        {
            Native.CloseClipboard();
            Free();
        }
    }

    private static bool Open(IntPtr owner)
    {
        for (var attempt = 0; attempt < 10; attempt++)
        {
            if (Native.OpenClipboard(owner)) return true;
            Thread.Sleep(20);
        }
        return false;
    }

    private void Free()
    {
        if (dib != IntPtr.Zero) Native.GlobalFree(dib);
        if (png != IntPtr.Zero) Native.GlobalFree(png);
        dib = IntPtr.Zero;
        png = IntPtr.Zero;
    }
}
